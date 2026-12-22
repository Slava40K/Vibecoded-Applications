class_name Squad
extends Node3D
## Ein Trupp aus 8 bis 12 Soldaten.
##
## Aufgaben: Soldaten verwalten und Truppbefehle auf die einzelnen Soldaten
## verteilen. Wie Plätze berechnet werden, entscheiden austauschbare
## Strategien (Entwurfsmuster [b]Strategy[/b]):
## - [FormationStrategy] für die Aufstellung im offenen Gelände
## - [CoverSelectionStrategy] für die Auswahl von Deckungsplätzen
##
## Befehle erreichen den Trupp über [UnitCommand]-Objekte (Muster
## [b]Command[/b]), die über einen [SquadOrderAdapter] auf
## [method execute_move] und [method execute_stance] abgebildet werden.
## Zustandsänderungen meldet der Trupp über Signale (Muster [b]Observer[/b]).
##
## Erzeugt wird ein Trupp über den [SquadBuilder] (Muster [b]Builder[/b]).

## Anzahl oder Zustand der Soldaten hat sich geändert (z. B. Verluste).
signal roster_changed
## Der Trupp wurde ausgewählt oder abgewählt.
signal selection_changed(selected: bool)
## "Feuer halten" wurde ein- oder ausgeschaltet.
signal fire_mode_changed(holding_fire: bool)
## Der befohlene Zieltrupp hat sich geändert ([code]null[/code] = freie Zielwahl).
signal focus_target_changed(target: Squad)
## Der befohlene Zielpanzer hat sich geändert ([code]null[/code] = keiner).
signal focus_tank_changed(target: Tank)

## Anzeigename, z. B. "1. Trupp".
var _display_name: String = ""
## Partei des Trupps.
var _faction: Faction.Id = Faction.Id.GERMAN
## [code]true[/code], wenn der Spieler den Trupp steuert.
var _player_controlled: bool = false
## Feste Besatzung (z. B. am Feldquartier): bleibt an ihrem Platz, zählt nicht
## zur Höchstzahl der Trupps und wird weder vom Spieler noch von der
## Gegner-KI geführt.
var _garrison: bool = false
## Grobe Richtung zum Feind (waagerecht, normiert). Wird später durch echte
## Feindkenntnis ersetzt.
var _enemy_direction: Vector3 = Vector3.FORWARD
## Alle Soldaten des Trupps (auch schwer verwundete und gefallene).
var _soldiers: Array[Soldier] = []
## Strategie für die Formation.
var _formation: FormationStrategy = LineFormation.new()
## Strategie für die Deckungsauswahl.
var _cover_selection: CoverSelectionStrategy = ScoredCoverSelection.new()
## Adapter, über den Befehle diesen Trupp erreichen (einmal erzeugt, wiederverwendet).
var _order_adapter: SquadOrderAdapter
## [code]true[/code] = niemand schießt von selbst ("Feuer halten").
var _holding_fire: bool = false
## Befohlener Zieltrupp (schwach gehalten) oder [code]null[/code].
var _focus_ref: WeakRef = null
## Befohlener Zielpanzer (schwach gehalten) oder [code]null[/code].
var _focus_tank_ref: WeakRef = null
## Gemeinsames Lagebild: welche Gegner der Trupp gerade sieht.
var _knowledge: SquadKnowledge = SquadKnowledge.new()
## Spielzeit, ab der wieder ein Soldat des Trupps eine Granate werfen darf.
var _next_grenade_time: float = 0.0
## Trupptyp (Flyweight) oder [code]null[/code] beim klassischen Trupp ohne Typ.
var _squad_type: SquadType = null
## Laufende Pionierarbeit oder [code]null[/code].
var _work: EngineeringWork = null
## Zahl der fertigen oder begonnenen Feldstellungen.
var _fortifications_started: int = 0


## Kleinster Abstand zwischen zwei Granatenwürfen desselben Trupps (s).
const GRENADE_INTERVAL: float = 6.0
## Höchstzahl der Feldstellungen, die ein Pioniertrupp baut.
const MAX_FORTIFICATIONS: int = 3
## Abstand (m) der Feldstellung vor der Truppmitte.
const FORTIFICATION_AHEAD: float = 3.0
## Abstand (m) der Pioniere hinter der Baustelle während des Baus.
const BUILD_STANDOFF: float = 2.5
## Aufschlag (m) bei der Wahl des Werfers für Sanitäter, die gerade einen
## Patienten haben: Sie werfen nur, wenn sonst keiner kann.
const BUSY_MEDIC_PENALTY: float = 1000.0
## Pionieraufgaben (siehe [method execute_engineering]).
const TASK_BUILD: StringName = &"build"
const TASK_DIG: StringName = &"dig"
const TASK_CLEAR: StringName = &"clear"
## Abstand (m) des Schützengrabens vor der Truppmitte.
const TRENCH_AHEAD: float = 2.0
## Wartezeit (s) nach dem Ausheben, bis die Wegfindung den Graben kennt.
const TRENCH_OCCUPY_DELAY: float = 2.0


# ================================================================ Erzeugung

## Legt die Grunddaten fest. Wird vom [SquadBuilder] vor dem Einfügen in den
## Szenenbaum aufgerufen.
func configure(display_name: String, faction: Faction.Id, player_controlled: bool, enemy_direction: Vector3) -> void:
	_display_name = display_name
	_faction = faction
	_player_controlled = player_controlled
	var flat := Vector3(enemy_direction.x, 0.0, enemy_direction.z)
	_enemy_direction = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	name = display_name.validate_node_name().replace(" ", "_").replace(".", "")


## Setzt den Trupptyp (vom [SquadBuilder], vor dem Einfügen).
func set_squad_type(type: SquadType) -> void:
	_squad_type = type


## Liefert den Trupptyp oder [code]null[/code] (klassischer Trupp ohne Typ).
func get_squad_type() -> SquadType:
	return _squad_type


## Liefert die Kennung des Trupptyps; ohne Typ [code]&"rifle"[/code].
func get_type_id() -> StringName:
	return _squad_type.id if _squad_type else &"rifle"


## Ersetzt die Formationsstrategie.
func set_formation(strategy: FormationStrategy) -> void:
	_formation = strategy


## Ersetzt die Strategie der Deckungsauswahl.
func set_cover_selection(strategy: CoverSelectionStrategy) -> void:
	_cover_selection = strategy


## Nimmt [param soldier] in den Trupp auf und fügt ihn als Kindknoten ein.
func add_soldier(soldier: Soldier) -> void:
	_soldiers.append(soldier)
	soldier.died.connect(_on_soldier_lost.unbind(1))
	soldier.downed.connect(_on_soldier_lost)
	soldier.treated.connect(_on_soldier_treated)
	soldier.wounded.connect(roster_changed.emit)
	add_child(soldier)
	roster_changed.emit()


## Meldet den Trupp beim [code]SquadRegistry[/code] an (ein ganz gefallener
## Trupp nicht mehr).
func _enter_tree() -> void:
	if _soldiers.is_empty() or get_alive_strength() > 0:
		SquadRegistry.register(self)


## Meldet den Trupp beim [code]SquadRegistry[/code] ab.
func _exit_tree() -> void:
	SquadRegistry.unregister(self)


# ================================================================ Abfragen

## Liefert den Anzeigenamen.
func get_display_name() -> String:
	return _display_name


## Liefert die Partei.
func get_faction() -> Faction.Id:
	return _faction


## Liefert [code]true[/code], wenn der Spieler den Trupp steuert.
func is_player_controlled() -> bool:
	return _player_controlled


## Macht den Trupp zur festen Besatzung (oder hebt das auf), siehe
## [method is_garrison].
func set_garrison(value: bool) -> void:
	_garrison = value


## Liefert [code]true[/code], wenn der Trupp eine feste Besatzung ist: Er
## bleibt an seinem Platz (z. B. am Feldquartier), zählt nicht zur Höchstzahl
## der Trupps und wird weder vom Spieler noch von der Gegner-KI geführt.
func is_garrison() -> bool:
	return _garrison


## Liefert die grobe Richtung zum Feind.
func get_enemy_direction() -> Vector3:
	return _enemy_direction


## Liefert die Gesamtzahl der Soldaten (Sollstärke).
func get_total_strength() -> int:
	return _soldiers.size()


## Liefert alle lebenden, einsatzfähigen Soldaten (keine schwer Verwundeten).
func alive_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in _soldiers:
		if is_instance_valid(soldier) and soldier.is_alive():
			result.append(soldier)
	return result


## Liefert die lebenden Soldaten, die Truppbefehlen folgen (nicht eigenständig).
func attached_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in alive_soldiers():
		if not soldier.is_detached():
			result.append(soldier)
	return result


## Liefert die lebenden eigenständigen (abgesetzten) Soldaten.
func detached_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in alive_soldiers():
		if soldier.is_detached():
			result.append(soldier)
	return result


## Setzt [param soldier] eigenständig oder gliedert ihn wieder ein und
## informiert die Beobachter ([signal roster_changed]).
func set_member_detached(soldier: Soldier, detached: bool) -> void:
	if not _soldiers.has(soldier) or soldier.is_detached() == detached:
		return
	soldier.set_detached(detached)
	roster_changed.emit()


## Gliedert alle eigenständigen Soldaten wieder in den Trupp ein.
func execute_rejoin() -> void:
	for soldier in detached_soldiers():
		set_member_detached(soldier, false)


## Liefert die Anzahl lebender Soldaten (Iststärke).
func get_alive_strength() -> int:
	var count := 0
	for soldier in _soldiers:
		if is_instance_valid(soldier) and soldier.is_alive():
			count += 1
	return count


## Liefert den Mittelpunkt der Soldaten, die Truppbefehlen folgen (sind alle
## eigenständig: aller lebenden).
func get_center() -> Vector3:
	var members := attached_soldiers()
	if members.is_empty():
		members = alive_soldiers()
	if members.is_empty():
		return global_position
	var sum := Vector3.ZERO
	for soldier in members:
		sum += soldier.global_position
	return sum / members.size()


## Liefert [code]true[/code], wenn der Trupp "Feuer halten" hat.
func is_holding_fire() -> bool:
	return _holding_fire


## Liefert den befohlenen Zieltrupp oder [code]null[/code] (auch wenn er aufgerieben ist).
func get_focus_target() -> Squad:
	if _focus_ref == null:
		return null
	var target: Squad = _focus_ref.get_ref()
	if target == null or target.get_alive_strength() == 0:
		return null
	return target


## Liefert den befohlenen Zielpanzer oder [code]null[/code] (auch wenn er
## zerstört ist).
func get_focus_tank() -> Tank:
	if _focus_tank_ref == null:
		return null
	var target: Tank = _focus_tank_ref.get_ref()
	if target == null or not target.is_alive():
		return null
	return target


## Fragt an, ob ein Soldat jetzt eine Granate werfen darf (höchstens ein Wurf
## je [constant GRENADE_INTERVAL] Sekunden). Liefert [code]true[/code] und
## sperrt den Trupp bis dahin, wenn ja. [param now] = Spielzeit in Sekunden.
func claim_grenade_throw(now: float) -> bool:
	if now < _next_grenade_time:
		return false
	_next_grenade_time = now + (_squad_type.grenade_interval if _squad_type else GRENADE_INTERVAL)
	return true


## Liefert das gemeinsame Lagebild des Trupps (gefüllt vom [VisionSystem]).
func get_knowledge() -> SquadKnowledge:
	return _knowledge


## Liefert den Adapter, über den Befehle ([UnitCommand]) diesen Trupp erreichen.
func as_order_receiver() -> SquadOrderAdapter:
	if _order_adapter == null:
		_order_adapter = SquadOrderAdapter.new(self)
	return _order_adapter


## Liefert die Formationsplätze für [param count] Soldaten ohne sie zu
## besetzen (z. B. zum Aufstellen beim Erzeugen).
func compute_formation(center: Vector3, facing: Vector3, count: int, snap_to_navigation: bool) -> Array[Vector3]:
	var navigation_map := get_world_3d().navigation_map if snap_to_navigation and is_inside_tree() else RID()
	return _formation.compute_slots(center, facing, count, navigation_map)


# ================================================================ Befehle

## Blendet die Auswahlanzeige ein (nur Soldaten, die Truppbefehlen folgen)
## oder aus (alle).
func set_selected(value: bool) -> void:
	for soldier in alive_soldiers():
		soldier.set_selected(value and not soldier.is_detached())
	selection_changed.emit(value)


## Schaltet "Feuer halten" ein ([param hold] = true) oder gibt das Feuer frei.
## Einzelbefehle der Soldaten im Trupp (eigener Feuerbefehl, eigenes Ziel)
## entfallen; eigenständige Soldaten behalten ihre eigenen.
func execute_fire_mode(hold: bool) -> void:
	for soldier in _soldiers:
		if is_instance_valid(soldier) and not soldier.is_detached():
			soldier.clear_own_fire_orders()
	if hold == _holding_fire:
		return
	_holding_fire = hold
	fire_mode_changed.emit(hold)


## Befiehlt, das Feuer auf [param target] zu konzentrieren; [code]null[/code]
## gibt die Zielwahl frei. Ein Angriffsbefehl hebt "Feuer halten" auf.
## Trupps der eigenen Partei werden ignoriert (kein Freundbeschuss).
func execute_attack(target: Squad) -> void:
	if target and (not is_instance_valid(target) or target.get_faction() == _faction):
		return
	_focus_ref = weakref(target) if target else null
	for soldier in _soldiers:
		if is_instance_valid(soldier) and not soldier.is_detached():
			soldier.clear_own_fire_orders()
	if target:
		execute_fire_mode(false)
	if _focus_tank_ref:
		_focus_tank_ref = null
		focus_tank_changed.emit(null)
	focus_target_changed.emit(target)


## Befiehlt den Kampf gegen den Panzer [param target]: Die
## Panzerabwehrschützen nehmen ihn bevorzugt ins Ziel, sobald er in Reichweite
## und Sicht ist ([method SoldierCombat.update]); alle anderen kämpfen weiter
## gegen Soldaten. Hebt "Feuer halten" und einen Zieltrupp auf. Eigene Panzer
## werden ignoriert.
func execute_attack_tank(target: Tank) -> void:
	if target == null or not is_instance_valid(target) or target.get_faction() == _faction:
		return
	_focus_tank_ref = weakref(target)
	for soldier in _soldiers:
		if is_instance_valid(soldier) and not soldier.is_detached():
			soldier.clear_own_fire_orders()
	execute_fire_mode(false)
	if _focus_ref:
		_focus_ref = null
		focus_target_changed.emit(null)
	focus_tank_changed.emit(target)


## Gibt allen Soldaten, die Truppbefehlen folgen, die Haltung [param stance]
## vor ([constant Stance.AUTOMATIC] = automatisch).
func execute_stance(stance: int) -> void:
	for soldier in attached_soldiers():
		soldier.set_stance_override(stance)


## Bewegt den Trupp zu [param target] mit Blickrichtung [param facing].
## Bei [param use_cover] werden freie Deckungsplätze nahe dem Ziel
## automatisch besetzt; die übrigen Soldaten gehen in Formation.
## [param run] = rennen statt gehen (Doppel-Rechtsklick).
## Eigenständige Soldaten bleiben, wo sie sind.
func execute_move(target: Vector3, facing: Vector3, use_cover: bool = true, run: bool = false) -> void:
	var members := attached_soldiers()
	if members.is_empty():
		return
	facing = _flatten_or_default(facing)
	for soldier in members:
		soldier.release_cover()

	var assignment := SlotAssignment.new(members)
	if use_cover:
		_assign_cover(assignment, members, target, facing, run)
	if not assignment.is_empty():
		_assign_formation(assignment, target, facing, run)


## Bewegt nur [param soldier] (Einzelbefehl) zu [param target]: mit
## [param use_cover] auf den besten freien Deckungsplatz nahe dem Ziel,
## sonst genau auf das Ziel. Gehört der Soldat nicht zum Trupp oder ist
## er gefallen, passiert nichts.
func execute_member_move(soldier: Soldier, target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> void:
	if not _soldiers.has(soldier) or not soldier.is_alive():
		return
	facing = _flatten_or_default(facing)
	soldier.release_cover()
	if use_cover:
		var covers := _cover_selection.select(_all_cover_points(), target, facing, 1)
		if not covers.is_empty():
			soldier.set_stance_override(Stance.AUTOMATIC)
			soldier.move_to(covers[0].global_position, covers[0].get_facing(), covers[0], run)
			return
	soldier.move_to(target, facing, null, run)


## Dreht alle Soldaten, die Truppbefehlen folgen, auf der Stelle zum Punkt
## [param point] ("Ausrichten", siehe [method Soldier.face_towards]).
func execute_face(point: Vector3) -> void:
	for soldier in attached_soldiers():
		soldier.face_towards(point)


## Handgranate auf Befehl: Der Soldat des Trupps (nicht eigenständig) mit
## Granate, der [param point] am nächsten ist und dabei weit genug weg steht,
## wirft dorthin (siehe [method Soldier.order_grenade]). Liefert
## [code]true[/code], wenn jemand den Befehl annimmt. [param smoke] =
## Rauchgranate; ein Sanitäter mit Patient wirft nur, wenn sonst keiner kann.
func execute_grenade(point: Vector3, smoke: bool = false) -> bool:
	var best: Soldier = null
	var best_distance := INF
	for soldier in attached_soldiers():
		var grenadier := soldier.get_grenadier()
		if grenadier.is_throwing() or not grenadier.can_throw_at(point, smoke):
			continue
		var distance := soldier.global_position.distance_to(point)
		if soldier.get_medic() and soldier.get_medic().get_patient():
			distance += BUSY_MEDIC_PENALTY
		if distance < best_distance:
			best_distance = distance
			best = soldier
	return best != null and best.order_grenade(point, smoke)


## Liefert [code]true[/code], wenn ein Soldat, der Truppbefehlen folgt, noch
## eine Rauchgranate hat.
func has_smoke() -> bool:
	return attached_soldiers().any(func(soldier: Soldier) -> bool: return soldier.get_grenadier().get_smoke_count() > 0)


## Lässt alle Soldaten, die Truppbefehlen folgen, sofort stehen bleiben
## ("Halt", siehe [method Soldier.halt]).
func execute_stop() -> void:
	for soldier in attached_soldiers():
		soldier.halt()


## Verteilt Soldaten auf die besten freien Deckungsplätze.
## Gibt es Deckung, wird die Haltung aller Soldaten wieder automatisch.
func _assign_cover(assignment: SlotAssignment, members: Array[Soldier], target: Vector3, facing: Vector3, run: bool) -> void:
	var covers := _cover_selection.select(_all_cover_points(), target, facing, members.size())
	if covers.is_empty():
		return
	execute_stance(Stance.AUTOMATIC)
	for cover in covers:
		assignment.take_nearest(cover.global_position).move_to(cover.global_position, cover.get_facing(), cover, run)


## Stellt die restlichen Soldaten der Zuordnung in Formation auf.
func _assign_formation(assignment: SlotAssignment, target: Vector3, facing: Vector3, run: bool) -> void:
	for slot in compute_formation(target, facing, assignment.remaining(), true):
		assignment.take_nearest(slot).move_to(slot, facing, null, run)


## Pionierarbeit: [constant TASK_BUILD] baut eine Feldstellung vor dem Trupp
## (Front in Feindrichtung), [constant TASK_DIG] hebt dort einen Schützengraben
## aus (nur auf offenem Gelände, siehe [method TrenchSite.can_dig_at]); beide
## zusammen höchstens [constant MAX_FORTIFICATIONS]. [constant TASK_CLEAR]
## räumt Bäume und Zäune im Umkreis. Nur Trupptypen mit
## [member SquadType.can_build]. Liefert [code]true[/code], wenn die Arbeit beginnt.
func execute_engineering(task: StringName) -> bool:
	if not can_engineer() or get_alive_strength() == 0:
		return false
	if task not in [TASK_BUILD, TASK_DIG, TASK_CLEAR]:
		return false
	# Ein abgelehnter Bauauftrag (Höchstzahl erreicht, kein offenes Gelände)
	# bricht die laufende Arbeit nicht ab.
	if task in [TASK_BUILD, TASK_DIG] and _fortifications_started >= MAX_FORTIFICATIONS:
		return false
	var center := get_center()
	var facing := _enemy_direction
	if task == TASK_DIG and not TrenchSite.can_dig_at(self, center + facing * TRENCH_AHEAD, facing):
		TrenchSite.show_refusal(self)
		return false
	if is_instance_valid(_work):
		_work.cancel()
	match task:
		TASK_BUILD:
			var spot := center + facing * FORTIFICATION_AHEAD
			_work = FortificationSite.new(self, facing)
			_work.position = spot
			_fortifications_started += 1
			_work.completed.connect(_on_fortification_built.bind(spot, facing))
			execute_move(spot - facing * BUILD_STANDOFF, facing, false)
		TASK_DIG:
			var spot := center + facing * TRENCH_AHEAD
			_work = TrenchSite.new(self, facing)
			_work.position = spot
			_fortifications_started += 1
			_work.completed.connect(_on_trench_dug.bind(spot, facing))
			execute_move(spot - facing * TrenchSite.WORK_STANDOFF, facing, false)
		TASK_CLEAR:
			_work = ObstacleClearing.new(self)
			_work.position = center
			execute_stop()
		_:
			return false
	_work.name = "Pionierarbeit"
	get_tree().current_scene.add_child(_work, true)
	return true


## Liefert [code]true[/code], wenn der Trupp Pionierarbeit leisten kann.
func can_engineer() -> bool:
	return _squad_type != null and _squad_type.can_build


## Liefert die Zahl der Feldstellungen, die der Trupp noch bauen kann.
func get_fortifications_left() -> int:
	return MAX_FORTIFICATIONS - _fortifications_started if can_engineer() else 0


## Liefert die laufende Pionierarbeit oder [code]null[/code].
func get_engineering_work() -> EngineeringWork:
	return _work if is_instance_valid(_work) else null


## Graben ausgehoben: nach kurzer Wartezeit (Wegfindung) hineinsteigen.
func _on_trench_dug(spot: Vector3, facing: Vector3) -> void:
	await get_tree().create_timer(TRENCH_OCCUPY_DELAY).timeout
	if is_inside_tree() and get_alive_strength() > 0 and get_engineering_work() == null:
		execute_move(spot, facing, true)


## Feldstellung fertig: die neuen Deckungsplätze besetzen.
func _on_fortification_built(spot: Vector3, facing: Vector3) -> void:
	if get_alive_strength() > 0:
		execute_move(spot, facing, true)


## Ein Soldat ist schwer verwundet oder gefallen: Beobachter informieren. Ist
## niemand mehr einsatzfähig, meldet sich der Trupp beim
## [code]SquadRegistry[/code] ab (Truppleiste, Icons, Höchstzahl der Trupps);
## Verwundete und Gefallene bleiben liegen.
func _on_soldier_lost() -> void:
	roster_changed.emit()
	if get_alive_strength() == 0:
		set_selected(false)
		SquadRegistry.unregister(self)


## Ein schwer Verwundeter ist wieder einsatzfähig: War der Trupp abgemeldet,
## meldet er sich wieder an.
func _on_soldier_treated() -> void:
	SquadRegistry.register(self)
	roster_changed.emit()


## Liefert alle Deckungsplätze der Szene.
func _all_cover_points() -> Array[CoverPoint]:
	var result: Array[CoverPoint] = []
	for node in get_tree().get_nodes_in_group(&"cover_points"):
		if node is CoverPoint:
			result.append(node)
	return result


## Macht [param facing] waagerecht und normiert; bei Nullvektor die Feindrichtung.
func _flatten_or_default(facing: Vector3) -> Vector3:
	facing.y = 0.0
	if facing.length_squared() <= 0.001:
		return _enemy_direction
	return facing.normalized()
