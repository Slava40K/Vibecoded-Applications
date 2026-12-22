class_name Tank
extends Node3D
## Ein Panzer als Kampfeinheit: Modell, Körper, Panzerung, drei
## Waffenstationen, die selbstständig Gegner bekämpfen, und ein Fahrwerk.
##
## Befehle: [method order_move] (fahre zu), [method order_attack] (greife
## einen Trupp oder Panzer an), [method order_stop] und [method set_hold_fire].
## Der Spieler erteilt sie über den [TankController]; dieselben Befehle laufen
## als [UnitCommand] über den [TankOrderAdapter] ([method as_order_receiver]).
##
## Aufbau (Kinder entstehen beim Start, bis auf das Modell):
## [codeblock]
## Tank (Node3D, Gruppe "tanks")
## ├─ Visual (TankVisual)     Modell von "Graphics-Modelling"
## ├─ Body (StaticBody3D)     Körper: sperrt Sicht, Kugeln und Wege, Oberfläche Metall
## └─ SelectionRing           Auswahlring am Boden (entsteht bei der ersten Auswahl)
## [/codeblock]
## Steht in der Szene schon ein Kind [code]Visual[/code] (so in
## [code]scenes/vehicles/tank_unit_*.tscn[/code], damit der Panzer im Editor zu
## sehen ist), übernimmt der Panzer dessen Typ. Sonst baut er das Modell aus
## [member kind] und [member variant] ([method create]).
##
## Zusammenarbeit: [TankSpec] (Kampfwerte, Flyweight), [TankObserver]
## (Aufklärung), [TankTurret] (Richtantrieb), [TankWeaponStation] mit
## [TankMainGun], [TankCoaxialMg] und [TankBowMg] (Template Method),
## [TankTargetSelector] (Strategy) mit [FocusTargetSelector] (Decorator),
## [MountedShotResolver] (Kugeln und Flugbahnen), [TankArmor] (Durchschlag),
## [TankDrive] (Fahrwerk) und [TankCommander] (Befehle, State). Alle Ereignisse laufen wie bei den
## Soldaten über [code]GameEvents[/code]; Klang und Effekte hören dort zu.
## Die Partei ergibt sich aus dem Typ (T-34 sowjetisch, Panzer III und IV deutsch).

## Der Panzer wurde zerstört und ist jetzt ein Wrack.
signal destroyed(tank: Tank)
## Eine Granate hat durchgeschlagen, der Panzer kämpft aber weiter.
signal damaged(tank: Tank)
## Eine Granate ist an der Seite [param facing] abgeprallt.
signal shell_bounced(tank: Tank, facing: TankArmor.Facing)
## Der Panzer wurde aus- oder abgewählt.
signal selection_changed(selected: bool)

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
## Faktor auf Trefferchance und Streuung aller Waffen während der Fahrt
## (1.0 = im Stand).
const MOVING_STABILITY: float = 0.4
## Zuschlag (m) auf die halbe Wannenlänge für den Radius um den Panzer, in dem
## eigene Schüsse und Blicke nicht am eigenen Körper hängen bleiben.
const BOUNDING_MARGIN: float = 0.8

## Panzertyp. Wird von einem vorhandenen Kind [code]Visual[/code] überschrieben.
@export var kind: TankBlueprint.Kind = TankBlueprint.Kind.T34
## Ausführung des Modells (−1 = aus der Position gewählt).
@export_range(-1, 2) var variant: int = -1
## Feuerverbot: Der Panzer bekämpft keine Ziele, solange es gilt.
@export var hold_fire: bool = false
## Gehört der Panzer dem Spieler? Dann lässt er sich auswählen und befehligen
## ([TankController]).
@export var player_controlled: bool = false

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
## Fahrwerk.
var _drive: TankDrive
## Kommandant (nimmt Befehle entgegen).
var _commander: TankCommander
## Ist der Panzer ausgewählt, und sein Auswahlring.
var _selected: bool = false
var _selection_ring: TankSelectionRing = null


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
	var selector := FocusTargetSelector.new(NearestThreatTargetSelector.new(_observer), _observer)
	_main_gun = TankMainGun.new(self, selector)
	_coaxial_mg = TankCoaxialMg.new(self)
	_bow_mg = TankBowMg.new(self, selector)
	_stations = [_main_gun, _coaxial_mg, _bow_mg]
	_drive = TankDrive.new(self)
	_commander = TankCommander.new(self, _drive, selector)
	if player_controlled:
		TankController.ensure_for.call_deferred(self)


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


## Befehl: fahre nach [param target]; am Ziel in Richtung [param facing]
## drehen ([constant Vector3.ZERO] = Fahrtrichtung behalten).
func order_move(target: Vector3, facing: Vector3 = Vector3.ZERO) -> void:
	if is_alive():
		_commander.order_move(target, facing)


## Befehl: greife [param target] an ([Squad] oder [Tank] des Gegners). Der
## Panzer bevorzugt dieses Ziel und fährt heran, bis die Kanone es bekämpfen
## kann. Hebt das Feuerverbot auf.
func order_attack(target: Node3D) -> void:
	if is_alive():
		_commander.order_attack(target)


## Befehl: Halt. Beendet Fahrt und Angriffsbefehl.
func order_stop() -> void:
	_commander.order_stop()


## Liefert den Empfänger für [UnitCommand]-Befehle (Muster Command und Composite).
func as_order_receiver() -> TankOrderAdapter:
	return TankOrderAdapter.new(self)


## Markiert den Panzer als ausgewählt ([param selected] = true) oder nicht
## und zeigt den Auswahlring.
func set_selected(selected: bool) -> void:
	selected = selected and is_alive()
	if selected == _selected:
		return
	_selected = selected
	if _selected and _selection_ring == null:
		_selection_ring = TankSelectionRing.new(get_bounding_radius())
		add_child(_selection_ring)
	if _selection_ring:
		_selection_ring.visible = _selected
	selection_changed.emit(_selected)


## Liefert [code]true[/code], wenn der Panzer ausgewählt ist.
func is_selected() -> bool:
	return _selected


## Liefert [code]true[/code], wenn der Panzer dem Spieler gehört.
func is_player_controlled() -> bool:
	return player_controlled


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
	_commander.order_stop()
	set_selected(false)
	for station in _stations:
		station.stop()
	remove_from_group(GROUP)
	add_to_group(WRECK_GROUP)
	_visual.build(kind, _visual.get_variant(), true)
	_visual.ignite()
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


## Liefert das Fahrwerk.
func get_drive() -> TankDrive:
	return _drive


## Liefert den Kommandanten (aktueller Befehl).
func get_commander() -> TankCommander:
	return _commander


## Liefert den Faktor auf Trefferchance und Streuung der Waffen: 1.0 im
## Stand, [constant MOVING_STABILITY] während der Fahrt.
func get_fire_stability() -> float:
	return MOVING_STABILITY if _drive.is_moving() else 1.0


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
## ein Geschoss abfangen, würfelt die Schussausführung). Durch Rauch sieht der
## Richtschütze sein Ziel nicht.
func has_line_of_fire(from: Vector3, target: Node3D) -> bool:
	if LineOfSight.is_smoke_between(from, CombatTarget.aim_point_of(target)):
		return false
	var hit := _los.trace_between(from, CombatTarget.aim_point_of(target), get_bounding_radius(),
			CombatTarget.clear_radius_of(target))
	return not hit.is_hit or hit.collider is Destructible


# ================================================================ Ablauf

## Ein Schritt: Befehl ausführen, fahren, beobachten, dann jede Waffenstation.
## Ein Wrack rollt nur noch aus.
func _physics_process(delta: float) -> void:
	_drive.update(delta)
	if not is_alive():
		return
	_commander.update(delta)
	_observer.update(delta)
	var may_engage := not hold_fire
	for station in _stations:
		station.update(delta, may_engage)
