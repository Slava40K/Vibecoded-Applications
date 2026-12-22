class_name Soldier
extends CharacterBody3D
## Ein einzelner Soldat.
##
## Der Soldat ist der [b]Kontext[/b] des Entwurfsmusters [b]State[/b]: Was er
## gerade tut (bereitstehen, laufen, in Deckung sein), entscheidet sein
## aktueller [SoldierState]. Die Arbeit selbst ist auf kleine Bausteine mit
## je einer Aufgabe verteilt (Komposition statt Vererbung):
## - [SoldierMotor]: Wegfindung und Bewegung zum Ziel
## - [SoldierPosture]: Haltung aus Spielervorgabe und Zustand
## - [CoverReservation]: Reservieren und Beziehen von Deckungsplätzen
## - [SoldierHealth]: gesund, verwundet, gefallen
## - [SoldierCombat]: Ziel suchen, zielen, feuern, Niederhaltung
## - [SoldierGrenadier]: Handgranaten werfen
## - [SoldierModel]: Aussehen und Animation (gehört "Graphics-Modelling")
## - [SelectionRing]: Auswahlanzeige
##
## Erzeugt wird ein Soldat ausschließlich über eine [FactionFactory]
## (Entwurfsmuster Abstract Factory), die [method configure] vor dem
## Einfügen in den Szenenbaum aufruft.

## Die tatsächliche Haltung hat sich geändert (für Oberfläche und Kampf).
signal stance_changed(stance: Stance.Id)
## Der Soldat wurde verwundet.
signal wounded
## Der Soldat ist gefallen. [param direction] = Flugrichtung der tödlichen Kugel.
signal died(direction: Vector3)

## Drehgeschwindigkeit (Glättungsfaktor) beim Ausrichten.
const TURN_SPEED: float = 10.0
## Erdbeschleunigung in m/s².
const GRAVITY: float = 9.8
## Höchste Stufe, die der Soldat ohne Rampe hinaufsteigt (m). Bewusst höher als
## [code]agent_max_climb[/code] des Navigationsnetzes (0,3 m): Durch das Raster
## des Netzes (Zellhöhe 0,25 m) führt die Wegfindung auch über etwas höhere
## Kanten, etwa seitlich von der Grabenrampe auf die Rampenwand (rund 0,4 m).
## Jede Stufe, über die ein Weg führt, muss körperlich begehbar sein.
const MAX_STEP_HEIGHT: float = 0.5
## Prüfhöhen beim Stufensteigen (m), aufsteigend bis [constant MAX_STEP_HEIGHT].
const STEP_HEIGHTS: Array[float] = [0.15, 0.3, MAX_STEP_HEIGHT]
## Höchstzahl der Netz-Polygone, die eine Wegsuche durchsucht (große Karte).
const PATH_SEARCH_MAX_POLYGONS: int = 100000
## Kleinster Vorschub beim Stufensteigen (m): mehr als der Kapselradius, damit die
## runde Unterseite ganz auf der Stufe landet und nicht auf der Kante sitzen bleibt
## (sonst kämen langsame, kriechende Verwundete nie hinauf).
const STEP_FORWARD: float = BODY_RADIUS + 0.05
## Ab dieser waagerechten Geschwindigkeit gilt der Soldat als laufend (m/s).
const MOVING_THRESHOLD: float = 0.05
## Radius der Kollisionskapsel in Metern (Schulterbreite rund 0,5 m). Schmaler
## als der Abstand, den das Navigationsnetz zu Wänden hält, damit Soldaten in
## Türen und an der Grabenrampe nicht an der Laibung hängen bleiben: Das Netz
## hält wegen seines 0,25-m-Rasters an dünnen Wänden oft nur 0,3 m Abstand.
const BODY_RADIUS: float = 0.25
## Höhe der Kollisionskapsel in Metern.
const BODY_HEIGHT: float = 1.8
## Geschwindigkeitsfaktor für Verwundete.
const WOUNDED_SPEED_FACTOR: float = 0.6
## Geschwindigkeit beim Rennen (Doppel-Rechtsklick) in m/s, unabhängig von der Haltung.
const RUN_SPEED: float = 4.5
## So lange (s) bleibt ein Soldat liegen, der sich vor einer Granate hinwirft.
const DIVE_DURATION: float = 4.0
## Niederhaltung, die das Bemerken einer Granate auslöst (Soldat duckt sich).
const GRENADE_ALARM_SUPPRESSION: float = 0.6
## Abstand der Mündung vor dem Körper, falls das Modell keine Mündung liefert (m).
const MUZZLE_FORWARD: float = 0.7
## Liegt ein Gefallener so lange (s) auf dem Boden, endet sein Physikschritt:
## Er bewegt sich nie wieder, und das Gelände ändert sich nicht. Spart bei
## vielen Toten Rechenzeit.
const CORPSE_REST_TIME: float = 2.0

## Partei des Soldaten.
var _faction: Faction.Id = Faction.Id.GERMAN
## Rolle im Trupp.
var _role: SoldierRole.Id = SoldierRole.Id.RIFLEMAN
## Geteilte Waffendaten (Flyweight).
var _weapon: WeaponData
## Trupp, zu dem der Soldat gehört.
var _squad: Squad

## Bewegungsantrieb (wird in [method _ready] erzeugt).
var _motor: SoldierMotor
## Haltungsverwaltung.
var _posture: SoldierPosture = SoldierPosture.new()
## Deckungsplatz-Verwaltung.
var _cover: CoverReservation = CoverReservation.new(self)
## Zustandsmaschine (State-Muster).
var _states: SoldierStateMachine = SoldierStateMachine.new()
## Gesundheit.
var _health: SoldierHealth = SoldierHealth.new()
## Kampfverhalten (wird in [method _ready] erzeugt, braucht die Spielwelt).
var _combat: SoldierCombat
## Handgranaten (wird in [method _ready] erzeugt).
var _grenadier: SoldierGrenadier
## Handgranaten beim Eintreffen (vom [SquadBuilder] je Trupptyp gesetzt).
var _starting_grenades: int = SoldierGrenadier.START_COUNT
## Restzeit (s), in der sich der Soldat vor einer Granate flach hingeworfen hat.
var _dive_left: float = 0.0
## Granaten, vor denen der Soldat schon reagiert hat: gerundete Landestelle ->
## Spielzeit der Explosion. Abgelaufene Einträge zählen nicht mehr, damit eine
## spätere Granate an derselben Stelle wieder bemerkt wird.
var _noticed_grenades: Dictionary = {}
## Zufallsgenerator für Treffer.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Modell und Animation (Vertrag mit "Graphics-Modelling").
var _model: SoldierModel
## Auswahlanzeige.
var _ring: SelectionRing
## Befohlene Blickrichtung (waagerecht, normiert).
var _ordered_facing: Vector3 = Vector3.FORWARD
## Rennt der Soldat gerade zu seinem Ziel? Gilt bis zur Ankunft.
var _running: bool = false
## Eigener Feuerbefehl, der den des Trupps überstimmt (Einzelbefehl):
## -1 = wie der Trupp, 0 = Feuer frei, 1 = Feuer halten.
var _own_hold_fire: int = -1
## Eigener Zieltrupp (Einzelbefehl, schwach gehalten) oder [code]null[/code].
var _own_focus: WeakRef = null
## Eigener Zielpanzer (Einzelbefehl, schwach gehalten) oder [code]null[/code].
var _own_focus_tank: WeakRef = null
## Eigenständig (abgesetzt)? Ein einzeln befehligter Soldat handelt
## unabhängig vom Trupp: Truppbefehle lassen ihn aus, bis er wieder
## eingegliedert wird ([method Squad.set_member_detached]).
var _detached: bool = false
## Gefallen: so lange (s) liegt der Körper schon ruhig auf dem Boden.
var _corpse_rest: float = 0.0


# ================================================================ Erzeugung

## Legt Partei, Rolle, Waffe und Trupp fest. Muss vor dem Einfügen in den
## Szenenbaum aufgerufen werden (das übernimmt die [FactionFactory]).
func configure(faction: Faction.Id, role: SoldierRole.Id, weapon: WeaponData, squad: Squad) -> void:
	assert(not is_inside_tree(), "Soldier.configure() muss vor add_child() aufgerufen werden.")
	_faction = faction
	_role = role
	_weapon = weapon
	_squad = squad


## Setzt die Zahl der Handgranaten beim Eintreffen (vor dem Einfügen).
func set_starting_grenades(count: int) -> void:
	_starting_grenades = maxi(0, count)


## Liefert die Zahl der Handgranaten beim Eintreffen.
func get_starting_grenades() -> int:
	return _starting_grenades


## Liefert den Trupptyp des eigenen Trupps oder [code]null[/code].
func get_squad_type() -> SquadType:
	return _squad.get_squad_type() if is_instance_valid(_squad) else null


## Baut Kollision, Wegfindung, Modell und Auswahlring auf und startet im Zustand "Bereit".
func _ready() -> void:
	assert(_weapon != null, "Soldier wurde nicht über eine FactionFactory erzeugt.")
	add_to_group(&"soldiers")
	collision_layer = PhysicsLayers.UNITS
	collision_mask = PhysicsLayers.SOLDIER_COLLISION

	_build_collision()
	_motor = SoldierMotor.new(self, _build_navigation_agent())
	_build_model()
	_ring = SelectionRing.new()
	add_child(_ring)

	_build_combat()
	_rng.randomize()
	_posture.stance_changed.connect(stance_changed.emit)
	_health.wounded.connect(wounded.emit)
	_ordered_facing = -global_basis.z
	_states.start(SoldierIdleState.new(self))


## Erzeugt das Kampfverhalten mit seinen Strategien und verbindet die Signale.
func _build_combat() -> void:
	var los := LineOfSight.new(get_world_3d().direct_space_state)
	var resolver := ShotResolver.new(RealisticHitChance.new(), los)
	_combat = SoldierCombat.new(self, NearestVisibleTargetSelector.new(los), resolver)
	_grenadier = SoldierGrenadier.new(self)
	_combat.fired.connect(_on_fired)
	_combat.get_weapon_handler().reload_started.connect(_call_model.bind(&"play_reload"))
	_combat.get_suppression_state().became_suppressed.connect(
		func() -> void: GameEvents.soldier_suppressed.emit(self, global_position))


## Erzeugt die Kollisionskapsel.
func _build_collision() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = BODY_HEIGHT
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = BODY_HEIGHT / 2.0
	add_child(shape)


## Erzeugt den Wegfindungs-Agenten und liefert ihn.
func _build_navigation_agent() -> NavigationAgent3D:
	var agent := NavigationAgent3D.new()
	agent.radius = BODY_RADIUS
	agent.height = BODY_HEIGHT
	# Großzügig, weil das Netz bis zu 0,7 m über dem Boden liegt; Ecken wertet
	# der [SoldierMotor] selbst waagerecht und genau aus.
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = SoldierMotor.ARRIVE_DISTANCE
	# Auf der großen Karte führen weite Wege über viele Netz-Polygone;
	# die Standardgrenze (4096) bricht solche Suchen sonst vorzeitig ab.
	agent.path_search_max_polygons = PATH_SEARCH_MAX_POLYGONS
	add_child(agent)
	return agent


## Erzeugt das Modell über die vereinbarte Schnittstelle von [SoldierModel].
func _build_model() -> void:
	_model = SoldierModel.new()
	add_child(_model)
	var type := get_squad_type()
	# Der Trupptyp bestimmt die Ausstattung (Fallschirmjäger, Sturmtruppen), siehe SoldierModel.style_for
	_model.build(_faction, _weapon.id, -1, type.id if type else &"")


# ================================================================ Befehle

## Läuft zu [param destination] und schaut danach in Richtung [param facing].
## Ist [param cover] gesetzt, wird dieser Platz reserviert und bei Ankunft bezogen.
## [param run] = rennen: schneller und aufrecht, schießt unterwegs nicht.
func move_to(destination: Vector3, facing: Vector3, cover: CoverPoint = null, run: bool = false) -> void:
	if not is_alive():
		return
	if _grenadier:
		_grenadier.cancel_order()
	_cover.reserve(cover)
	var flat := Vector3(facing.x, 0.0, facing.z)
	if flat.length_squared() > 0.001:
		_ordered_facing = flat.normalized()
	change_state(SoldierMovingState.new(self, destination))
	_running = run


## Bleibt sofort stehen ("Halt"): bricht den Marsch ab und gibt einen nur
## reservierten Deckungsplatz frei. Ein bereits bezogener Platz bleibt besetzt.
func halt() -> void:
	if _grenadier:
		_grenadier.cancel_order()
	if not is_alive() or not _states.get_current() is SoldierMovingState:
		return
	_motor.stop()
	release_cover()
	change_state(SoldierIdleState.new(self))


## Dreht den Soldaten auf der Stelle zum Punkt [param point] ("Ausrichten"),
## ohne ihn zu bewegen. Marschiert er gerade, gilt die Richtung vom Marschziel
## aus und wird bei Ankunft eingenommen. Sieht er einen Gegner, zielt er
## weiter auf diesen und dreht sich erst danach in die neue Richtung.
func face_towards(point: Vector3) -> void:
	if not is_alive():
		return
	var origin := _motor.get_destination() if _motor.is_active() else global_position
	var flat := Vector3(point.x - origin.x, 0.0, point.z - origin.z)
	if flat.length_squared() > 0.01:
		_ordered_facing = flat.normalized()


## Liefert die befohlene Blickrichtung im Stand (waagerecht, normiert).
func get_ordered_facing() -> Vector3:
	return _ordered_facing


## Befiehlt einen Handgranatenwurf auf [param point] (Einzelbefehl des
## Spielers, siehe [method SoldierGrenadier.order_throw]). Ist der Punkt zu
## weit weg, läuft der Soldat zuerst bis auf Wurfweite heran; ein laufender
## Marsch endet sonst sofort. Liefert [code]false[/code] (und tut nichts),
## wenn er keine Granate mehr hat oder der Punkt zu nah ist (eigene Splitter).
func order_grenade(point: Vector3) -> bool:
	if not is_alive() or not _grenadier.can_throw_at(point):
		return false
	var away := Vector3(global_position.x - point.x, 0.0, global_position.z - point.z)
	var reach := _grenadier.get_data().max_throw_range - SoldierGrenadier.ORDER_APPROACH_MARGIN
	if away.length() > _grenadier.get_data().max_throw_range:
		var approach := point + away.normalized() * reach
		approach.y = global_position.y
		move_to(approach, point - approach)
	else:
		halt()
		face_towards(point)
	_grenadier.order_throw(point)
	return true


## Setzt den Soldaten eigenständig ([param value] = true) oder gliedert ihn
## wieder ein. Nur über [method Squad.set_member_detached] aufrufen, damit der
## Trupp seine Beobachter informiert. Beim Absetzen übernimmt er den aktuellen
## Feuerbefehl des Trupps als eigenen; beim Eingliedern folgt er wieder dem Trupp.
func set_detached(value: bool) -> void:
	if value == _detached:
		return
	if value and _own_hold_fire < 0:
		_own_hold_fire = 1 if (_squad and _squad.is_holding_fire()) else 0
	_detached = value
	if not value:
		clear_own_fire_orders()
	_ring.set_detached(value)


## Liefert [code]true[/code], wenn der Soldat eigenständig (abgesetzt) ist.
func is_detached() -> bool:
	return _detached


## Setzt einen eigenen Feuerbefehl, der den des Trupps überstimmt.
func set_hold_fire(hold: bool) -> void:
	_own_hold_fire = 1 if hold else 0


## Folgt wieder dem Feuerbefehl und Zieltrupp des Trupps.
func clear_own_fire_orders() -> void:
	_own_hold_fire = -1
	_own_focus = null
	_own_focus_tank = null


## Konzentriert das eigene Feuer auf [param target] ([code]null[/code] = wie
## der Trupp). Gibt das Feuer frei. Eigene Partei wird ignoriert.
func set_focus_target(target: Squad) -> void:
	if target and target.get_faction() == _faction:
		return
	_own_focus = weakref(target) if target else null
	if target:
		_own_focus_tank = null
		set_hold_fire(false)


## Befiehlt den Kampf gegen den Panzer [param target] ([code]null[/code] = wie
## der Trupp). Nur Panzerabwehrschützen schießen auf Panzer; der Befehl gibt
## aber für alle das Feuer frei. Eigene Panzer werden ignoriert.
func set_focus_tank(target: Tank) -> void:
	if target and target.get_faction() == _faction:
		return
	_own_focus_tank = weakref(target) if target else null
	if target:
		_own_focus = null
		set_hold_fire(false)


## Gibt alle reservierten und bezogenen Deckungsplätze frei.
func release_cover() -> void:
	_cover.release()


## Gibt die Haltung vor ([enum Stance.Id]) oder hebt die Vorgabe auf
## ([constant Stance.AUTOMATIC]).
func set_stance_override(value: int) -> void:
	_posture.set_override(value)


## Setzt den Soldaten sofort an das Ziel seines laufenden Marschbefehls und
## lässt ihn dort ankommen (z. B. Deckung beziehen). Für die Anfangsaufstellung
## einer Karte, damit niemand die ersten Sekunden ungedeckt herumsteht.
func settle_at_destination() -> void:
	if not _motor.is_active():
		return
	global_position = _motor.get_destination()
	_motor.compute_velocity(0.0, 0.0)  # Abstand 0: meldet die Ankunft


## Blendet die Auswahlanzeige ein oder aus.
func set_selected(value: bool) -> void:
	_ring.set_shown(value)


## Wechselt den Verhaltenszustand (wird von den Zuständen selbst genutzt).
## Wer nicht mehr marschiert, rennt auch nicht mehr.
func change_state(next: SoldierState) -> void:
	if not next is SoldierMovingState:
		_running = false
	_states.transition_to(next)


# ================================================================ Abfragen

## Verarbeitet einen Kugeltreffer aus Richtung [param direction]:
## verwundet oder tötet den Soldaten.
func receive_hit(direction: Vector3) -> void:
	if not is_alive():
		return
	var condition := _health.apply_hit(_rng.randf())
	if condition == SoldierHealth.Condition.DEAD:
		_die(direction)
	else:
		GameEvents.soldier_hit.emit(self, global_position)
		_call_model(&"play_hit", [direction])


## Verarbeitet die Wirkung einer Explosion aus Richtung [param direction]:
## [param lethal] = sofort tot, sonst wie ein Treffer. [param parts] sind die
## abgerissenen Körperteile (siehe [GrenadeBlast]); sie werden vor dem Tod am
## Modell abgetrennt und je Teil gemeldet.
func receive_blast(direction: Vector3, lethal: bool, parts: Array[StringName] = []) -> void:
	if not is_alive():
		return
	if not lethal:
		receive_hit(direction)
		return
	for part in parts:
		if _model.has_method(&"dismember"):
			_model.call(&"dismember", part, direction)
		GameEvents.soldier_dismembered.emit(self, global_position, part)
	_health.kill()
	_die(direction)


## Bemerkt eine gelandete Granate bei [param point] vom Typ [param data], die
## in [param fuse_left] Sekunden explodiert, und reagiert nach [param delay]
## Sekunden (Schrecksekunde, siehe [GrenadeAlarm]). Jede Granate nur einmal.
func notice_grenade(point: Vector3, data: GrenadeData, fuse_left: float, delay: float) -> void:
	if not is_alive():
		return
	var now := VisionService.now()
	for old_key: Vector3 in _noticed_grenades.keys():
		if float(_noticed_grenades[old_key]) <= now:
			_noticed_grenades.erase(old_key)
	var key := point.snapped(Vector3(0.5, 0.5, 0.5))
	if _noticed_grenades.has(key):
		return
	_noticed_grenades[key] = now + fuse_left
	get_tree().create_timer(delay, false, true).timeout.connect(
		_evade_grenade.bind(point, data, fuse_left - delay))


## Reaktion auf eine Granate: warnen, ducken und Deckung suchen
## ([GrenadeEscape]). Der bisherige Befehl ist damit beendet.
func _evade_grenade(point: Vector3, data: GrenadeData, time_left: float) -> void:
	if not is_alive():
		return
	GameEvents.grenade_warning.emit(self, point)
	_combat.add_suppression(GRENADE_ALARM_SUPPRESSION)
	var escape := GrenadeEscape.new(get_world_3d().direct_space_state).find(self, point, data, time_left)
	match escape["action"]:
		GrenadeEscape.Action.MOVE:
			move_to(escape["destination"], _ordered_facing, escape["cover"], true)
		GrenadeEscape.Action.DIVE:
			halt()
			_dive_left = DIVE_DURATION


## Erhöht die Niederhaltung um [param amount] (knappe Fehlschüsse).
func add_suppression(amount: float) -> void:
	if is_alive():
		var type := get_squad_type()
		_combat.add_suppression(amount * (type.suppression_factor if type else 1.0))


## Liefert [code]true[/code], solange der Soldat lebt.
func is_alive() -> bool:
	return _health.is_alive()


## Liefert [code]true[/code], wenn der Soldat verwundet ist.
func is_wounded() -> bool:
	return _health.is_wounded()


## Liefert die Niederhaltung (0–1).
func get_suppression() -> float:
	return _combat.get_suppression() if _combat else 0.0


## Liefert die Sekunden seit dem letzten eigenen Schuss.
func get_seconds_since_fired() -> float:
	return _combat.get_seconds_since_fired() if _combat else INF


## Liefert das Kampfverhalten.
func get_combat() -> SoldierCombat:
	return _combat


## Liefert die Granatenverwaltung.
func get_grenadier() -> SoldierGrenadier:
	return _grenadier


## Liefert die Zahl der verbleibenden Handgranaten.
func get_grenade_count() -> int:
	return _grenadier.get_count() if _grenadier else 0


## Liefert das Modell (Vertrag mit "Graphics-Modelling").
func get_model() -> SoldierModel:
	return _model


## Liefert den Geschwindigkeitsfaktor (Verwundete laufen langsamer).
func get_speed_factor() -> float:
	return WOUNDED_SPEED_FACTOR if is_wounded() else 1.0


## Liefert die Höchstgeschwindigkeit in m/s für die Haltung [param stance]:
## beim Rennen [constant RUN_SPEED], sonst das Tempo der Haltung; Verwundete langsamer.
func get_max_speed(stance: Stance.Id) -> float:
	var base := RUN_SPEED if _running else Stance.speed_of(stance)
	return base * get_speed_factor()


## Liefert [code]true[/code], solange der Soldat zu seinem Ziel rennt.
func is_running() -> bool:
	return _running


## Liefert [code]true[/code], wenn der Soldat nicht von selbst schießen soll:
## eigener Einzelbefehl, sonst der Befehl des Trupps.
func is_holding_fire() -> bool:
	if _own_hold_fire >= 0:
		return _own_hold_fire == 1
	return _squad != null and _squad.is_holding_fire() and not _detached


## Liefert den befohlenen Zieltrupp: eigener Einzelbefehl, sonst der des
## Trupps (ein eigenständiger Soldat folgt dem Trupp nicht).
func get_focus_target() -> Squad:
	if _own_focus:
		var own: Squad = _own_focus.get_ref()
		if own and own.get_alive_strength() > 0:
			return own
	if _detached:
		return null
	return _squad.get_focus_target() if _squad else null


## Liefert den befohlenen Zielpanzer: eigener Einzelbefehl, sonst der des
## Trupps (ein eigenständiger Soldat folgt dem Trupp nicht).
func get_focus_tank() -> Tank:
	if _own_focus_tank:
		var own: Tank = _own_focus_tank.get_ref()
		if own and own.is_alive():
			return own
	if _detached:
		return null
	return _squad.get_focus_tank() if _squad else null


## Liefert die Mündungsposition der Waffe in Weltkoordinaten. Nutzt
## [code]SoldierModel.get_muzzle_position()[/code], sobald das Modell sie anbietet.
func get_muzzle_position() -> Vector3:
	if _model.has_method(&"get_muzzle_position"):
		return _model.call(&"get_muzzle_position")
	return LineOfSight.eye_of(self) - global_basis.z * MUZZLE_FORWARD + Vector3.DOWN * 0.15


## Liefert [code]true[/code], wenn der Soldat unterwegs ist.
func is_moving() -> bool:
	return _states.get_current().is_moving()


## Liefert die Partei.
func get_faction() -> Faction.Id:
	return _faction


## Liefert die Rolle im Trupp.
func get_role() -> SoldierRole.Id:
	return _role


## Liefert die geteilten Waffendaten.
func get_weapon() -> WeaponData:
	return _weapon


## Liefert den Trupp, zu dem der Soldat gehört.
func get_squad() -> Squad:
	return _squad


## Liefert die aktuelle Haltung.
func get_stance() -> Stance.Id:
	return _posture.get_current()


## Liefert den aktuellen Verhaltenszustand.
func get_state() -> SoldierState:
	return _states.get_current()


## Liefert den bezogenen Deckungsplatz oder [code]null[/code].
func get_current_cover() -> CoverPoint:
	return _cover.get_occupied()


## Liefert den Bewegungsantrieb (für die Zustände).
func get_motor() -> SoldierMotor:
	return _motor


## Liefert die Haltungsverwaltung (für die Zustände).
func get_posture() -> SoldierPosture:
	return _posture


## Liefert die Deckungsplatz-Verwaltung (für die Zustände).
func get_cover_reservation() -> CoverReservation:
	return _cover


# ================================================================ Ablauf

## Physikschritt: Zustand fragen, kämpfen, Haltung bestimmen, drehen,
## bewegen, Modell animieren.
func _physics_process(delta: float) -> void:
	var state := _states.get_current()
	var desired := state.physics_update(delta)
	# Der Zustand kann während physics_update gewechselt haben (z. B. Ankunft).
	state = _states.get_current()
	# In Bewegung schießt nur, wessen Waffe das erlaubt (siehe [constant Weapons.MOVING_FIRE]).
	var may_engage := state.can_engage() and not is_holding_fire() \
		and (not state.is_moving() or _weapon.can_fire_moving(_running))
	_combat.update(delta, may_engage and not _grenadier.is_throwing())
	# Einen befohlenen Wurf führt er auch bei "Feuer halten" aus, aber nur im Stand.
	var may_throw := state.can_engage() and is_alive() and not state.is_moving() and not _combat.is_pinned() and _dive_left <= 0.0
	_grenadier.update(delta, may_engage and may_throw, may_throw)
	_dive_left = maxf(_dive_left - delta, 0.0)

	var horizontal_speed := desired.length()
	var moving := horizontal_speed > MOVING_THRESHOLD
	var automatic := _lowered_when_suppressed(Stance.Id.STAND if moving else state.get_automatic_stance())
	if _dive_left > 0.0 and is_alive():
		automatic = Stance.Id.PRONE
	var stance := _posture.resolve(automatic, is_alive() and _combat.is_pinned(), _running and moving)

	_turn_towards(desired if moving else _look_direction(), delta)
	_apply_velocity(_with_separation(desired), delta)
	_trample_fences()
	if is_alive() or not _model.has_method(&"play_death"):
		_call_model(&"set_running", [_running and moving])
		_call_model(&"set_aiming", [is_alive() and _combat.get_aim_target() != null])
		_model.update_pose(stance, horizontal_speed, delta)
	if not is_alive():
		_settle_corpse(delta)


## Gefallen: Liegt der Körper [constant CORPSE_REST_TIME] s auf dem Boden,
## braucht er keinen Physikschritt mehr.
func _settle_corpse(delta: float) -> void:
	_corpse_rest = _corpse_rest + delta if is_on_floor() else 0.0
	if _corpse_rest >= CORPSE_REST_TIME:
		set_physics_process(false)


## Liefert die Blickrichtung im Stand: zum Wurfziel, zum Ziel, sonst die befohlene Richtung.
func _look_direction() -> Vector3:
	if _grenadier.is_throwing() and is_alive():
		var to_throw := _grenadier.get_throw_target() - global_position
		to_throw.y = 0.0
		return to_throw
	var target := _combat.get_aim_target()
	if target and is_alive():
		var to_target := target.global_position - global_position
		to_target.y = 0.0
		return to_target
	return _ordered_facing


## Senkt die automatische Haltung um eine Stufe, wenn der Soldat niedergehalten
## ist. Im Laufen geht er höchstens in die Hocke (sonst käme er kaum voran).
func _lowered_when_suppressed(automatic: Stance.Id) -> Stance.Id:
	if not _combat.is_suppressed() or not is_alive():
		return automatic
	if automatic == Stance.Id.STAND or is_moving():
		return Stance.Id.CROUCH
	return Stance.Id.PRONE


## Läuft der Soldat gegen einen Zaun, wird dieser umgedrückt.
func _trample_fences() -> void:
	for i in get_slide_collision_count():
		var object := get_slide_collision(i).get_collider() as Destructible
		if object and object.can_be_trampled():
			object.knock_down(Vector3(velocity.x, 0.0, velocity.z))


## Tod: Zustand wechseln, Deckung freigeben, Kollision mit Kugeln und
## Auswahl entfernen, Ereignisse melden.
func _die(direction: Vector3) -> void:
	_combat.stop()
	_grenadier.cancel()
	release_cover()
	_posture.set_override(Stance.AUTOMATIC)
	change_state(SoldierDeadState.new(self))
	collision_layer = 0
	collision_mask = PhysicsLayers.WORLD
	remove_from_group(&"soldiers")
	set_selected(false)
	_call_model(&"play_death", [direction])
	GameEvents.soldier_died.emit(self, global_position)
	died.emit(direction)


## Ein Schuss wurde abgegeben: Modell-Animation anstoßen.
func _on_fired() -> void:
	_call_model(&"play_fire")


## Ruft [param method] am Modell auf, falls "Graphics-Modelling" sie
## bereits anbietet (vereinbarte, optionale Erweiterung der Schnittstelle).
## Nimmt die Methode weniger Argumente an (ältere Fassung), werden die
## überzähligen weggelassen.
func call_model(method: StringName, args: Array = []) -> void:
	if _model.has_method(method):
		_model.callv(method, args.slice(0, _model.get_method_argument_count(method)))


## Kurzform von [method call_model] für die eigenen Aufrufe.
func _call_model(method: StringName, args: Array = []) -> void:
	call_model(method, args)


## Dreht den Soldaten weich in Richtung [param look].
func _turn_towards(look: Vector3, delta: float) -> void:
	if look.length_squared() <= 0.001:
		return
	var target_yaw := atan2(-look.x, -look.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-TURN_SPEED * delta))


## Ergänzt [param desired] um das Ausweichen vor Kameraden
## ([SoldierSeparation]), ohne schneller zu werden als gewollt. Haltung,
## Blickrichtung und Animation richten sich weiter nach [param desired].
func _with_separation(desired: Vector3) -> Vector3:
	var push := SoldierSeparation.push_for(self, desired)
	if push == Vector3.ZERO:
		return desired
	var result := desired + push
	var limit := maxf(desired.length(), push.length())
	return result.limit_length(limit)


## Übernimmt die waagerechte Geschwindigkeit [param desired], ergänzt die
## Schwerkraft und bewegt den Körper.
func _apply_velocity(desired: Vector3, delta: float) -> void:
	velocity.x = desired.x
	velocity.z = desired.z
	var was_on_floor := is_on_floor()
	if was_on_floor:
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if was_on_floor:
		_try_step_up(Vector3(desired.x, 0.0, desired.z), delta)


## Steigt eine niedrige Kante hinauf (Grabenrand, Kraterrand, Bordstein,
## Türschwelle). [CharacterBody3D] kann das nicht von selbst: Die Kapsel bleibt
## an jeder senkrechten Kante hängen. Ablauf je Prüfhöhe aus
## [constant STEP_HEIGHTS], von der kleinsten an: Ist über dem Soldaten Platz,
## und wäre er angehoben vorwärts frei, rückt er vor und senkt sich wieder ab.
## Die kleinste passende Höhe zählt, damit niedrige Türstürze nicht stören.
func _try_step_up(horizontal: Vector3, delta: float) -> void:
	if horizontal.length_squared() < 0.01 or not is_on_wall():
		return
	var advance := horizontal.normalized() * maxf(horizontal.length() * delta, STEP_FORWARD)
	for height in STEP_HEIGHTS:
		var lift := Vector3.UP * height
		if test_move(global_transform, lift):
			return  # kein Platz nach oben
		if not test_move(global_transform.translated(lift), advance):
			global_position += lift + advance
			move_and_collide(-lift)
			return
