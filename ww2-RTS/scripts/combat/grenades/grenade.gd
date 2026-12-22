class_name Grenade
extends RigidBody3D
## Eine geworfene Handgranate: fliegt als Physikkörper, prallt ab, rollt aus
## und explodiert nach Ablauf des Zünders.
##
## Ablauf: [method launch] (vom [SoldierGrenadier]) → Flug → erster Aufschlag
## ([signal GameEvents.grenade_landed], Soldaten in Sicht werden gewarnt:
## [GrenadeAlarm]) → Explosion ([signal GameEvents.explosion], Wirkung:
## [GrenadeBlast]). Die Optik kommt von "Graphics-Modelling"
## ([member GrenadeData.visual_scene]), sonst ein Platzhalter.
##
## Eine Rauchgranate ([member GrenadeData.is_smoke]) fliegt genauso, warnt aber
## niemanden und legt statt der Explosion eine [SmokeCloud].
##
## Die Granate blockiert weder Sicht noch Wege (Ebene 0) und prallt nur an
## Welt und zerstörbaren Objekten ab, nicht an Soldaten.

## Masse in kg (beide Typen etwa 0,6 kg).
const GRENADE_MASS: float = 0.6
## Ab dieser Geschwindigkeit (m/s) ohne Bodenberührung gilt sie als liegend.
const REST_SPEED: float = 0.4
## So hoch über dem Liegepunkt (m) wird die Wirkung berechnet.
const BLAST_HEIGHT: float = 0.15
## Dämpfung nach dem ersten Aufschlag, damit die Granate nur kurz ausrollt.
const GROUND_LINEAR_DAMP: float = 4.0
const GROUND_ANGULAR_DAMP: float = 6.0
## Farbe des Platzhalters.
const PLACEHOLDER_COLOR: Color = Color(0.22, 0.25, 0.18)

## Granatentyp.
var _data: GrenadeData
## Partei des Werfers (nur zur Auskunft, Splitter treffen alle).
var _faction: Faction.Id = Faction.Id.GERMAN
## Restzeit des Zünders in Sekunden.
var _fuse_left: float = 0.0
## Schon aufgeschlagen?
var _landed: bool = false
## Schon explodiert?
var _exploded: bool = false
## Flugzeit seit dem Loslassen (s).
var _airtime: float = 0.0


## Legt Typ und Partei fest. Vor dem Einfügen in den Szenenbaum aufrufen.
func setup(data: GrenadeData, faction: Faction.Id) -> void:
	_data = data
	_faction = faction
	_fuse_left = data.fuse_time


## Baut Kollision, Physik und Optik auf.
func _ready() -> void:
	assert(_data != null, "Grenade.setup() fehlt.")
	add_to_group(&"grenades")
	collision_layer = 0
	collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
	mass = GRENADE_MASS
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	# Im Flug ohne Luftwiderstand, damit die Wurfparabel stimmt.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 1.5
	var material := PhysicsMaterial.new()
	material.bounce = 0.25
	material.friction = 0.9
	material.rough = true
	physics_material_override = material
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.05
	shape.shape = sphere
	add_child(shape)
	add_child(_build_visual())
	body_entered.connect(_on_body_entered)


## Wirft die Granate von [param from] mit der Geschwindigkeit [param velocity] ab.
func launch(from: Vector3, velocity: Vector3) -> void:
	global_position = from
	linear_velocity = velocity
	angular_velocity = Vector3(randf_range(-8.0, 8.0), randf_range(-3.0, 3.0), randf_range(-8.0, 8.0))


## Liefert den Granatentyp.
func get_data() -> GrenadeData:
	return _data


## Liefert die Restzeit des Zünders in Sekunden.
func get_fuse_left() -> float:
	return _fuse_left


## Zünder herunterzählen; liegt die Granate, ohne je etwas berührt zu haben
## (z. B. sehr flacher Aufprall), gilt sie trotzdem als gelandet.
func _physics_process(delta: float) -> void:
	_fuse_left -= delta
	_airtime += delta
	if not _landed and _airtime > 0.3 and linear_velocity.length() < REST_SPEED:
		_land(null)
	if _fuse_left <= 0.0:
		_explode()


## Erster Aufschlag.
func _on_body_entered(body: Node) -> void:
	if not _landed:
		_land(body)


## Meldet den Aufschlag und warnt Soldaten, die ihn sehen.
func _land(body: Node) -> void:
	_landed = true
	linear_damp = GROUND_LINEAR_DAMP
	angular_damp = GROUND_ANGULAR_DAMP
	GameEvents.grenade_landed.emit(global_position, Surface.of(body) if body else Surface.GROUND)
	if not _data.is_smoke:
		GrenadeAlarm.new(get_world_3d().direct_space_state).raise(self)


## Zünder abgelaufen: Rauch legen oder explodieren (Ereignis senden, Wirkung
## berechnen), dann verschwinden.
func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	if _data.is_smoke:
		SmokeCloud.spawn(get_parent(), global_position, _data)
		queue_free()
		return
	var point := global_position + Vector3.UP * BLAST_HEIGHT
	GameEvents.explosion.emit(point, _data.power)
	GrenadeBlast.new(get_world_3d().direct_space_state).apply(point, _data, get_tree())
	queue_free()


## Liefert die Optik: Szene von "Graphics-Modelling" oder einen Platzhalter.
func _build_visual() -> Node3D:
	if ResourceLoader.exists(_data.visual_scene):
		var scene := load(_data.visual_scene) as PackedScene
		if scene:
			return scene.instantiate() as Node3D
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.03
	capsule.height = 0.12
	mesh.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = PLACEHOLDER_COLOR
	mesh.material_override = material
	return mesh
