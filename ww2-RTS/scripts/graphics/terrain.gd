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


func _ready() -> void:
	add_to_group(&"terrain")
	_build()
	if not Engine.is_editor_hint():
		_apply_ground_levels()


## Bodenhöhe an der Weltposition (x, z). Außerhalb des Geländes: Randhöhe.
func height_at(x: float, z: float) -> float:
	var local := to_local(Vector3(x, 0.0, z))
	for p in patches:
		if p and p.contains(local.x, local.z):
			return p.height_at(local.x, local.z) + global_position.y
	if data == null:
		return global_position.y
	return data.height_at(local.x, local.z) + global_position.y


func _build() -> void:
	for n in _built:
		n.queue_free()
	_built.clear()
	if data:
		_build_grid(data, tile_size)
	for p in patches:
		if p:
			_build_grid(p, p.size)


## Baut ein Raster in Kacheln. Rasterzellen in [member TerrainData.holes] werden ausgelassen.
func _build_grid(d: TerrainData, tile: float) -> void:
	var n := d.resolution
	if d.heights.size() != n * n:
		push_warning("Terrain: unvollständige Geländedaten.")
		return
	var step := d.get_step()
	var cells := maxi(1, int(round(tile / step)))
	var j0 := 0
	while j0 < n - 1:
		var i0 := 0
		while i0 < n - 1:
			_build_tile(d, i0, j0, mini(i0 + cells, n - 1), mini(j0 + cells, n - 1))
			i0 += cells
		j0 += cells


func _build_tile(d: TerrainData, i0: int, j0: int, i1: int, j1: int) -> void:
	var n := d.resolution
	var step := d.get_step()
	var half := d.size * 0.5
	var h := d.heights
	var m := d.masks
	var has_masks := m.size() == n * n * 3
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
			if has_masks:
				colors[v] = Color(m[k * 3] / 255.0, m[k * 3 + 1] / 255.0, m[k * 3 + 2] / 255.0, 1.0)
			else:
				colors[v] = Color(0, 0, 0, 1)
			v += 1

	var indices := PackedInt32Array()
	indices.resize((i1 - i0) * (j1 - j0) * 6)
	var t := 0
	for j in range(j0, j1):
		for i in range(i0, i1):
			if not d.holes.is_empty():
				var cx := d.origin.x - half + (i + 0.5) * step
				var cz := d.origin.y - half + (j + 0.5) * step
				var skip := false
				for r in d.holes:
					if r.has_point(Vector2(cx, cz)):
						skip = true
						break
				if skip:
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
	col.shape = mesh.create_trimesh_shape()
	add_child(col)
	_built.append(col)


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
