class_name Soldier
extends CharacterBody3D
## Ein einzelner Soldat: läuft per Wegfindung zu seinem Ziel, bezieht dort
## Deckung und wählt seine Haltung (stehen/hocken/liegen).
## Wird komplett im Code aufgebaut, damit keine eigene Szene nötig ist.

enum Faction { GERMAN, SOVIET }
enum Stance { STAND, CROUCH, PRONE }
enum Role { RIFLEMAN, LEADER, MACHINE_GUNNER }

## Geschwindigkeit je Haltung in m/s.
const SPEED: Dictionary = { Stance.STAND: 3.0, Stance.CROUCH: 1.6, Stance.PRONE: 0.6 }
const ARRIVE_DISTANCE: float = 0.2
## Ab dieser Restentfernung läuft der Soldat direkt aufs Ziel statt dem Pfad zu folgen.
const DIRECT_APPROACH_DISTANCE: float = 1.5
const TURN_SPEED: float = 10.0
const GRAVITY: float = 9.8

const LAYER_WORLD: int = 1
const LAYER_UNITS: int = 2
const LAYER_DESTRUCTIBLE: int = 4

var faction: Faction = Faction.GERMAN
var role: Role = Role.RIFLEMAN
var weapon_id: StringName
var squad: Squad

var stance: Stance = Stance.STAND
## Vom Spieler befohlene Haltung, -1 = automatisch.
var stance_override: int = -1
var current_cover: CoverPoint = null

var _agent: NavigationAgent3D
var _model: SoldierModel
var _ring: MeshInstance3D

var _has_target: bool = false
var _target_pos: Vector3
var _target_facing: Vector3 = Vector3.FORWARD
var _target_cover: CoverPoint = null
var _stuck_time: float = 0.0


func _ready() -> void:
	add_to_group(&"soldiers")
	collision_layer = LAYER_UNITS
	collision_mask = LAYER_WORLD | LAYER_DESTRUCTIBLE  # Soldaten laufen durcheinander hindurch

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	col.shape = capsule
	col.position.y = 0.9
	add_child(col)

	_agent = NavigationAgent3D.new()
	_agent.radius = 0.3
	_agent.height = 1.8
	_agent.path_desired_distance = 0.7
	_agent.target_desired_distance = ARRIVE_DISTANCE
	add_child(_agent)

	weapon_id = Weapons.for_role(faction, role)
	_model = SoldierModel.new()
	add_child(_model)
	_model.build(faction, weapon_id)

	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.52
	torus.rings = 16
	torus.ring_segments = 4
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.45, 1.0, 0.45)
	torus.material = ring_mat
	_ring.mesh = torus
	_ring.scale = Vector3(1.0, 0.2, 1.0)
	_ring.position.y = 0.05
	_ring.visible = false
	add_child(_ring)

	_target_facing = -global_basis.z


# ---------------------------------------------------------------- Befehle

## Zu einer Position laufen. cover = Deckungspunkt, der dort bezogen wird (oder null).
func move_to(pos: Vector3, facing: Vector3, cover: CoverPoint = null) -> void:
	release_cover()
	_target_cover = cover
	if cover:
		cover.occupant = self
	_target_pos = pos
	_target_facing = Vector3(facing.x, 0.0, facing.z).normalized()
	_has_target = true
	_stuck_time = 0.0
	_agent.target_position = pos


func release_cover() -> void:
	for cp: CoverPoint in [current_cover, _target_cover]:
		if cp and cp.occupant == self:
			cp.occupant = null
	current_cover = null
	_target_cover = null


func set_stance_override(value: int) -> void:
	stance_override = value


func set_selected(value: bool) -> void:
	_ring.visible = value


func is_alive() -> bool:
	return true  # Schritt 3: Treffer und Tod


func is_moving() -> bool:
	return _has_target


# ---------------------------------------------------------------- Ablauf

func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if _has_target:
		desired = _compute_desired_velocity(delta)

	var horizontal_speed := desired.length()
	var moving := horizontal_speed > 0.05
	stance = _resolve_stance(moving)

	# Drehen: beim Laufen in Laufrichtung, sonst zur befohlenen Blickrichtung.
	var look := desired if moving else _target_facing
	if look.length_squared() > 0.001:
		var target_yaw := atan2(-look.x, -look.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-TURN_SPEED * delta))

	velocity.x = desired.x
	velocity.z = desired.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	_model.update_pose(stance, horizontal_speed, delta)


func _compute_desired_velocity(delta: float) -> Vector3:
	var to_target := _target_pos - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	if dist <= ARRIVE_DISTANCE:
		_arrive()
		return Vector3.ZERO

	# Solange das Navigationsnetz noch berechnet wird, warten.
	if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) == 0:
		return Vector3.ZERO

	var speed: float = SPEED[_resolve_stance(true)]
	var dir: Vector3
	var next := _agent.get_next_path_position()
	if dist < DIRECT_APPROACH_DISTANCE or _agent.is_navigation_finished():
		dir = to_target / dist
		speed = minf(speed, dist * 3.0 + 0.3)
	else:
		dir = next - global_position
		dir.y = 0.0
		dir = dir.normalized()

	# Kommt der Soldat nicht weiter (z. B. Ziel knapp außerhalb der begehbaren Fläche), gilt er als angekommen.
	if get_real_velocity().length() < 0.2:
		_stuck_time += delta
		if _stuck_time > 1.0:
			_arrive()
			return Vector3.ZERO
	else:
		_stuck_time = 0.0

	return dir * speed


func _arrive() -> void:
	_has_target = false
	_stuck_time = 0.0
	if _target_cover:
		current_cover = _target_cover
		_target_cover = null


func _resolve_stance(moving: bool) -> Stance:
	if stance_override >= 0:
		return stance_override as Stance
	if moving:
		return Stance.STAND
	if current_cover:
		return Stance.STAND if current_cover.cover_type == CoverPoint.CoverType.WINDOW else Stance.CROUCH
	return Stance.STAND
