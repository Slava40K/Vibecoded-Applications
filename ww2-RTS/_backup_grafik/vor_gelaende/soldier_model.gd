class_name SoldierModel
extends Node3D
## Platzhalter-Soldat aus einfachen Formen mit prozeduraler Animation
## (gehen, hocken, liegen, schießen, getroffen, sterben). Wird später durch ein
## echtes Low-Poly-Modell mit Animationen ersetzt; die Schnittstelle bleibt gleich:
## build(), update_pose(), play_fire(), play_hit(), play_death(direction),
## get_muzzle_position().
##
## Achsen: Das Modell schaut nach -Z. Positive X-Drehung eines Beins schwingt
## es nach vorne, negative X-Drehung des Oberkörpers beugt ihn nach vorne.

const THIGH: float = 0.46
const SHIN: float = 0.46
const STAND_HIP: float = 0.92

const UNIFORMS: Array = [
	{  # Wehrmacht: feldgrau, Stahlhelm M35
		"tunic": Color(0.40, 0.43, 0.36), "trousers": Color(0.35, 0.37, 0.33),
		"helmet": Color(0.29, 0.32, 0.28), "boots": Color(0.07, 0.06, 0.05),
		"gear": Color(0.10, 0.09, 0.08),
	},
	{  # Rote Armee: khaki Gimnastjorka, Helm SSch-40
		"tunic": Color(0.57, 0.52, 0.35), "trousers": Color(0.46, 0.43, 0.29),
		"helmet": Color(0.29, 0.35, 0.22), "boots": Color(0.15, 0.11, 0.08),
		"gear": Color(0.38, 0.29, 0.18),
	},
]
const SKIN: Color = Color(0.86, 0.70, 0.57)
const WOOD: Color = Color(0.40, 0.25, 0.13)
const METAL: Color = Color(0.13, 0.13, 0.14)

static var _materials: Dictionary = {}

var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _weapon_holder: Node3D
var _holder_base: Vector3
var _muzzle: Node3D

## Abklingende Stärke von Rückstoß und Zusammenzucken (1 = gerade passiert).
var _recoil: float = 0.0
var _hit: float = 0.0
var _hit_side: float = 1.0
var _dead: bool = false
## Im letzten Bild aufaddierte Versätze; werden vor dem Glätten wieder abgezogen.
var _off_torso_x: float = 0.0
var _off_holder_x: float = 0.0
var _off_arm_z: float = 0.0

var _walk_phase: float = 0.0
var _lie: float = 0.0


# ---------------------------------------------------------------- Aufbau

func build(faction: int, weapon_id: StringName) -> void:
	var u: Dictionary = UNIFORMS[faction]
	_body = _pivot(self, Vector3.ZERO)
	_hips = _pivot(_body, Vector3(0.0, STAND_HIP, 0.0))

	for side: float in [-1.0, 1.0]:
		var thigh := _pivot(_hips, Vector3(0.1 * side, 0.0, 0.0))
		_box(thigh, Vector3(0.15, THIGH, 0.17), Vector3(0.0, -THIGH / 2.0, 0.0), u["trousers"])
		var shin := _pivot(thigh, Vector3(0.0, -THIGH, 0.0))
		_box(shin, Vector3(0.13, 0.16, 0.15), Vector3(0.0, -0.08, 0.0), u["trousers"])
		_box(shin, Vector3(0.14, 0.30, 0.16), Vector3(0.0, -0.31, 0.0), u["boots"])
		_box(shin, Vector3(0.13, 0.08, 0.25), Vector3(0.0, -SHIN + 0.04, -0.05), u["boots"])
		_thighs.append(thigh)
		_shins.append(shin)

	_torso = _pivot(_hips, Vector3.ZERO)
	_box(_torso, Vector3(0.40, 0.50, 0.24), Vector3(0.0, 0.27, 0.0), u["tunic"])
	_box(_torso, Vector3(0.42, 0.06, 0.26), Vector3(0.0, 0.05, 0.0), u["gear"])
	for side: float in [-1.0, 1.0]:
		_box(_torso, Vector3(0.09, 0.08, 0.06), Vector3(0.1 * side, 0.08, -0.14), u["gear"])
	_box(_torso, Vector3(0.18, 0.18, 0.09), Vector3(0.13, 0.12, 0.16), u["gear"])  # Brotbeutel
	_sphere(_torso, 0.11, Vector3(0.0, 0.64, 0.0), SKIN)
	if faction == 0:
		_sphere(_torso, 0.145, Vector3(0.0, 0.68, 0.01), u["helmet"], true)
		_cylinder(_torso, 0.145, 0.175, 0.09, Vector3(0.0, 0.655, 0.015), u["helmet"])
	else:
		_sphere(_torso, 0.14, Vector3(0.0, 0.68, 0.0), u["helmet"], true)
		_cylinder(_torso, 0.14, 0.152, 0.035, Vector3(0.0, 0.67, 0.0), u["helmet"])

	for side: float in [-1.0, 1.0]:
		var arm := _pivot(_torso, Vector3(0.25 * side, 0.48, 0.0))
		_box(arm, Vector3(0.11, 0.54, 0.12), Vector3(0.0, -0.27, 0.0), u["tunic"])
		_box(arm, Vector3(0.08, 0.08, 0.08), Vector3(0.0, -0.58, 0.0), SKIN)
		_arms.append(arm)

	_holder_base = Vector3(0.08, 0.30, -0.2)
	_weapon_holder = _pivot(_torso, _holder_base)
	_build_weapon(_weapon_holder, weapon_id)


func _build_weapon(parent: Node3D, weapon_id: StringName) -> void:
	var data := Weapons.get_data(weapon_id)
	var length: float = data["length"]
	var rear := 0.25           # Kolbenende liegt hinter dem Halter (+Z)
	var front := rear - length # Mündung (-Z)
	_muzzle = _pivot(parent, Vector3(0.0, 0.015, front))
	match weapon_id:
		&"kar98k", &"mosin":
			_box(parent, Vector3(0.045, 0.06, length - 0.1), Vector3(0.0, 0.0, (rear + front + 0.1) / 2.0), WOOD)
			_box(parent, Vector3(0.05, 0.11, 0.3), Vector3(0.0, -0.03, rear - 0.15), WOOD)
			_cylinder_z(parent, 0.011, 0.14, Vector3(0.0, 0.015, front + 0.07), METAL)
			_box(parent, Vector3(0.05, 0.03, 0.12), Vector3(0.0, 0.04, rear - 0.4), METAL)
		&"mp40":
			_box(parent, Vector3(0.04, 0.06, 0.45), Vector3(0.0, 0.0, front + 0.35), METAL)
			_cylinder_z(parent, 0.012, 0.18, Vector3(0.0, 0.0, front + 0.09), METAL)
			_box(parent, Vector3(0.03, 0.2, 0.04), Vector3(0.0, -0.12, front + 0.42), METAL)
			_box(parent, Vector3(0.015, 0.05, 0.3), Vector3(0.0, -0.02, rear - 0.15), METAL)
		&"ppsh41":
			_box(parent, Vector3(0.05, 0.1, 0.4), Vector3(0.0, -0.02, rear - 0.2), WOOD)
			_cylinder_z(parent, 0.025, 0.3, Vector3(0.0, 0.01, front + 0.15), METAL)
			_box(parent, Vector3(0.04, 0.06, 0.18), Vector3(0.0, 0.01, front + 0.38), METAL)
			var drum := _cylinder(parent, 0.1, 0.1, 0.06, Vector3(0.0, -0.1, front + 0.4), METAL)
			drum.rotation.z = PI / 2.0
		&"mg34":
			_box(parent, Vector3(0.05, 0.09, 0.5), Vector3(0.0, 0.0, rear - 0.45), METAL)
			_box(parent, Vector3(0.05, 0.11, 0.25), Vector3(0.0, -0.03, rear - 0.12), METAL)
			_cylinder_z(parent, 0.025, length - 0.7, Vector3(0.0, 0.01, front + (length - 0.7) / 2.0), METAL)
			var mg_drum := _cylinder(parent, 0.06, 0.06, 0.08, Vector3(0.05, -0.04, rear - 0.5), METAL)
			mg_drum.rotation.z = PI / 2.0
		&"dp28":
			_box(parent, Vector3(0.05, 0.11, 0.3), Vector3(0.0, -0.03, rear - 0.15), WOOD)
			_box(parent, Vector3(0.05, 0.08, 0.4), Vector3(0.0, 0.0, rear - 0.5), METAL)
			_cylinder_z(parent, 0.03, length - 0.7, Vector3(0.0, 0.0, front + (length - 0.7) / 2.0), METAL)
			_cylinder(parent, 0.13, 0.13, 0.035, Vector3(0.0, 0.06, rear - 0.5), METAL)


# ---------------------------------------------------------------- Animation

## stance: 0 = stehen, 1 = hocken, 2 = liegen. speed in m/s.
func update_pose(stance: int, speed: float, delta: float) -> void:
	if _dead:
		return
	var moving := speed > 0.1
	if moving:
		_walk_phase += delta * speed * (8.0 if stance == 2 else 3.3)
	var sw := sin(_walk_phase) if moving else 0.0
	var cw := cos(_walk_phase) if moving else 0.0

	var hip_y := STAND_HIP
	var thigh := [0.0, 0.0]
	var shin := [0.0, 0.0]
	var torso_x := 0.0
	var arm_x := [1.1, 0.7]      # links, rechts
	var arm_z := [0.35, -0.1]
	var holder_x := -0.25
	var lie := 0.0

	match stance:
		0:
			if moving:
				thigh = [0.5 * sw, -0.5 * sw]
				shin = [-0.15 - 0.7 * maxf(0.0, cw), -0.15 - 0.7 * maxf(0.0, -cw)]
				torso_x = -0.12
				hip_y = STAND_HIP - 0.02 - 0.02 * absf(sw)
		1:
			if moving:
				thigh = [0.6 + 0.45 * sw, 0.6 - 0.45 * sw]
				shin = [-1.0 - 0.4 * maxf(0.0, cw), -1.0 - 0.4 * maxf(0.0, -cw)]
				hip_y = 0.72
				torso_x = -0.4
			else:
				thigh = [1.4, -0.09]
				shin = [-1.75, -1.48]
				hip_y = 0.53
				torso_x = -0.2
		2:
			lie = 1.0
			thigh = [0.15 * sw, -0.15 * sw]
			arm_x = [2.7 + 0.2 * sw, 2.7 - 0.2 * sw]
			arm_z = [0.2, -0.2]
			holder_x = PI / 2.0

	_torso.rotation.x -= _off_torso_x
	_weapon_holder.rotation.x -= _off_holder_x
	_arms[0].rotation.z += _off_arm_z
	_arms[1].rotation.z -= _off_arm_z

	var w := 1.0 - exp(-12.0 * delta)
	_hips.position.y = lerpf(_hips.position.y, hip_y, w)
	for i in 2:
		_thighs[i].rotation.x = lerpf(_thighs[i].rotation.x, thigh[i], w)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, shin[i], w)
		_arms[i].rotation.x = lerpf(_arms[i].rotation.x, arm_x[i], w)
		_arms[i].rotation.z = lerpf(_arms[i].rotation.z, arm_z[i], w)
	_torso.rotation.x = lerpf(_torso.rotation.x, torso_x, w)
	_weapon_holder.rotation.x = lerpf(_weapon_holder.rotation.x, holder_x, w)

	# Rückstoß und Zusammenzucken kommen obendrauf und klingen schnell ab.
	_recoil *= exp(-22.0 * delta)
	_hit *= exp(-5.0 * delta)
	_weapon_holder.position = _holder_base + _weapon_holder.basis.z * 0.07 * _recoil
	_off_holder_x = 0.12 * _recoil
	_off_torso_x = (0.05 * _recoil + 0.4 * _hit) * (1.0 - _lie)
	_off_arm_z = 0.5 * _hit
	_weapon_holder.rotation.x += _off_holder_x
	_torso.rotation.x += _off_torso_x
	_torso.rotation.z = 0.25 * _hit * _hit_side
	_arms[0].rotation.z -= _off_arm_z
	_arms[1].rotation.z += _off_arm_z

	# Liegen: ganzen Körper an den Füßen nach vorne kippen und zur Mitte schieben.
	_lie = lerpf(_lie, lie, 1.0 - exp(-6.0 * delta))
	_body.rotation.x = -PI / 2.0 * _lie
	_body.position = Vector3(0.0, 0.13 * _lie, 0.85 * _lie)


# ---------------------------------------------------------------- Kampf

## Rückstoß bei jedem Schuss (beim MG bis zu 15-mal pro Sekunde).
func play_fire() -> void:
	if not _dead:
		_recoil = 1.0


## Zusammenzucken bei einer Verwundung.
func play_hit() -> void:
	if _dead:
		return
	_hit = 1.0
	_hit_side = -1.0 if randf() < 0.5 else 1.0


## Fällt in Richtung der Kugel ([param direction] in Weltkoordinaten).
## Danach wird update_pose nicht mehr aufgerufen; der Körper bleibt liegen.
func play_death(direction: Vector3) -> void:
	if _dead or _body == null:
		return
	_dead = true
	var local := global_basis.inverse() * direction
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3(0.0, 0.0, 1.0)  # ohne Richtung nach hinten fallen
	local = local.normalized()
	# Leichte Zufallsabweichung, damit nicht alle gleich fallen.
	local = local.rotated(Vector3.UP, randf_range(-0.5, 0.5))

	var tween := create_tween().set_parallel(true)
	if _lie > 0.5:
		# Liegt schon: nur zusammensacken, Kopf und Arme sinken ab.
		tween.tween_property(_torso, "rotation:x", 0.15, 0.4)
		for i in 2:
			tween.tween_property(_arms[i], "rotation:x", 2.2, 0.5)
			tween.tween_property(_arms[i], "rotation:z", 0.6 * (1.0 if i == 0 else -1.0), 0.5)
		tween.tween_property(_weapon_holder, "rotation:z", 1.2, 0.5)
		return

	# Stehend oder hockend: Knie knicken ein, dann kippt der Körper um die Füße.
	var axis := Vector3.UP.cross(local).normalized()
	var target := Quaternion(axis, PI / 2.0 - 0.08)
	var t := 0.75 if _hips.position.y > 0.7 else 0.5
	tween.tween_property(_body, "quaternion", target, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_body, "position", Vector3(0.0, 0.12, 0.0), t)
	tween.tween_property(_hips, "position:y", 0.75, t * 0.5)
	tween.tween_property(_torso, "rotation:x", -0.25 if local.z < 0.0 else 0.2, t)
	tween.tween_property(_torso, "rotation:z", 0.0, t)
	for i in 2:
		tween.tween_property(_thighs[i], "rotation:x", 0.35 if i == 0 else 0.05, t)
		tween.tween_property(_shins[i], "rotation:x", -0.6 if i == 0 else -0.15, t)
		tween.tween_property(_arms[i], "rotation:x", randf_range(1.6, 2.8), t)
		tween.tween_property(_arms[i], "rotation:z", 0.7 * (1.0 if i == 0 else -1.0), t)
	# Waffe rutscht aus den Händen.
	tween.tween_property(_weapon_holder, "rotation:z", 1.3, t).set_delay(t * 0.4)
	tween.tween_property(_weapon_holder, "position", _holder_base + Vector3(0.25, -0.15, 0.1), t).set_delay(t * 0.4)


## Mündung der Waffe in Weltkoordinaten (Start von Leuchtspur und Mündungsblitz).
func get_muzzle_position() -> Vector3:
	if _muzzle and _muzzle.is_inside_tree():
		return _muzzle.global_position
	return global_position + Vector3(0.0, 1.4, 0.0)


# ---------------------------------------------------------------- Hilfsfunktionen

## Schmutz-Shader (siehe assets/shaders/grime.gdshader): entsättigt, Dreck, Schlamm bis zu den Knien.
const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")


static func _mat(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = GRIME_SHADER
		m.set_shader_parameter(&"albedo", c)
		m.set_shader_parameter(&"dirt_height", 0.5)
		m.set_shader_parameter(&"grime_amount", 0.45)
		m.set_shader_parameter(&"grime_scale", 4.0)
		m.set_shader_parameter(&"streak_strength", 0.0)
		m.set_shader_parameter(&"saturation", 0.7)
		m.set_shader_parameter(&"local_pattern", true)
		_materials[key] = m
	return _materials[key]


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	m.material = _mat(c)
	return _add_mesh(parent, m, pos)


func _sphere(parent: Node3D, radius: float, pos: Vector3, c: Color, hemisphere: bool = false) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius if hemisphere else radius * 2.0
	m.is_hemisphere = hemisphere
	m.radial_segments = 8
	m.rings = 4
	m.material = _mat(c)
	return _add_mesh(parent, m, pos)


func _cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, c: Color) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 8
	m.rings = 0
	m.material = _mat(c)
	return _add_mesh(parent, m, pos)


## Zylinder entlang der Z-Achse (Läufe).
func _cylinder_z(parent: Node3D, radius: float, length: float, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := _cylinder(parent, radius, radius, length, pos, c)
	mi.rotation.x = PI / 2.0
	return mi
