extends Node
## Autoload "CombatEffects": einfache Platzhalter-Effekte für den Kampf.
##
## Entwurfsmuster: [b]Observer[/b] (hört nur auf [code]GameEvents[/code]) und
## [b]Prototype[/b] (jeder Effekt wird einmal gebaut und für jede Verwendung
## kopiert). Die Spiellogik kennt diese Klasse nicht; "Graphics-Modelling"
## kann sie jederzeit durch echte Effekte ersetzen, indem ein eigener Dienst
## dieselben Signale abonniert und dieser Autoload entfernt wird.
##
## Effekte: Leuchtspur ([signal GameEvents.bullet_path]), Mündungsblitz
## ([signal GameEvents.shot_fired]), Einschlag ([signal GameEvents.bullet_impact]),
## Explosion ([signal GameEvents.explosion]): Gibt es die Explosionsszene von
## "Graphics-Modelling" ([constant EXPLOSION_SCENE]), wird sie gezeigt, sonst
## ein Platzhalter-Feuerball.
##
## Der Einschlag ist kein Platzhalter mehr: [ImpactEffects] von
## "Graphics-Modelling" lässt je nach Oberfläche Erd-, Stein-, Holz- oder
## Blutteilchen fliegen und eine pixelige Staub- oder Blutwolke entstehen.
## Diese Klasse reicht nur Ort, Oberfläche und Schussrichtung weiter.

## Explosionsszene von "Graphics-Modelling" (entfernt sich selbst).
const EXPLOSION_SCENE: String = "res://scenes/effects/grenade_explosion.tscn"
## Dauer und größter Radius des Platzhalter-Feuerballs.
const BLAST_DURATION: float = 0.5
const BLAST_RADIUS: float = 2.5

## Sichtbare Fluggeschwindigkeit der Leuchtspur in m/s (langsamer als echt, damit man sie sieht).
const TRACER_SPEED: float = 700.0
## Länge des Leuchtspur-Strichs in Metern.
const TRACER_LENGTH: float = 6.0
## Dauer des Mündungsblitzes in Sekunden.
const FLASH_DURATION: float = 0.05
## Kürzeste Flugstrecke in Metern, aus der eine Schussrichtung abgeleitet wird.
const MIN_INCOMING_DISTANCE: float = 0.5

## Vorlage der Leuchtspur.
var _tracer_prototype: MeshInstance3D
## Vorlage des Mündungsblitzes.
var _flash_prototype: Node3D
## Einschlagseffekte von "Graphics-Modelling" (Teilchen und Pixelwolke je Oberfläche).
var _impacts := ImpactEffects.new()
## Mündung des letzten Schusses und das Bild, in dem er fiel. Daraus ergibt
## sich die Flugrichtung für den Einschlag desselben Schusses
## ([signal GameEvents.shot_fired] kommt vor [signal GameEvents.bullet_impact]).
var _last_muzzle: Vector3 = Vector3.ZERO
var _last_shot_frame: int = -1
## Explosionsszene von "Graphics-Modelling" oder [code]null[/code].
var _explosion_scene: PackedScene = null


## Baut die Vorlagen und abonniert die Kampfereignisse.
func _ready() -> void:
	_tracer_prototype = _build_tracer()
	_flash_prototype = _build_flash()
	GameEvents.bullet_path.connect(_on_bullet_path)
	GameEvents.shot_fired.connect(_on_shot_fired)
	GameEvents.bullet_impact.connect(_on_bullet_impact)
	GameEvents.explosion.connect(_on_explosion)
	if ResourceLoader.exists(EXPLOSION_SCENE):
		_explosion_scene = load(EXPLOSION_SCENE) as PackedScene


## Gibt die nie angezeigten Vorlagen frei.
func _exit_tree() -> void:
	for prototype: Node in [_tracer_prototype, _flash_prototype]:
		prototype.free()
	_impacts.free_prototypes()


## Leuchtspur: ein heller Strich fliegt von [param from] nach [param to].
func _on_bullet_path(from: Vector3, to: Vector3, _weapon_id: StringName, tracer: bool) -> void:
	var world := _world_root()
	if not tracer or world == null or from.distance_to(to) < 1.0:
		return
	var streak := _tracer_prototype.duplicate() as MeshInstance3D
	world.add_child(streak)
	streak.global_position = from
	streak.look_at(to, _up_for(to - from))
	var tween := streak.create_tween()
	tween.tween_property(streak, "global_position", to, from.distance_to(to) / TRACER_SPEED)
	tween.tween_callback(streak.queue_free)


## Mündungsblitz am Ort des Schusses.
func _on_shot_fired(_weapon_id: StringName, muzzle_position: Vector3, _direction: Vector3, _faction: Faction.Id) -> void:
	_last_muzzle = muzzle_position
	_last_shot_frame = Engine.get_process_frames()
	var world := _world_root()
	if world == null:
		return
	var flash := _flash_prototype.duplicate() as Node3D
	world.add_child(flash)
	flash.global_position = muzzle_position
	get_tree().create_timer(FLASH_DURATION).timeout.connect(flash.queue_free)


## Einschlag: Teilchen und Pixelwolke passend zur Oberfläche ([ImpactEffects]).
func _on_bullet_impact(position: Vector3, surface: StringName) -> void:
	var world := _world_root()
	if world == null:
		return
	_impacts.spawn(world, position, surface, _incoming_direction(position))


## Flugrichtung der Kugel, die bei [param position] einschlägt: von der Mündung
## des Schusses aus demselben Bild zum Einschlag. Nullvektor, wenn unbekannt.
func _incoming_direction(position: Vector3) -> Vector3:
	if _last_shot_frame != Engine.get_process_frames():
		return Vector3.ZERO
	var path := position - _last_muzzle
	if path.length() < MIN_INCOMING_DISTANCE:
		return Vector3.ZERO
	return path.normalized()


## Explosion: Szene von "Graphics-Modelling" oder Platzhalter-Feuerball mit Licht.
func _on_explosion(position: Vector3, power: float) -> void:
	var world := _world_root()
	if world == null:
		return
	if _explosion_scene:
		var effect := _explosion_scene.instantiate() as Node3D
		if &"power" in effect:
			effect.set(&"power", power)
		world.add_child(effect)
		effect.global_position = position
		return
	var ball := _build_blast()
	world.add_child(ball)
	ball.global_position = position
	var tween := ball.create_tween()
	tween.tween_property(ball, ^"scale", Vector3.ONE * BLAST_RADIUS * power, BLAST_DURATION)
	tween.parallel().tween_property(ball.get_child(0), ^"light_energy", 0.0, BLAST_DURATION)
	tween.tween_callback(ball.queue_free)


## Baut den Platzhalter-Feuerball (Einheitskugel mit Licht).
static func _build_blast() -> Node3D:
	var root := Node3D.new()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 8.0
	light.omni_range = 12.0
	root.add_child(light)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.material = _unshaded(Color(1.0, 0.6, 0.2))
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	root.scale = Vector3.ONE * 0.2
	return root


## Liefert den Knoten, unter dem Effekte erscheinen (die aktuelle Szene).
func _world_root() -> Node:
	return get_tree().current_scene


## Liefert eine Hoch-Richtung, die nicht parallel zu [param direction] ist (für look_at).
static func _up_for(direction: Vector3) -> Vector3:
	return Vector3.RIGHT if absf(direction.normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP


## Baut die Vorlage der Leuchtspur (Strich entlang -Z, endet am Knotenursprung).
static func _build_tracer() -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, TRACER_LENGTH)
	box.material = _unshaded(Color(1.0, 0.75, 0.35))
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := MeshInstance3D.new()
	root.add_child(mesh)
	mesh.position.z = TRACER_LENGTH / 2.0  # Strich liegt hinter der Spitze
	return root


## Baut die Vorlage des Mündungsblitzes (Licht und kleine Kugel).
static func _build_flash() -> Node3D:
	var root := Node3D.new()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.5)
	light.light_energy = 3.0
	light.omni_range = 4.0
	root.add_child(light)
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	sphere.material = _unshaded(Color(1.0, 0.9, 0.6))
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	root.add_child(mesh)
	return root


## Erzeugt ein unbeleuchtetes Material in [param color].
static func _unshaded(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
