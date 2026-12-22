class_name CorpseBaker
extends RefCounted
## Fasst die Teile eines Gefallenen zu einem einzigen, unbewegten Mesh zusammen
## (Graphics-Modelling, Performance).
##
## Ein lebender Soldat besteht aus rund einem Dutzend beweglicher Teile, jedes
## ein eigener Zeichenaufruf (plus einer je Schattenstufe), und jedes Teil
## bringt bis zu drei Detailstufen mit. Ein Toter bewegt sich nicht mehr: Nach
## dem Fallen genügt ein Mesh, das die Teile in ihrer Endlage enthält. So kostet
## eine Leiche einen Zeichenaufruf statt zwölf, und sie liegt bis zum
## Rundenende, ohne dass viele Tote das Spiel ausbremsen.
##
## Das Leichen-Mesh nimmt die mittlere Detailstufe der Teile als feinste und die
## gröbste als LOD ([constant LEVELS]): Aus RTS-Höhe zeichnet Godot ohnehin
## höchstens die mittlere Stufe, und das Mesh braucht ohne die feinste weniger
## als halb so viel Speicher.
##
## Gibt es viele Tote auf einmal (Granate), wird je Bild nur
## [constant BAKES_PER_FRAME] Leiche zusammengefasst, damit es nicht ruckelt.

## Detailstufen der Teile (Index in [constant SoldierMeshes.LOD_LEVELS]) für das
## Leichen-Mesh: die erste ist die Grundstufe, die weiteren werden zu LODs.
const LEVELS: Array[int] = [1, 2]
## Höchstzahl der Leichen, die in einem Bild zusammengefasst werden.
const BAKES_PER_FRAME: int = 1

## Aufbereitete Teile: Mesh -> {v, n, c, idx (je Stufe aus LEVELS), edge (je Stufe)}.
static var _parts: Dictionary = {}
## Bild, in dem zuletzt zusammengefasst wurde, und Zahl der Leichen darin.
static var _frame: int = -1
static var _baked_this_frame: int = 0


## Liefert [code]true[/code] und zählt mit, wenn in diesem Bild noch eine Leiche
## zusammengefasst werden darf.
static func take_frame_slot() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_baked_this_frame = 0
	if _baked_this_frame >= BAKES_PER_FRAME:
		return false
	_baked_this_frame += 1
	return true


## Fasst alle sichtbaren [MeshInstance3D] unter [param root] mit gemeinsamem
## Material zu einer Instanz unter [param root] zusammen und entfernt die
## Einzelteile. Unsichtbare Teile (abgerissene Glieder, die Granate in der
## Hand) und Teile mit eigenem Material bleiben unberührt. Liefert die neue
## Instanz oder [code]null[/code], wenn es nichts zusammenzufassen gab.
static func bake(root: Node3D, cast_shadow: GeometryInstance3D.ShadowCastingSetting) -> MeshInstance3D:
	var parts: Array[MeshInstance3D] = []
	var material: Material = null
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.material_override != null:
			continue
		var mesh := mi.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1:
			continue
		var m := mesh.surface_get_material(0)
		if material == null:
			material = m
		if m != material:
			continue
		parts.append(mi)
	if parts.is_empty():
		return null

	var inv := root.global_transform.affine_inverse()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var levels: Array[PackedInt32Array] = []
	levels.resize(LEVELS.size())
	var edges: Array[float] = []
	edges.resize(LEVELS.size())
	edges.fill(0.0)
	for mi in parts:
		var d := _part_data(mi.mesh as ArrayMesh)
		var xf := inv * mi.global_transform
		var offset := verts.size()
		verts.append_array(xf * (d["v"] as PackedVector3Array))
		normals.append_array(_normals(xf.basis, d["n"]))
		colors.append_array(d["c"])
		for k in LEVELS.size():
			levels[k].append_array(_shifted(d["idx"][k], offset))
			edges[k] = maxf(edges[k], d["edge"][k])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = levels[0]
	var lods := {}
	for k in range(1, LEVELS.size()):
		lods[edges[k]] = levels[k]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	mesh.surface_set_material(0, material)

	var baked := MeshInstance3D.new()
	baked.name = "Corpse"
	baked.mesh = mesh
	baked.layers = parts[0].layers
	baked.cast_shadow = cast_shadow
	root.add_child(baked)
	for mi in parts:
		mi.queue_free()
	return baked


## Zahl der Dreiecke des Meshes von [param instance] in der Grundstufe (für Messungen und Tests).
static func triangle_count(instance: MeshInstance3D) -> int:
	if instance == null or instance.mesh == null:
		return 0
	return (instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


## Bereitet ein Teil-Mesh einmal auf: Indizes der Stufen aus [constant LEVELS],
## dazu nur die Eckpunkte, die diese Stufen benutzen (die feinste Stufe liegt
## vorne im Eckpunkt-Feld, siehe [method MeshKit.build_lod_mesh]).
static func _part_data(mesh: ArrayMesh) -> Dictionary:
	if _parts.has(mesh):
		return _parts[mesh]
	var arrays := mesh.surface_get_arrays(0)
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var wide := int(surface.get("vertex_count", 0)) > 65535
	var all_levels: Array[PackedInt32Array] = [arrays[Mesh.ARRAY_INDEX]]
	var all_edges: Array[float] = [0.0]
	for lod: Dictionary in surface.get("lods", []):
		all_levels.append(_decode(lod["index_data"], wide))
		all_edges.append(float(lod["edge_length"]))
	var chosen: Array[PackedInt32Array] = []
	var edges: Array[float] = []
	var lo := 0x7fffffff
	var hi := 0
	for level in LEVELS:
		var i := mini(level, all_levels.size() - 1)
		var idx: PackedInt32Array = all_levels[i]
		chosen.append(idx)
		edges.append(all_edges[i])
		for v in idx:
			lo = mini(lo, v)
			hi = maxi(hi, v)
	var data := {}
	if chosen[0].is_empty():
		data = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
			"idx": chosen, "edge": edges}
	else:
		for k in chosen.size():
			chosen[k] = _shifted(chosen[k], -lo)
		data = {
			"v": (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).slice(lo, hi + 1),
			"n": (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).slice(lo, hi + 1),
			"c": (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).slice(lo, hi + 1),
			"idx": chosen, "edge": edges,
		}
	_parts[mesh] = data
	return data


## Liest LOD-Indizes aus den Rohdaten des RenderingServers (16 oder 32 Bit).
static func _decode(bytes: PackedByteArray, wide: bool) -> PackedInt32Array:
	if wide:
		return bytes.to_int32_array()
	var out := PackedInt32Array()
	out.resize(bytes.size() / 2)
	for i in out.size():
		out[i] = bytes.decode_u16(i * 2)
	return out


## Kopie von [param indices], jeder Wert um [param offset] verschoben.
static func _shifted(indices: PackedInt32Array, offset: int) -> PackedInt32Array:
	var out := indices.duplicate()
	if offset != 0:
		for i in out.size():
			out[i] += offset
	return out


## Dreht Normalen mit [param basis]; bei skalierten Teilen werden sie neu normiert.
static func _normals(basis: Basis, normals: PackedVector3Array) -> PackedVector3Array:
	var turned := Transform3D(basis, Vector3.ZERO) * normals
	if basis.get_scale().is_equal_approx(Vector3.ONE):
		return turned
	var normal_basis := basis.inverse().transposed()
	turned = Transform3D(normal_basis, Vector3.ZERO) * normals
	for i in turned.size():
		turned[i] = turned[i].normalized()
	return turned
