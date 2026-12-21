class_name Tank
extends Node3D
## Ein Panzer als Kampfeinheit: Modell, Körper, Panzerung und drei
## Waffenstationen, die selbstständig Gegner bekämpfen.
##
## Stand 21.12.2026: Der Panzer steht und schießt. Fahren, Auswahl und Befehle
## des Spielers gibt es noch nicht; die Schnittstelle dafür ist vorbereitet
## ([method set_hold_fire], [method get_main_gun]).
##
## Aufbau (Kinder entstehen beim Start, bis auf das Modell):
## [codeblock]
## Tank (Node3D, Gruppe "tanks")
## ├─ Visual (TankVisual)     Modell von "Graphics-Modelling"
## └─ Body (StaticBody3D)     Körper: sperrt Sicht, Kugeln und Wege, Oberfläche Metall
## [/codeblock]
## Steht in der Szene schon ein Kind [code]Visual[/code] (so in
## [code]scenes/vehicles/tank_unit_*.tscn[/code], damit der Panzer im Editor zu
## sehen ist), übernimmt der Panzer dessen Typ. Sonst baut er das Modell aus
## [member kind] und [member variant] ([method create]).
##
## Zusammenarbeit: [TankSpec] (Kampfwerte, Flyweight), [TankObserver]
## (Aufklärung), [TankTurret] (Richtantrieb), [TankWeaponStation] mit
## [TankMainGun], [TankCoaxialMg] und [TankBowMg] (Template Method),
## [TankTargetSelector] (Strategy), [MountedShotResolver] (Kugeln und
## Flugbahnen), [TankArmor] (Durchschlag). Alle Ereignisse laufen wie bei den
## Soldaten über [code]GameEvents[/code]; Klang und Effekte hören dort zu.
## Die Partei ergibt sich aus dem Typ (T-34 sowjetisch, Panzer III und IV deutsch).

## Der Panzer wurde zerstört und ist jetzt ein Wrack.
signal destroyed(tank: Tank)
## Eine Granate hat durchgeschlagen, der Panzer kämpft aber weiter.
signal damaged(tank: Tank)
## Eine Granate ist an der Seite [param facing] abgeprallt.
signal shell_bounced(tank: Tank, facing: TankArmor.Facing)

## Zustand des Panzers.
enum Condition {
	INTACT,     ## unbeschädigt
	DAMAGED,    ## durchschlagen, kämpft weiter; der nächste Durchschlag zerstört ihn
	DESTROYED,  ## Wrack
}

## Szenengruppe aller fahrbereiten Panzer.
const GROUP: StringName = &"tanks"
## Szenengruppe der Wracks.
const WRECK_GROUP: StringName = &"tank_wrecks"
## Name des Modell-Kindes.
const VISUAL_NODE: String = "Visual"
## Chance, dass der erste Durchschlag den Panzer sofort zerstört.
const KNOCK_OUT_CHANCE: float = 0.65
## Stärke der Explosion eines zerstörten Panzers für Effekt und Klang
## (1.0 = Handgranate).
const WRECK_BLAST_POWER: float = 2.5
## Radius und Abstand des Turmkörpers vom Rand des Modells (Meter).
const TURRET_BODY_RADIUS: float = 0.95
## Die Beobachter schauen so weit (m) über das Turmdach.
const EYE_ABOVE_ROOF: float = 0.15
## Zielpunkt eines Panzers: dieser Anteil seiner Höhe über dem Boden.
const AIM_HEIGHT_FRACTION: float = 0.55
## Zuschlag (m) auf die halbe Wannenlänge für den Radius um den Panzer, in dem
## eigene Schüsse und Blicke nicht am eigenen Körper hängen bleiben.
const BOUNDING_MARGIN: float = 0.8

## Panzertyp. Wird von einem vorhandenen Kind [code]Visual[/code] überschrieben.
@export var kind: TankBlueprint.Kind = TankBlueprint.Kind.T34
## Ausführung des Modells (−1 = aus der Position gewählt).
@export_range(-1, 2) var variant: int = -1
## Feuerverbot: Der Panzer bekämpft keine Ziele, solange es gilt.
@export var hold_fire: bool = false

## Kampfwerte des Typs (Flyweight).
var _spec: TankSpec
## Modell.
var _visual: TankVisual
## Körper für Sicht, Kugeln und Wege.
var _body: StaticBody3D
## Zustand.
var _condition: Condition = Condition.INTACT
## Sichtlinien-Dienst der Welt.
var _los: LineOfSight
## Schussausführung für MG-Kugeln und Flugbahnen.
var _resolver: MountedShotResolver
## Aufklärung.
var _observer: TankObserver
## Richtantrieb des Turms.
var _turret: TankTurret
## Waffenstationen.
var _main_gun: TankMainGun
var _coaxial_mg: TankCoaxialMg
var _bow_mg: TankBowMg
## Alle Stationen in der Reihenfolge ihrer Schritte (die Kanone zuerst, weil
## sie den Turm dreht).
var _stations: Array[TankWeaponStation] = []
## Zufallsgenerator für Durchschläge.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


# ================================================================ Erzeugung

## Erzeugt einen Panzer vom Typ [param tank_kind] in der Ausführung
## [param tank_variant] (Fabrikmethode für Code, der Panzer aufstellt). Er
## muss danach noch in die Szene gehängt und platziert werden.
static func create(tank_kind: TankBlueprint.Kind, tank_variant: int = -1) -> Tank:
	var tank := Tank.new()
	tank.kind = tank_kind
	tank.variant = tank_variant
	tank.name = "Tank%s" % String(TankBlueprint.for_kind(tank_kind).id).capitalize()
	return tank


## Baut Modell, Körper und Waffenstationen auf.
func _ready() -> void:
	add_to_group(GROUP)
	_rng.randomize()
	_adopt_or_build_visual()
	_spec = TankSpec.for_kind(kind)
	_build_body()
	_los = LineOfSight.new(get_world_3d().direct_space_state)
	_resolver = MountedShotResolver.new(_los)
	_observer = TankObserver.new(self)
	_turret = TankTurret.new(_visual, _spec)
	var selector := NearestThreatTargetSelector.new(_observer)
	_main_gun = TankMainGun.new(self, selector)
	_coaxial_mg = TankCoaxialMg.new(self)
	_bow_mg = TankBowMg.new(self, selector)
	_stations = [_main_gun, _coaxial_mg, _bow_mg]


## Übernimmt das Modell aus der Szene oder baut es aus [member kind].
func _adopt_or_build_visual() -> void:
	_visual = get_node_or_null(VISUAL_NODE) as TankVisual
	if _visual:
		kind = _visual.kind
		return
	_visual = TankVisual.new()
	_visual.name = VISUAL_NODE
	_visual.kind = kind
	_visual.variant = variant
	add_child(_visual)


## Erzeugt den Körper: ein Kasten um die Wanne und ein Zylinder für den Turm.
## Er liegt auf der Ebene [constant PhysicsLayers.WORLD] und sperrt damit Sicht,
## Kugeln und Wege wie ein Gebäude; Einschläge klingen und funken nach Metall.
func _build_body() -> void:
	var bp := get_blueprint()
	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.collision_layer = PhysicsLayers.WORLD
	_body.collision_mask = 0
	_body.set_meta(&"surface", Surface.METAL)
	var hull_bounds := bp.hull_bounds()
	var hull := CollisionShape3D.new()
	hull.name = "Hull"
	var hull_box := BoxShape3D.new()
	hull_box.size = hull_bounds.size
	hull.shape = hull_box
	hull.position = hull_bounds.get_center()
	_body.add_child(hull)
	var turret := CollisionShape3D.new()
	turret.name = "Turret"
	var turret_shape := CylinderShape3D.new()
	turret_shape.radius = TURRET_BODY_RADIUS
	turret_shape.height = maxf(bp.height - bp.turret_pivot.y, 0.2)
	turret.shape = turret_shape
	turret.position = bp.turret_pivot + Vector3.UP * turret_shape.height * 0.5
	_body.add_child(turret)
	add_child(_body)


# ================================================================ Befehle

## Verhängt ([param hold] = true) oder hebt das Feuerverbot auf.
func set_hold_fire(hold: bool) -> void:
	hold_fire = hold


## Liefert [code]true[/code], wenn der Panzer Feuerverbot hat.
func is_holding_fire() -> bool:
	return hold_fire


# ================================================================ Treffer

## Verarbeitet den Treffer einer panzerbrechenden Granate mit
## [param penetration] Millimetern Durchschlag, die aus der Flugrichtung
## [param direction] bei [param point] einschlägt. Die getroffene Seite und
## ihre Panzerung entscheiden ([TankArmor]). Liefert [code]true[/code], wenn
## die Granate durchgeschlagen hat. Auch für spätere Panzerabwehrwaffen der
## Infanterie gedacht.
func receive_shell(penetration: float, direction: Vector3, point: Vector3) -> bool:
	if not is_alive():
		return false
	var facing := TankArmor.facing_of(global_basis, direction)
	GameEvents.bullet_impact.emit(point, Surface.METAL)
	if _rng.randf() >= TankArmor.penetration_chance(penetration, _spec.armor(facing)):
		shell_bounced.emit(self, facing)
		return false
	if _condition == Condition.DAMAGED or _rng.randf() < KNOCK_OUT_CHANCE:
		destroy()
	else:
		_condition = Condition.DAMAGED
		damaged.emit(self)
	return true


## Zerstört den Panzer: Die Waffen schweigen, das Modell wird zum
## ausgebrannten Wrack, der Körper bleibt als Hindernis stehen.
func destroy() -> void:
	if not is_alive():
		return
	_condition = Condition.DESTROYED
	for station in _stations:
		station.stop()
	remove_from_group(GROUP)
	add_to_group(WRECK_GROUP)
	_visual.build(kind, _visual.get_variant(), true)
	GameEvents.explosion.emit(get_aim_point(), WRECK_BLAST_POWER)
	destroyed.emit(self)


# ================================================================ Abfragen

## Liefert [code]true[/code], solange der Panzer kämpfen kann.
func is_alive() -> bool:
	return _condition != Condition.DESTROYED


## Liefert den Zustand des Panzers.
func get_condition() -> Condition:
	return _condition


## Liefert die Partei (aus dem Typ).
func get_faction() -> Faction.Id:
	return get_blueprint().faction as Faction.Id


## Liefert die Kampfwerte des Typs.
func get_spec() -> TankSpec:
	return _spec


## Liefert den Bauplan des Modells (Maße, Drehpunkte, Richtbereich).
func get_blueprint() -> TankBlueprint:
	return TankBlueprint.for_kind(kind)


## Liefert das Modell.
func get_visual() -> TankVisual:
	return _visual


## Liefert den Körper (für Tests und Werkzeuge).
func get_body() -> StaticBody3D:
	return _body


## Liefert den Richtantrieb des Turms.
func get_turret() -> TankTurret:
	return _turret


## Liefert die Aufklärung.
func get_observer() -> TankObserver:
	return _observer


## Liefert die Kanone.
func get_main_gun() -> TankMainGun:
	return _main_gun


## Liefert das achsparallele MG.
func get_coaxial_mg() -> TankCoaxialMg:
	return _coaxial_mg


## Liefert das Bug-MG.
func get_bow_mg() -> TankBowMg:
	return _bow_mg


## Liefert alle Waffenstationen (Kanone, achsparalleles MG, Bug-MG).
func get_stations() -> Array[TankWeaponStation]:
	return _stations.duplicate()


## Liefert den Sichtlinien-Dienst der Welt.
func get_line_of_sight() -> LineOfSight:
	return _los


## Liefert die Schussausführung des Panzers.
func get_shot_resolver() -> MountedShotResolver:
	return _resolver


## Liefert den Punkt, auf den Gegner zielen: die Mitte des Panzers.
func get_aim_point() -> Vector3:
	return global_position + global_basis.y.normalized() * get_blueprint().height * AIM_HEIGHT_FRACTION


## Liefert die Augenhöhe der Besatzung: knapp über dem Turmdach.
func get_eye_position() -> Vector3:
	var bp := get_blueprint()
	return global_transform * Vector3(bp.turret_pivot.x, bp.height + EYE_ABOVE_ROOF, bp.turret_pivot.z)


## Liefert den Radius um den Panzer, in dem eigene Schüsse und Blicke nicht am
## eigenen Körper hängen bleiben und in dem für Gegner der Panzer selbst das
## Ziel ist.
func get_bounding_radius() -> float:
	return get_blueprint().hull_length * 0.5 + BOUNDING_MARGIN


## Liefert [code]true[/code], wenn von [param from] (ein Punkt am eigenen
## Panzer) eine freie Schussbahn zu [param target] besteht. Gelände, Gebäude
## und andere Panzer sperren; Bäume und Zäune zählen als durchlässig (ob sie
## ein Geschoss abfangen, würfelt die Schussausführung).
func has_line_of_fire(from: Vector3, target: Node3D) -> bool:
	var hit := _los.trace_between(from, CombatTarget.aim_point_of(target), get_bounding_radius(),
			CombatTarget.clear_radius_of(target))
	return not hit.is_hit or hit.collider is Destructible


# ================================================================ Ablauf

## Ein Schritt: beobachten, dann jede Waffenstation.
func _physics_process(delta: float) -> void:
	if not is_alive():
		return
	_observer.update(delta)
	var may_engage := not hold_fire
	for station in _stations:
		station.update(delta, may_engage)
