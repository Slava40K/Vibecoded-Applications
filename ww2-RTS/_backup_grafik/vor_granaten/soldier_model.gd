class_name SoldierModel
extends Node3D
## Platzhalter-Soldat aus einfachen Formen mit prozeduraler Animation
## (Graphics-Modelling). Skelett: Hüfte, Oberkörper, Kopf, Ober-/Unterschenkel,
## Ober-/Unterarme mit Ellbogen. Die Hände greifen per IK (Zwei-Knochen-Lösung)
## immer an die Waffe, egal wie sie gehalten wird.
##
## Animationen: stehen (Atmen, Umsehen, Gewicht verlagern), gehen, rennen,
## hocken, in der Hocke schleichen, liegen, robben, auf der Stelle drehen,
## zielen, Rückstoß, nachladen, Treffer, drei Todesarten.
##
## Schnittstelle (Vertrag mit Gameplay-Logic, siehe HANDOFF.md):
## build(), update_pose(stance, speed, delta), play_fire(), play_hit(),
## play_death(direction), get_muzzle_position().
## Optional: set_running(on), set_aiming(on), play_reload().
##
## Achsen: Das Modell schaut nach -Z. Positive X-Drehung eines Beins schwingt
## es nach vorne, negative X-Drehung des Oberkörpers beugt ihn nach vorne.

const THIGH: float = 0.46
const SHIN: float = 0.46
const STAND_HIP: float = 0.92
const UPPER_ARM: float = 0.29
const FOREARM: float = 0.28
## Ab dieser Geschwindigkeit (m/s) beginnt der Laufstil "rennen", voll ab RUN_FULL.
const RUN_START: float = 2.4
const RUN_FULL: float = 3.3
const SHOULDERS: Array[Vector3] = [Vector3(-0.25, 0.48, 0.0), Vector3(0.25, 0.48, 0.0)]
## Ellbogen zeigen nach unten, außen und etwas nach hinten.
const ELBOW_POLES: Array[Vector3] = [Vector3(-0.7, -1.0, 0.35), Vector3(0.7, -1.0, 0.5)]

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

## Haltungen der Waffe im Raum des Oberkörpers: Position des Griffs und Drehung (Euler).
const HOLD_LOW := [Vector3(0.1, 0.24, -0.26), Vector3(-0.4, 0.15, 0.0)]       # schussbereit gesenkt
const HOLD_AIM := [Vector3(0.1, 0.43, -0.14), Vector3(0.0, 0.0, 0.0)]         # im Anschlag
const HOLD_RUN := [Vector3(0.02, 0.32, -0.22), Vector3(0.75, 0.55, 0.35)]     # quer vor der Brust
const HOLD_RELOAD := [Vector3(0.06, 0.22, -0.3), Vector3(-0.15, 0.5, 0.9)]    # gekippt zum Nachladen
const HOLD_PRONE := [Vector3(0.08, 0.5, -0.24), Vector3(PI / 2.0 - 0.15, 0.0, 0.0)]
const HOLD_PRONE_AIM := [Vector3(0.08, 0.64, -0.2), Vector3(PI / 2.0 - 0.04, 0.0, 0.0)]
const RELOAD_TIME: float = 2.2
const AIM_HOLD_TIME: float = 2.5

static var _materials: Dictionary = {}

var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _upper_arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _weapon_holder: Node3D
var _muzzle: Node3D
var _grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # links, rechts (im Raum der Waffe)

var _walk_phase: float = 0.0
var _lie: float = 0.0
var _run: float = 0.0
var _aim: float = 0.0
var _aim_timer: float = 0.0
var _forced_run: int = -1   # -1 = nach Geschwindigkeit, 0 = nein, 1 = ja
var _forced_aim: bool = false
var _reload_t: float = -1.0
var _recoil: float = 0.0
var _hit: float = 0.0
var _hit_side: float = 1.0
var _dead: bool = false
var _time: float = 0.0
var _look_yaw: float = 0.0
var _look_target: float = 0.0
var _next_look: float = 2.0
var _last_yaw: float = 0.0
var _hold_pos: Vector3 = HOLD_LOW[0]
var _hold_quat: Quaternion = Quaternion.from_euler(HOLD_LOW[1])


# ---------------------------------------------------------------- Aufbau

func build(faction: int, weapon_id: StringName) -> void:
	var u: Dictionary = UNIFORMS[faction]
	_time = randf() * 10.0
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
	_box(_torso, Vector3(0.12, 0.08, 0.12), Vector3(0.0, 0.52, 0.0), SKIN)          # Hals

	_head = _pivot(_torso, Vector3(0.0, 0.55, 0.0))
	_sphere(_head, 0.11, Vector3(0.0, 0.09, 0.0), SKIN)
	if faction == 0:
		_sphere(_head, 0.145, Vector3(0.0, 0.13, 0.01), u["helmet"], true)
		_cylinder(_head, 0.145, 0.175, 0.09, Vector3(0.0, 0.105, 0.015), u["helmet"])
	else:
		_sphere(_head, 0.14, Vector3(0.0, 0.13, 0.0), u["helmet"], true)
		_cylinder(_head, 0.14, 0.152, 0.035, Vector3(0.0, 0.12, 0.0), u["helmet"])

	for i in 2:
		var upper := _pivot(_torso, SHOULDERS[i])
		_box(upper, Vector3(0.11, UPPER_ARM, 0.12), Vector3(0.0, -UPPER_ARM / 2.0, 0.0), u["tunic"])
		var fore := _pivot(upper, Vector3(0.0, -UPPER_ARM, 0.0))
		_box(fore, Vector3(0.1, FOREARM - 0.03, 0.11), Vector3(0.0, -FOREARM / 2.0 + 0.02, 0.0), u["tunic"])
		_box(fore, Vector3(0.08, 0.08, 0.08), Vector3(0.0, -FOREARM, 0.0), SKIN)
		_upper_arms.append(upper)
		_forearms.append(fore)

	_weapon_holder = _pivot(_torso, HOLD_LOW[0])
	_build_weapon(_weapon_holder, weapon_id)
	var length: float = Weapons.get_data(weapon_id)["length"]
	_grips[1] = Vector3(0.0, -0.04, 0.02)                        # rechte Hand am Griff
	_grips[0] = Vector3(0.0, -0.03, -minf(0.42, length * 0.4))   # linke Hand vorne am Schaft
	_last_yaw = global_rotation.y if is_inside_tree() else 0.0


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
	if _dead or _body == null or delta <= 0.0:
		return
	_time += delta
	var moving := speed > 0.1

	# Drehen auf der Stelle erkennen: dann kleine Trippelschritte
	var yaw := global_rotation.y
	var turn_rate := absf(angle_difference(_last_yaw, yaw)) / delta
	_last_yaw = yaw
	var shuffle := not moving and stance != 2 and turn_rate > 0.8

	# Rennen und Zielen weich überblenden
	var run_target := 0.0
	if stance == 0 and moving:
		run_target = float(_forced_run) if _forced_run >= 0 else smoothstep(RUN_START, RUN_FULL, speed)
	_run = move_toward(_run, run_target, delta * 4.0)
	_aim_timer = maxf(_aim_timer - delta, 0.0)
	var aim_target := 1.0 if (_aim_timer > 0.0 or _forced_aim) else 0.0
	aim_target *= 1.0 - _run
	if moving and stance != 2:
		aim_target *= 0.6
	if _reload_t >= 0.0:
		aim_target = 0.0
	_aim = move_toward(_aim, aim_target, delta * 5.0)

	# Schrittphase: Schrittlänge je Gangart
	var stride := 0.75
	match stance:
		0:
			stride = lerpf(0.75, 1.15, _run)
		1:
			stride = 0.5
		2:
			stride = 0.32
	if moving:
		_walk_phase += delta * speed * PI / stride
	elif shuffle:
		_walk_phase += delta * minf(turn_rate, 6.0) * 2.5
	var ph := _walk_phase
	var gait := 1.0 if moving else (0.35 if shuffle else 0.0)
	var breath := sin(_time * 1.7)

	# Umsehen im Stand
	if not moving and _aim < 0.1:
		_next_look -= delta
		if _next_look <= 0.0:
			_next_look = randf_range(2.0, 6.0)
			_look_target = randf_range(-0.7, 0.7) if randf() < 0.6 else 0.0
	else:
		_look_target = 0.0
	_look_yaw = lerpf(_look_yaw, _look_target, 1.0 - exp(-3.0 * delta))

	var hip_y := STAND_HIP
	var hip_x := 0.0
	var hip_yaw := 0.0
	var thigh := [0.0, 0.0]
	var thigh_z := [-0.04, 0.04]
	var shin := [0.0, 0.0]
	var torso := Vector3.ZERO
	var head := Vector3(0.0, _look_yaw, 0.0)
	var lie := 0.0

	match stance:
		0:
			var amp := lerpf(0.45, 0.85, _run) * gait
			var knee := lerpf(0.7, 1.7, _run) * gait
			for i in 2:
				var p := ph + PI * float(i)
				thigh[i] = amp * sin(p) + 0.15 * _run * gait
				shin[i] = -0.12 * gait - knee * maxf(0.0, cos(p))
			hip_y = STAND_HIP - lerpf(0.02, 0.07, _run) * gait - lerpf(0.02, 0.05, _run) * absf(sin(ph)) * gait
			hip_yaw = -lerpf(0.06, 0.12, _run) * sin(ph) * gait
			torso.x = lerpf(-0.05, -0.32, _run) * gait - 0.03 + 0.015 * breath
			torso.y = lerpf(0.08, 0.16, _run) * sin(ph) * gait
			if not moving:
				hip_x = 0.025 * sin(_time * 0.45)   # Gewicht verlagern
				torso.z = -0.02 * sin(_time * 0.45)
		1:
			if moving:
				for i in 2:
					var p := ph + PI * float(i)
					thigh[i] = 0.65 + 0.4 * sin(p)
					shin[i] = -1.05 - 0.4 * maxf(0.0, cos(p))
				hip_y = 0.7 - 0.03 * absf(sin(ph))
				torso.x = -0.45
				torso.y = 0.06 * sin(ph)
			else:
				thigh = [1.4, -0.09]     # links Knie oben, rechts kniet
				shin = [-1.75, -1.48]
				hip_y = 0.53
				torso.x = -0.18 + 0.02 * breath
		2:
			lie = 1.0
			for i in 2:
				var p := ph + PI * float(i)
				thigh[i] = 0.1 + 0.25 * sin(p) * gait
				thigh_z[i] = (0.25 + 0.3 * maxf(0.0, sin(p)) * gait) * (-1.0 if i == 0 else 1.0)
				shin[i] = -0.25 - 0.9 * maxf(0.0, sin(p)) * gait
			torso.z = 0.08 * sin(ph) * gait
			torso.x = 0.01 * breath
			head.x = 0.6   # Kopf heben, nach vorne schauen

	# Zielen: Kopf an die Waffe
	head.x += -0.12 * _aim * (1.0 - lie)
	head.y = lerpf(head.y, 0.08, _aim)
	head.z = 0.1 * _aim * (1.0 - lie)

	var w := 1.0 - exp(-12.0 * delta)
	_hips.position.y = lerpf(_hips.position.y, hip_y, w)
	_hips.position.x = lerpf(_hips.position.x, hip_x, w)
	_hips.rotation.y = lerpf(_hips.rotation.y, hip_yaw, w)
	for i in 2:
		_thighs[i].rotation.x = lerpf(_thighs[i].rotation.x, thigh[i], w)
		_thighs[i].rotation.z = lerpf(_thighs[i].rotation.z, thigh_z[i], w)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, shin[i], w)

	# Rückstoß und Zusammenzucken klingen schnell ab
	_recoil *= exp(-22.0 * delta)
	_hit *= exp(-5.0 * delta)
	torso.x += (0.05 * _recoil + 0.4 * _hit) * (1.0 - lie)
	torso.z += 0.25 * _hit * _hit_side
	head.x += 0.3 * _hit
	_torso.rotation = _torso.rotation.lerp(torso, w)
	_head.rotation = _head.rotation.lerp(head, w)

	# Liegen: ganzen Körper an den Füßen nach vorne kippen und zur Mitte schieben.
	_lie = lerpf(_lie, lie, 1.0 - exp(-6.0 * delta))
	_body.rotation = Vector3(-PI / 2.0 * _lie, 0.0, 0.0)
	_body.position = Vector3(0.0, 0.13 * _lie, 0.85 * _lie)

	_update_weapon(delta, ph, gait, w)
	_solve_arms()


## Waffe zwischen den Haltungen überblenden, dazu Nachladen und Rückstoß.
func _update_weapon(delta: float, ph: float, gait: float, w: float) -> void:
	var pos: Vector3
	var quat: Quaternion
	var standing := 1.0 - _lie
	var low_pos: Vector3 = HOLD_LOW[0].lerp(HOLD_AIM[0], _aim).lerp(HOLD_RUN[0], _run)
	var low_q := Quaternion.from_euler(HOLD_LOW[1]).slerp(Quaternion.from_euler(HOLD_AIM[1]), _aim).slerp(Quaternion.from_euler(HOLD_RUN[1]), _run)
	var prone_pos: Vector3 = HOLD_PRONE[0].lerp(HOLD_PRONE_AIM[0], _aim)
	var prone_q := Quaternion.from_euler(HOLD_PRONE[1]).slerp(Quaternion.from_euler(HOLD_PRONE_AIM[1]), _aim)
	pos = prone_pos.lerp(low_pos, standing)
	quat = prone_q.slerp(low_q, standing)

	# Schritt-Wippen der Waffe
	pos.y += 0.015 * sin(ph * 2.0) * gait * standing
	if _lie > 0.5:
		pos.y += 0.06 * sin(ph) * gait   # beim Robben nach vorne schieben

	if _reload_t >= 0.0:
		_reload_t += delta
		var k := clampf(_reload_t / RELOAD_TIME, 0.0, 1.0)
		var r := sin(k * PI)
		pos = pos.lerp(HOLD_RELOAD[0] if standing > 0.5 else pos + Vector3(0.0, -0.1, 0.0), r)
		if standing > 0.5:
			quat = quat.slerp(Quaternion.from_euler(HOLD_RELOAD[1]), r)
		if _reload_t >= RELOAD_TIME:
			_reload_t = -1.0

	_hold_pos = _hold_pos.lerp(pos, w)
	_hold_quat = _hold_quat.slerp(quat, w)
	var b := Basis(_hold_quat)
	_weapon_holder.transform = Transform3D(b.rotated(b.x, 0.12 * _recoil), _hold_pos + b.z * 0.07 * _recoil)


## Arme per Zwei-Knochen-IK an die Griffpunkte der Waffe legen.
func _solve_arms() -> void:
	for i in 2:
		var target: Vector3 = _weapon_holder.transform * _grips[i]
		if i == 0 and _reload_t >= 0.0:
			# Linke Hand holt Munition aus der Tasche am Gürtel und kommt zurück
			var k := clampf(_reload_t / RELOAD_TIME, 0.0, 1.0)
			var pouch := Vector3(-0.1, 0.08, -0.16)
			target = target.lerp(pouch, smoothstep(0.1, 0.4, k) * (1.0 - smoothstep(0.6, 0.9, k)))
		_solve_arm(i, target)


func _solve_arm(i: int, target: Vector3) -> void:
	var s: Vector3 = SHOULDERS[i]
	var to := target - s
	var reach := UPPER_ARM + FOREARM - 0.002
	var d := clampf(to.length(), 0.08, reach)
	var dir := to.normalized() if to.length_squared() > 1e-8 else Vector3.DOWN
	var pole: Vector3 = ELBOW_POLES[i].normalized()
	var pole_dir := pole - dir * dir.dot(pole)
	if pole_dir.length_squared() < 1e-6:
		pole_dir = Vector3.BACK
	pole_dir = pole_dir.normalized()
	var cos_a := (UPPER_ARM * UPPER_ARM + d * d - FOREARM * FOREARM) / (2.0 * UPPER_ARM * d)
	var a := acos(clampf(cos_a, -1.0, 1.0))
	var elbow := s + (dir * cos(a) + pole_dir * sin(a)) * UPPER_ARM
	var hand := s + dir * d
	var upper_t := Transform3D(_limb_basis(elbow - s, pole_dir), s)
	var fore_t := Transform3D(_limb_basis(hand - elbow, pole_dir), elbow)
	_upper_arms[i].transform = upper_t
	_forearms[i].transform = upper_t.affine_inverse() * fore_t


## Basis für ein Glied, das entlang seiner lokalen -Y-Achse zeigt.
func _limb_basis(segment: Vector3, hint: Vector3) -> Basis:
	var y := -segment.normalized()
	var x := y.cross(hint)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


# ---------------------------------------------------------------- Kampf und Befehle

## Optional: Laufstil vorgeben (true = rennen, false = gehen). Ohne Aufruf
## entscheidet die Geschwindigkeit (ab RUN_START m/s).
func set_running(on: bool) -> void:
	_forced_run = 1 if on else 0


## Optional: Waffe dauerhaft im Anschlag halten (z. B. solange ein Ziel bekämpft wird).
func set_aiming(on: bool) -> void:
	_forced_aim = on


## Optional: Nachlade-Animation (etwa 2,2 s).
func play_reload() -> void:
	if not _dead:
		_reload_t = 0.0


## Rückstoß bei jedem Schuss (beim MG bis zu 15-mal pro Sekunde). Hebt die Waffe in den Anschlag.
func play_fire() -> void:
	if _dead:
		return
	_recoil = 1.0
	_aim_timer = AIM_HOLD_TIME
	_aim = maxf(_aim, 0.7)


## Zusammenzucken bei einer Verwundung.
func play_hit() -> void:
	if _dead:
		return
	_hit = 1.0
	_hit_side = -1.0 if randf() < 0.5 else 1.0


## Fällt in Richtung der Kugel ([param direction] in Weltkoordinaten), in einer
## von drei Arten: nach hinten/vorne kippen, in die Knie sacken, sich wegdrehen.
## Danach wird update_pose nicht mehr aufgerufen; der Körper bleibt liegen.
func play_death(direction: Vector3) -> void:
	if _dead or _body == null:
		return
	_dead = true
	var local := global_basis.inverse() * direction
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3(0.0, 0.0, 1.0)
	local = local.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5))

	var tween := create_tween().set_parallel(true)
	for i in 2:
		var arm_end := Vector3(randf_range(1.2, 2.6), 0.0, 0.6 * (-1.0 if i == 0 else 1.0))
		tween.tween_property(_upper_arms[i], "rotation", arm_end, 0.6)
		tween.tween_property(_forearms[i], "rotation", Vector3(randf_range(-0.8, -0.2), 0.0, 0.0), 0.6)
	tween.tween_property(_head, "rotation", Vector3(randf_range(-0.3, 0.5), randf_range(-0.8, 0.8), 0.0), 0.6)
	# Waffe rutscht aus den Händen
	tween.tween_property(_weapon_holder, "rotation", _weapon_holder.rotation + Vector3(0.0, 0.3, 1.3), 0.5).set_delay(0.2)
	tween.tween_property(_weapon_holder, "position", _weapon_holder.position + Vector3(0.25, -0.2, 0.1), 0.5).set_delay(0.2)

	if _lie > 0.5:
		# Liegt schon: nur zusammensacken
		tween.tween_property(_torso, "rotation", Vector3(0.15, 0.0, randf_range(-0.2, 0.2)), 0.4)
		for i in 2:
			tween.tween_property(_thighs[i], "rotation:z", 0.15 * (-1.0 if i == 0 else 1.0), 0.4)
		return

	var kind := randi() % 3
	var axis := Vector3.UP.cross(local).normalized()
	var fall := Quaternion(axis, PI / 2.0 - 0.08)
	var t := 0.75 if _hips.position.y > 0.7 else 0.5
	var delay := 0.0
	match kind:
		1:
			# In die Knie sacken, dann nach vorne kippen
			delay = 0.35
			fall = Quaternion(Vector3.RIGHT, -PI / 2.0 + 0.1)
			tween.tween_property(_hips, "position:y", 0.45, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			for i in 2:
				tween.tween_property(_thighs[i], "rotation:x", 1.3, 0.35)
				tween.tween_property(_shins[i], "rotation:x", -2.0, 0.35)
			tween.tween_property(_torso, "rotation:x", -0.4, 0.35)
		2:
			# Wegdrehen und seitlich fallen
			var spin := randf_range(1.0, 2.0) * (-1.0 if randf() < 0.5 else 1.0)
			fall = Quaternion(Vector3.UP, spin) * fall
			tween.tween_property(_torso, "rotation:y", spin * 0.3, t)
		_:
			tween.tween_property(_hips, "position:y", 0.75, t * 0.5)
			tween.tween_property(_torso, "rotation:x", -0.25 if local.z < 0.0 else 0.2, t)
			for i in 2:
				tween.tween_property(_thighs[i], "rotation:x", 0.35 if i == 0 else 0.05, t)
				tween.tween_property(_shins[i], "rotation:x", -0.6 if i == 0 else -0.15, t)
	tween.tween_property(_body, "quaternion", fall, t).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_body, "position", Vector3(0.0, 0.12, 0.0), t).set_delay(delay)
	if kind == 1:
		for i in 2:
			tween.tween_property(_thighs[i], "rotation:x", 0.2, t).set_delay(delay)
			tween.tween_property(_shins[i], "rotation:x", -0.5, t).set_delay(delay)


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
		m.set_shader_parameter(&"dirt_height", 0.0)  # Schlamm-Höhe passt nicht zu bewegten Figuren
		m.set_shader_parameter(&"grime_amount", 0.3)
		m.set_shader_parameter(&"grime_scale", 4.0)
		m.set_shader_parameter(&"streak_strength", 0.0)
		m.set_shader_parameter(&"saturation", 0.85)
		m.set_shader_parameter(&"brightness", 1.0)
		m.set_shader_parameter(&"self_light", 0.2)  # besser vom Boden abheben
		m.set_shader_parameter(&"local_pattern", true)
		m.set_shader_parameter(&"texel_density", 16.0)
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
