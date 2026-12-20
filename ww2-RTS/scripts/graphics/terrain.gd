@tool
class_name Terrain
extends StaticBody3D
## Gelände mit Hügeln, Kratern und eingelassenen Gräben (Graphics-Modelling).
##
## Baut beim Start aus [member data] (grobes Raster der ganzen Karte) und
## [member patches] (feine Kacheln, z. B. an Gräben) Meshes und Mesh-Kollisionen
## (ConcavePolygonShape3D), aufgeteilt in Kacheln von [member tile_size] Metern.
## Das geschieht in [method _ready], also bevor der Elternknoten Navigation sein
## Navigationsnetz berechnet. Im Editor werden nur die Meshes zur Vorschau gebaut;
## sie werden nicht in der Szene gespeichert.
##
## Andere Skripte fragen die Bodenhöhe mit [method height_at] ab
## (Knoten in der Gruppe "terrain").

const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")

@export var data: TerrainData
@export var patches: Array[TerrainData] = []
@export var material: Material
## Kantenlänge einer Kachel in Metern.
@export var tile_size: float = 100.0

var _built: Array[Node] = []
var _patch_size: float = 0.0
var _patch_index: Dictionary = {}   # Vector2i -> TerrainData (gleich große, am Raster ausgerichtete Kacheln)


## Meldet das Gelände schon beim Betreten der Szene in der Gruppe [code]terrain[/code]
## an, damit Bausteine es finden, auch wenn sie in der Szene vor ihm stehen.
func _enter_tree() -> void:
	add_to_group(&"terrain")


func _ready() -> void:
	add_to_group(&"terrain")
	_build()
	if not Engine.is_editor_hint():
		_apply_ground_levels()
		_spawn_scatter()


## Bodenhöhe an der Weltposition (x, z). Außerhalb des Geländes: Randhöhe.
func height_at(x: float, z: float) -> float:
	var local := to_local(Vector3(x, 0.0, z))
	if _patch_size > 0.0:
		var key := Vector2i(floori(local.x / _patch_size), floori(local.z / _patch_size))
		var hit: TerrainData = _patch_index.get(key)
		if hit:
			return hit.height_at(local.x, local.z) + global_position.y
	for p in patches:
		if p and p.contains(local.x, local.z):
			return p.height_at(local.x, local.z) + global_position.y
	if data == null:
		return global_position.y
	return data.height_at(local.x, local.z) + global_position.y


## Flächenmasken an der Weltposition (x, z): r = Weg/Schlamm, g = Feld,
## b = Krater, a = Grabenwand (je 0..1). Feine Kacheln (Gräben) haben Vorrang.
func mask_at(x: float, z: float) -> Color:
	var local := to_local(Vector3(x, 0.0, z))
	var patch := _patch_at(local.x, local.z)
	if patch:
		return patch.mask_at(local.x, local.z)
	if data == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	return data.mask_at(local.x, local.z)


## Liefert [code]true[/code], wenn an der Weltposition (x, z) eine feine Kachel
## liegt (Grabenbereich). Dort wächst nichts und es liegt kein Streugut.
func has_fine_patch_at(x: float, z: float) -> bool:
	var local := to_local(Vector3(x, 0.0, z))
	return _patch_at(local.x, local.z) != null


## Anteil der Kraterfläche (0..1) im Umkreis [param radius] um die Weltposition
## (x, z): größter Wert aus Mitte und acht Punkten auf dem Kreis. Für zerschossene
## Bäume und beschädigte Häuser nahe an Einschlägen.
func crater_amount_near(x: float, z: float, radius: float) -> float:
	var amount := mask_at(x, z).b
	for i in 8:
		var angle := TAU * float(i) / 8.0
		amount = maxf(amount, mask_at(x + cos(angle) * radius, z + sin(angle) * radius).b)
	return amount


## Liefert das Gelände der Szene, in der [param node] steckt (oder [code]null[/code]).
static func find_for(node: Node) -> Terrain:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(&"terrain") as Terrain


## Liefert die feine Kachel unter dem lokalen Punkt (x, z) oder [code]null[/code].
func _patch_at(x: float, z: float) -> TerrainData:
	if _patch_size > 0.0:
		var hit: TerrainData = _patch_index.get(Vector2i(floori(x / _patch_size), floori(z / _patch_size)))
		if hit:
			return hit
		return null
	for p in patches:
		if p and p.contains(x, z):
			return p
	return null


## Legt die Streuung aus Gräsern, Büschen, Steinen und Trümmern an ([GroundScatter]).
## Reine Optik und nur im Spiel, nicht im Editor; die Karte speichert davon nichts.
func _spawn_scatter() -> void:
	if data == null or get_node_or_null(^"GroundScatter") != null:
		return
	var scatter := GroundScatter.new()
	scatter.name = "GroundScatter"
	add_child(scatter)
	scatter.setup(self)


func _build() -> void:
	for n in _built:
		n.queue_free()
	_built.clear()
	_index_patches()
	if data:
		_build_grid(data, tile_size)
	for p in patches:
		if p:
			_build_grid(p, p.size)


## Schnelle Suche nach der feinen Kachel unter einem Punkt (viele kleine Grabenkacheln).
func _index_patches() -> void:
	_patch_index.clear()
	_patch_size = 0.0
	var size := -1.0
	for p in patches:
		if p == null:
			continue
		if size < 0.0:
			size = p.size
		elif not is_equal_approx(size, p.size):
			return   # unterschiedliche Größen: lineare Suche
	if size <= 0.0:
		return
	for p in patches:
		var key := Vector2i(floori((p.origin.x - p.size * 0.5) / size + 0.5), floori((p.origin.y - p.size * 0.5) / size + 0.5))
		_patch_index[key] = p
	_patch_size = size


## Baut ein Raster in Kacheln. Rasterzellen in [member TerrainData.holes] werden ausgelassen.
func _build_grid(d: TerrainData, tile: float) -> void:
	var n := d.resolution
	if d.heights.size() != n * n:
		push_warning("Terrain: unvollständige Geländedaten.")
		return
	var step := d.get_step()
	var cells := maxi(1, int(round(tile / step)))
	var hole_map := _hole_map(d)
	var j0 := 0
	while j0 < n - 1:
		var i0 := 0
		while i0 < n - 1:
			_build_tile(d, i0, j0, mini(i0 + cells, n - 1), mini(j0 + cells, n - 1), hole_map)
			i0 += cells
		j0 += cells


## Rasterzellen, die eine feinere Kachel abdeckt (1 = auslassen), einmal je Raster gerechnet.
func _hole_map(d: TerrainData) -> PackedByteArray:
	var map := PackedByteArray()
	if d.holes.is_empty():
		return map
	var n := d.resolution - 1
	var step := d.get_step()
	var half := d.size * 0.5
	map.resize(n * n)
	for r in d.holes:
		var ia := maxi(int(ceil((r.position.x + half) / step - 0.5)), 0)
		var ib := mini(int(floor((r.end.x + half) / step - 0.5)), n - 1)
		var ja := maxi(int(ceil((r.position.y + half) / step - 0.5)), 0)
		var jb := mini(int(floor((r.end.y + half) / step - 0.5)), n - 1)
		for j in range(ja, jb + 1):
			for i in range(ia, ib + 1):
				map[j * n + i] = 1
	return map


func _build_tile(d: TerrainData, i0: int, j0: int, i1: int, j1: int, hole_map := PackedByteArray()) -> void:
	var n := d.resolution
	var step := d.get_step()
	var half := d.size * 0.5
	var h := d.heights
	var m := d.masks
	var has_masks := m.size() == n * n * 3
	var has_wall := m.size() == n * n * 4   # vierte Maske: Grabenwand
	var w := i1 - i0 + 1
	var count := w * (j1 - j0 + 1)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	var v := 0
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := j * n + i
			verts[v] = Vector3(d.origin.x - half + i * step, h[k], d.origin.y - half + j * step)
			var hl := h[k - 1] if i > 0 else h[k]
			var hr := h[k + 1] if i < n - 1 else h[k]
			var hd := h[k - n] if j > 0 else h[k]
			var hu := h[k + n] if j < n - 1 else h[k]
			normals[v] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			if has_wall:
				colors[v] = Color(m[k * 4] / 255.0, m[k * 4 + 1] / 255.0, m[k * 4 + 2] / 255.0, m[k * 4 + 3] / 255.0)
			elif has_masks:
				colors[v] = Color(m[k * 3] / 255.0, m[k * 3 + 1] / 255.0, m[k * 3 + 2] / 255.0, 0.0)
			else:
				colors[v] = Color(0, 0, 0, 0)
			v += 1

	var indices := PackedInt32Array()
	indices.resize((i1 - i0) * (j1 - j0) * 6)
	var t := 0
	for j in range(j0, j1):
		for i in range(i0, i1):
			if not hole_map.is_empty() and hole_map[j * (n - 1) + i] == 1:
				continue
			var a := (j - j0) * w + (i - i0)
			var b := a + 1
			var c := a + w
			var e := c + 1
			indices[t] = a
			indices[t + 1] = b
			indices[t + 2] = c
			indices[t + 3] = b
			indices[t + 4] = e
			indices[t + 5] = c
			t += 6
	if t == 0:
		return
	indices.resize(t)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material:
		mesh.surface_set_material(0, material)

	var mi := MeshInstance3D.new()
	mi.name = "TerrainTile_%d_%d" % [i0, j0]
	mi.mesh = mesh
	add_child(mi)  # ohne owner: wird nicht in der Szene gespeichert
	_built.append(mi)
	if Engine.is_editor_hint():
		return
	var col := CollisionShape3D.new()
	col.name = "TerrainCollision_%d_%d" % [i0, j0]
	if d != data:
		# Feine Grabenkacheln: ebene Bereiche mit wenigen großen Dreiecken. Spart
		# Rechenzeit beim Backen der Navigation, die Grabenwände bleiben genau.
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(_simplified_faces(verts, w, j1 - j0 + 1))
		col.shape = shape
	else:
		col.shape = mesh.create_trimesh_shape()
	add_child(col)
	_built.append(col)


## Dreiecke für die Kollision einer Kachel (w × h Punkte): Blöcke von 4 × 4 Zellen,
## die eben sind (alle Punkte höchstens 3 cm neben der Ebene durch die Ecken),
## werden zu zwei Dreiecken; sonst Blöcke von 2 × 2, sonst einzelne Zellen.
func _simplified_faces(v: PackedVector3Array, w: int, h: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var j := 0
	while j < h - 1:
		var i := 0
		while i < w - 1:
			_emit_block(faces, v, w, h, i, j, 4)
			i += 4
		j += 4
	return faces


func _emit_block(faces: PackedVector3Array, v: PackedVector3Array, w: int, h: int, i: int, j: int, size: int) -> void:
	var i1 := mini(i + size, w - 1)
	var j1 := mini(j + size, h - 1)
	if i1 <= i or j1 <= j:
		return
	if size == 1 or _is_flat(v, w, i, j, i1, j1):
		var a := v[j * w + i]
		var b := v[j * w + i1]
		var c := v[j1 * w + i]
		var e := v[j1 * w + i1]
		faces.append_array([a, b, c, b, e, c])
		return
	var half := maxi(size / 2, 1)
	for dj in [0, half]:
		for di in [0, half]:
			if i + di < w - 1 and j + dj < h - 1:
				_emit_block(faces, v, w, h, i + di, j + dj, half)


func _is_flat(v: PackedVector3Array, w: int, i0: int, j0: int, i1: int, j1: int) -> bool:
	var a := v[j0 * w + i0].y
	var b := v[j0 * w + i1].y
	var c := v[j1 * w + i0].y
	var e := v[j1 * w + i1].y
	for j in range(j0, j1 + 1):
		var fz := float(j - j0) / float(j1 - j0)
		for i in range(i0, i1 + 1):
			var fx := float(i - i0) / float(i1 - i0)
			var p := lerpf(lerpf(a, b, fx), lerpf(c, e, fx), fz)
			if absf(v[j * w + i].y - p) > 0.03:
				return false
	return true


## Gibt allen Schmutz-Materialien unter dem Elternknoten die Bodenhöhe mit,
## damit der Schlamm am unteren Rand auch auf Hügeln richtig sitzt. Statt eines
## Instanz-Parameters (begrenzter Puffer) gibt es je Material und 0,5-m-Höhenstufe
## eine Kopie; das sind nur wenige Dutzend Materialien.
func _apply_ground_levels() -> void:
	var root := get_parent()
	if root == null:
		return
	var copies := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.get_parent() == self or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var mat := mi.mesh.surface_get_material(0) as ShaderMaterial
		if mat == null or mat.shader != GRIME_SHADER:
			continue
		var p := mi.global_position
		var level := snappedf(height_at(p.x, p.z), 0.5)
		if absf(level) < 0.01:
			continue
		var key := "%d_%s" % [mat.get_instance_id(), level]
		if not copies.has(key):
			var copy := mat.duplicate() as ShaderMaterial
			copy.set_shader_parameter(&"ground_y", level)
			copies[key] = copy
		mi.set_surface_override_material(0, copies[key])
