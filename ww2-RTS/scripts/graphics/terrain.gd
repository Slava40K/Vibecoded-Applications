@tool
class_name Terrain
extends StaticBody3D
## Gelände mit Hügeln, Kratern und eingelassenen Gräben (Graphics-Modelling).
##
## Baut beim Start aus [member data] ein Mesh und eine Mesh-Kollision
## (ConcavePolygonShape3D). Das geschieht in [method _ready], also bevor der
## Elternknoten Navigation sein Navigationsnetz berechnet. Im Editor wird nur
## das Mesh zur Vorschau gebaut; es wird nicht in der Szene gespeichert.
##
## Andere Skripte fragen die Bodenhöhe mit [method height_at] ab
## (Knoten in der Gruppe "terrain").

const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")

@export var data: TerrainData
@export var material: Material

var _mesh_instance: MeshInstance3D
var _collision: CollisionShape3D


func _ready() -> void:
	add_to_group(&"terrain")
	_build()
	if not Engine.is_editor_hint():
		_apply_ground_levels()


## Bodenhöhe an der Weltposition (x, z). Außerhalb des Geländes: Randhöhe.
func height_at(x: float, z: float) -> float:
	if data == null:
		return global_position.y
	var local := to_local(Vector3(x, 0.0, z))
	return data.height_at(local.x, local.z) + global_position.y


func _build() -> void:
	if data == null or data.heights.size() != data.resolution * data.resolution:
		push_warning("Terrain: keine oder unvollständige Geländedaten.")
		return
	var n := data.resolution
	var count := n * n
	var step := data.get_step()
	var half := data.size * 0.5
	var h := data.heights
	var m := data.masks
	var has_masks := m.size() == count * 3

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	for j in n:
		for i in n:
			var k := j * n + i
			verts[k] = Vector3(-half + i * step, h[k], -half + j * step)
			var hl := h[k - 1] if i > 0 else h[k]
			var hr := h[k + 1] if i < n - 1 else h[k]
			var hd := h[k - n] if j > 0 else h[k]
			var hu := h[k + n] if j < n - 1 else h[k]
			normals[k] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			if has_masks:
				colors[k] = Color(m[k * 3] / 255.0, m[k * 3 + 1] / 255.0, m[k * 3 + 2] / 255.0, 1.0)
			else:
				colors[k] = Color(0, 0, 0, 1)

	var indices := PackedInt32Array()
	indices.resize((n - 1) * (n - 1) * 6)
	var t := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			indices[t] = a
			indices[t + 1] = b
			indices[t + 2] = c
			indices[t + 3] = b
			indices[t + 4] = d
			indices[t + 5] = c
			t += 6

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

	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "TerrainMesh"
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_mesh_instance)  # ohne owner: wird nicht in der Szene gespeichert
	_mesh_instance.mesh = mesh

	if Engine.is_editor_hint():
		return
	if _collision == null:
		_collision = CollisionShape3D.new()
		_collision.name = "TerrainCollision"
		add_child(_collision)
	_collision.shape = mesh.create_trimesh_shape()


## Gibt allen Schmutz-Materialien unter dem Elternknoten die Bodenhöhe mit,
## damit der Schlamm am unteren Rand auch auf Hügeln richtig sitzt.
func _apply_ground_levels() -> void:
	var root := get_parent()
	if root == null:
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == _mesh_instance or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var mat := mi.mesh.surface_get_material(0) as ShaderMaterial
		if mat and mat.shader == GRIME_SHADER:
			var p := mi.global_position
			mi.set_instance_shader_parameter(&"ground_y", height_at(p.x, p.z))
