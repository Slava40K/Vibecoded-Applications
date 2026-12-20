extends Node3D
## Fahne am Eroberungspunkt (Graphics-Modelling), Optik zu CapturePoint (Gameplay-Logic).
## Holzmast mit Sandsackring, Tuch im Pixel-Look, das im Wind weht.
## set_owner_faction(faction): -1 neutral, 0 deutsch, 1 sowjetisch.
## set_progress(control): -1 ganz sowjetisch ... +1 ganz deutsch; der Betrag
## bestimmt, wie hoch das Tuch am Mast steht, das Vorzeichen seine Farbe.

const POLE_HEIGHT := 6.0
const CLOTH_SIZE := Vector2(1.6, 1.0)
const CLOTH_SHADER: Shader = preload("res://assets/shaders/flag_cloth.gdshader")
const STYLES := {
	-1: {"base": Color(0.78, 0.76, 0.7), "emblem": 0, "fg": Color.BLACK, "rim": Color.WHITE},
	0: {"base": Color(0.42, 0.45, 0.38), "emblem": 1, "fg": Color(0.06, 0.06, 0.06), "rim": Color(0.86, 0.86, 0.82)},
	1: {"base": Color(0.62, 0.08, 0.06), "emblem": 2, "fg": Color(0.9, 0.75, 0.2), "rim": Color.WHITE},
}

var _cloth: MeshInstance3D
var _mat: ShaderMaterial
var _owner_faction := -1
var _control := 0.0
var _style := -2
var _height := 0.0


func _ready() -> void:
	var k := MeshKit.new()
	var wood := Color(0.36, 0.27, 0.18)
	k.cylinder(wood, Vector3(0, -0.3, 0), Vector3(0, POLE_HEIGHT, 0), 0.06, Transform3D.IDENTITY, 8, 0.045)
	k.ellipsoid(Color(0.5, 0.45, 0.3), Vector3(0, POLE_HEIGHT + 0.06, 0), Vector3(0.08, 0.08, 0.08), Transform3D.IDENTITY, 8, 4)
	k.cylinder(Color(0.25, 0.22, 0.18), Vector3(0.05, 0.4, 0), Vector3(0.05, POLE_HEIGHT - 0.1, 0), 0.006, Transform3D.IDENTITY, 4)
	# Sandsackring um den Mastfuß
	for i in 10:
		var a := TAU * float(i) / 10.0
		var p := Vector3(cos(a), 0.0, sin(a)) * 0.75
		var bag := Color(0.5, 0.44, 0.31) if i % 2 == 0 else Color(0.43, 0.37, 0.26)
		k.ellipsoid(bag, p + Vector3(0, 0.1, 0), Vector3(0.28, 0.1, 0.17), Transform3D.IDENTITY, 8, 4, 1.0, 0.6)
	for i in 7:
		var a2 := TAU * float(i) / 7.0 + 0.3
		k.ellipsoid(Color(0.47, 0.41, 0.29), Vector3(cos(a2), 0.0, sin(a2)) * 0.72 + Vector3(0, 0.28, 0), Vector3(0.26, 0.09, 0.16), Transform3D.IDENTITY, 8, 4, 1.0, 0.6)
	var pole := MeshInstance3D.new()
	pole.mesh = k.commit(SoldierMeshes.material_for)
	add_child(pole)

	var plane := PlaneMesh.new()
	plane.size = CLOTH_SIZE
	plane.orientation = PlaneMesh.FACE_Z
	plane.subdivide_width = 16
	plane.subdivide_depth = 8
	_mat = ShaderMaterial.new()
	_mat.shader = CLOTH_SHADER
	plane.material = _mat
	_cloth = MeshInstance3D.new()
	_cloth.mesh = plane
	add_child(_cloth)
	_apply_style()
	_height = _target_height()
	_place_cloth()


func set_owner_faction(faction: int) -> void:
	_owner_faction = faction
	_apply_style()


func set_progress(control: float) -> void:
	_control = clampf(control, -1.0, 1.0)
	_apply_style()


func _process(delta: float) -> void:
	_height = lerpf(_height, _target_height(), 1.0 - exp(-4.0 * delta))
	_place_cloth()


func _target_height() -> float:
	# Unten hängt das Tuch knapp über dem Sandsackring, oben bis an die Spitze
	return lerpf(1.4, POLE_HEIGHT - 0.1, absf(_control))


func _place_cloth() -> void:
	if _cloth:
		_cloth.position = Vector3(0.05 + CLOTH_SIZE.x * 0.5, _height - CLOTH_SIZE.y * 0.5, 0.0)


func _apply_style() -> void:
	if _mat == null:
		return
	var style := _owner_faction
	if _control > 0.05:
		style = 0
	elif _control < -0.05:
		style = 1
	if style == _style:
		return
	_style = style
	var s: Dictionary = STYLES.get(style, STYLES[-1])
	_mat.set_shader_parameter(&"base_color", s["base"])
	_mat.set_shader_parameter(&"emblem", s["emblem"])
	_mat.set_shader_parameter(&"emblem_color", s["fg"])
	_mat.set_shader_parameter(&"border_color", s["rim"])
