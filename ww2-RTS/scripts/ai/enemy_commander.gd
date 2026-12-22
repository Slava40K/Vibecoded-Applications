class_name EnemyCommander
extends Node
## Führt alle Trupps einer computergesteuerten Partei.
##
## Jeder Trupp hat seine eigene [SquadAI]; der Kommandeur stimmt sie ab:
## - Ziele sind die Flaggen ([CapturePoint]). Jeder Trupp bekommt eine
##   eigene Flagge ([method SquadAI.set_objective]): Angegriffen wird die
##   nächste Flagge, die nicht sicher in eigener Hand ist. Eine eingenommene
##   Flagge hält ein Trupp; weitere Trupps dort ziehen zur nächsten. Hat ein
##   Trupp seine Flagge sicher und greift kein anderer an, zieht er selbst
##   weiter ([method _reassign]). Gehören alle Flaggen der KI, bekommt jede
##   Flagge ohne Halter einen Trupp von einer Flagge mit mehreren.
## - Feuer und Bewegung: Kennt ein Trupp mit derselben Flagge Gegner, springt
##   immer nur einer, während die anderen aus der Deckung Feuerschutz geben
##   ([method may_bound]). Ohne Feindberührung rücken alle zugleich vor.
## - Trupps mit derselben Flagge bekommen eigene Angriffsbahnen
##   ([constant LANE_SPACING] seitlich versetzt), damit sie nicht in dieselbe
##   Deckung drängen und die Flagge von zwei Seiten fassen.
## - Verstärkung: Der Kommandeur kauft mit den Nachschubpunkten seiner
##   Partei Trupps und Panzer nach einem festen Plan ([constant PURCHASE_PLAN])
##   und übernimmt eintreffende Trupps ([signal ReinforcementManager.squad_arrived])
##   und Panzer ([signal ReinforcementManager.tank_arrived]).
## - Panzer (21.12.2026): Jeder Panzer hat eine [TankAI]. Er unterstützt an
##   der nächsten Flagge, die nicht sicher in eigener Hand ist
##   ([method tank_objective_for]), und schießt selbstständig.
## - Feldquartiere (22.12.2026, [code]konzepte/field_hq.md[/code]): Wird das
##   eigene Feldquartier bedrängt ([method FieldHQ.is_under_attack]), gehen
##   die [constant HQ_DEFENDERS] nächsten Trupps dorthin zurück, bis es wieder
##   sicher ist; Panzer ebenso. Ist die KI stark genug
##   ([method _assault_size]: Mehrheit der Flaggen und mindestens
##   [constant HQ_ASSAULT_MIN_SQUADS] Trupps mehr, als es Flaggen gibt),
##   greifen diese überzähligen Trupps das feindliche Feldquartier an. Die
##   feste Besatzung des eigenen Feldquartiers führt der Kommandeur nicht.
## - Die KI startet erst, wenn die Wegfindung fertig ist, und nach
##   [member start_delay] Sekunden.

## Seitlicher Abstand der Angriffsbahnen (m).
const LANE_SPACING: float = 20.0
## Abstand der Neuverteilung der Ziele (s).
const REASSIGN_INTERVAL: float = 5.0
## Abstand der Kaufentscheidungen (s).
const PURCHASE_INTERVAL: float = 3.0
## Platzhalter im Kaufplan: der nächste Panzer der eigenen Partei
## ([TankTypes.all_for], reihum).
const TANK_ENTRY: StringName = &"tank"
## Reihenfolge der Käufe (wiederholt sich): vor allem Schützen, dazu
## Spezialisten und zwei Panzer. Der Kommandeur spart jeweils auf den
## nächsten Eintrag; ist die Höchstzahl der Panzer erreicht (oder hat die
## Partei keine), überspringt er den Panzer.
const PURCHASE_PLAN: Array[StringName] = [&"rifle", &"assault", &"mg", TANK_ENTRY, &"rifle", &"sniper", &"at",
	&"rifle", TANK_ENTRY, &"elite", &"recon", &"assault", &"pioneer", &"mg"]

## So viele Trupps schickt die KI zurück, wenn ihr Feldquartier bedrängt wird.
const HQ_DEFENDERS: int = 2
## Ab so vielen überzähligen Trupps (über einen je Flagge hinaus) beginnt der
## Angriff auf das feindliche Feldquartier.
const HQ_ASSAULT_MIN_SQUADS: int = 2

## Wartezeit nach dem Start der Karte (s).
@export var start_delay: float = 5.0

## Die gesteuerten Trupps.
var _ais: Array[SquadAI] = []
## Die gesteuerten Panzer.
var _tank_ais: Array[TankAI] = []
## Nächster Panzertyp für [constant TANK_ENTRY].
var _tank_index: int = 0
## Alle Flaggen.
var _objectives: Array[CapturePoint] = []
## Eigenes Feldquartier (verteidigen) oder [code]null[/code].
var _own_hq: FieldHQ = null
## Feldquartier des Gegners (angreifen) oder [code]null[/code].
var _enemy_hq: FieldHQ = null
## Läuft die KI schon?
var _running: bool = false
## Partei der KI (aus dem ersten Trupp bzw. [method set_reinforcements]).
var _faction: int = -1
## Verstärkungssystem oder [code]null[/code] (dann kauft die KI nichts).
var _reinforcements: ReinforcementManager = null
## Sammelpunkt für nachgekaufte Trupps (Rückzug).
var _default_rally: Vector3 = Vector3.ZERO
## Hat die KI schon einen Sammelpunkt?
var _has_rally: bool = false
## Nächster Eintrag in [constant PURCHASE_PLAN].
var _plan_index: int = 0
## Restzeiten (s).
var _reassign_left: float = 0.0
var _purchase_left: float = 0.0


## Legt eine einzelne Flagge als Ziel fest (wie bisher).
func set_objective(objective: CapturePoint) -> void:
	set_objectives([objective])


## Legt alle Flaggen als mögliche Ziele fest.
func set_objectives(objectives: Array[CapturePoint]) -> void:
	_objectives = objectives.duplicate()


## Legt das eigene Feldquartier fest: Wird es bedrängt, schickt die KI
## Trupps zurück.
func set_own_headquarters(hq: FieldHQ) -> void:
	_own_hq = hq
	if not GameEvents.hq_attacked.is_connected(_on_hq_attacked):
		GameEvents.hq_attacked.connect(_on_hq_attacked)


## Legt das Feldquartier des Gegners fest: Ist die KI stark genug, greift
## sie es an.
func set_enemy_headquarters(hq: FieldHQ) -> void:
	_enemy_hq = hq


## Liefert das eigene Feldquartier oder [code]null[/code].
func get_own_headquarters() -> FieldHQ:
	return _own_hq if is_instance_valid(_own_hq) else null


## Liefert das Feldquartier des Gegners oder [code]null[/code].
func get_enemy_headquarters() -> FieldHQ:
	return _enemy_hq if is_instance_valid(_enemy_hq) else null


## Verbindet die KI mit dem Verstärkungssystem: sie kauft für [param faction]
## Trupps und übernimmt die eintreffenden.
func set_reinforcements(manager: ReinforcementManager, faction: Faction.Id) -> void:
	_reinforcements = manager
	_faction = faction
	manager.squad_arrived.connect(_on_squad_arrived)
	manager.tank_arrived.connect(_on_tank_arrived)


## Setzt den Rückzugs-Sammelpunkt für Trupps, die über die Verstärkung kommen.
func set_default_rally(rally: Vector3) -> void:
	_default_rally = rally
	_has_rally = true


## Übernimmt [param squad] mit dem Rückzugs-Sammelpunkt [param rally].
func add_squad(squad: Squad, rally: Vector3) -> SquadAI:
	if _faction < 0:
		_faction = squad.get_faction()
	if not _has_rally:
		_default_rally = rally
		_has_rally = true
	var ai := SquadAI.new(squad, self, rally)
	_ais.append(ai)
	if _running:
		_assign_new(ai)
		_assign_lanes()
	return ai


## Übernimmt den Panzer [param tank] (eigene Partei, nicht vom Spieler gesteuert).
func add_tank(tank: Tank) -> TankAI:
	for existing in _tank_ais:
		if existing.get_tank() == tank:
			return existing
	var ai := TankAI.new(tank, self)
	_tank_ais.append(ai)
	return ai


## Liefert die Führungen der Panzer.
func get_tank_ais() -> Array[TankAI]:
	return _tank_ais


## Liefert das Ziel für einen Panzer bei [param from]: das eigene
## Feldquartier, solange es bedrängt wird, sonst die nächste Flagge, die
## nicht sicher in eigener Hand ist, sonst das feindliche Feldquartier, wenn
## dort schon Trupps angreifen, sonst die eigene Flagge, die dem Gegner am
## nächsten liegt ([code]null[/code] ohne Ziele).
func tank_objective_for(from: Vector3) -> ObjectiveZone:
	if _own_hq_threatened():
		return _own_hq
	var targets := _targets()
	if not targets.is_empty():
		return _nearest(targets, from)
	if get_enemy_headquarters() != null and not _group_of(_enemy_hq).is_empty():
		return _enemy_hq
	return _front_objective()


## Liefert die erste Flagge oder [code]null[/code] (ältere Aufrufer).
func get_objective() -> CapturePoint:
	for objective in _objectives:
		if is_instance_valid(objective):
			return objective
	return null


## Liefert alle Flaggen.
func get_objectives() -> Array[CapturePoint]:
	return _objectives


## Liefert die KIs der Trupps.
func get_squad_ais() -> Array[SquadAI]:
	return _ais


## Startet die KI (nach Wegfindung und Wartezeit).
func start() -> void:
	# Nur lebende Trupps bekommen ein Ziel (Testmap: die KI lässt sich nach
	# Verlusten wieder einschalten, entfernte Trupps sind dann ungültig).
	for ai in _living():
		_assign_new(ai)
	_assign_lanes()
	if start_delay > 0.0:
		await get_tree().create_timer(start_delay, false).timeout
	_running = true


## Hält die KI an: Trupps und Panzer behalten ihren letzten Befehl
## (Testmap, Schalter "Gegner-KI"). [method start] setzt sie fort.
func stop() -> void:
	_running = false


## Liefert [code]true[/code], wenn die KI läuft.
func is_running() -> bool:
	return _running


## Liefert [code]true[/code], wenn [param asker] jetzt springen darf
## (siehe Klassenbeschreibung; nur Trupps mit derselben Flagge zählen).
func may_bound(asker: SquadAI) -> bool:
	var group := _group_of(asker.get_objective())
	var contact := false
	for ai in group:
		if not ai.threats().is_empty():
			contact = true
			break
	if not contact:
		return true
	for ai in group:
		if ai != asker and ai.get_state().is_bounding(ai):
			return false
	return true


## Lässt jede Trupp-KI im Takt entscheiden, verteilt die Ziele neu und kauft.
func _physics_process(delta: float) -> void:
	if not _running:
		return
	_reassign_left -= delta
	if _reassign_left <= 0.0:
		_reassign_left = REASSIGN_INTERVAL
		_reassign()
	_purchase_left -= delta
	if _purchase_left <= 0.0:
		_purchase_left = PURCHASE_INTERVAL
		_purchase()
	for ai in _ais:
		ai.update(delta)
	for tank_ai in _tank_ais:
		tank_ai.update(delta)


# ================================================================ Ziele

## Liefert die lebenden KIs, deren Ziel [param objective] ist.
func _group_of(objective: ObjectiveZone) -> Array[SquadAI]:
	var result: Array[SquadAI] = []
	for ai in _living():
		if ai.get_objective() == objective:
			result.append(ai)
	return result


## Liefert die KIs mit lebenden Soldaten.
func _living() -> Array[SquadAI]:
	var result: Array[SquadAI] = []
	for ai in _ais:
		if is_instance_valid(ai.get_squad()) and ai.get_squad().get_alive_strength() > 0:
			result.append(ai)
	return result


## Liefert [code]true[/code], wenn [param objective] sicher in eigener Hand ist.
func _is_secure(objective: CapturePoint) -> bool:
	return objective.get_owner_faction() == _faction and not objective.is_contested()


## Liefert die Flaggen, die angegriffen werden müssen.
func _targets() -> Array[CapturePoint]:
	var result: Array[CapturePoint] = []
	for objective in _objectives:
		if is_instance_valid(objective) and not _is_secure(objective):
			result.append(objective)
	return result


## Liefert die Flagge aus [param candidates], die [param from] am nächsten liegt.
static func _nearest(candidates: Array[CapturePoint], from: Vector3) -> CapturePoint:
	var best: CapturePoint = null
	var best_distance := INF
	for objective in candidates:
		var distance := objective.global_position.distance_to(from)
		if distance < best_distance:
			best_distance = distance
			best = objective
	return best


## Gibt einer neuen KI ein Ziel: die nächste anzugreifende Flagge, sonst die
## eigene Flagge, die dem Gegner am nächsten liegt (dort wird zuerst angegriffen).
func _assign_new(ai: SquadAI) -> void:
	var targets := _targets()
	if not targets.is_empty():
		ai.set_objective(_nearest(targets, ai.get_squad().get_center()))
		return
	ai.set_objective(_front_objective())


## Liefert die Flagge, die am weitesten vom eigenen Sammelpunkt entfernt ist
## (dort greift der Gegner zuerst an), oder [code]null[/code].
func _front_objective() -> CapturePoint:
	var front: CapturePoint = null
	var front_distance := -INF
	for objective in _objectives:
		if not is_instance_valid(objective):
			continue
		var distance := objective.global_position.distance_to(_default_rally)
		if distance > front_distance:
			front_distance = distance
			front = objective
	return front


## Verteilt die Ziele neu (siehe Klassenbeschreibung): zuerst die Aufgaben
## an den Feldquartieren, dann die Flaggen unter den übrigen Trupps.
func _reassign() -> void:
	if _assign_hq_duties():
		_assign_lanes()
	var targets := _targets()
	if targets.is_empty():
		_balance_defenders()
		return
	var living := _flag_squads()
	var attackers := 0
	for ai in living:
		if ai.get_objective() == null or targets.has(ai.get_objective()):
			attackers += 1
	var changed := false
	var defenders: Dictionary = {}  # Flagge -> schon ein Halter
	for ai in living:
		var objective := ai.get_objective()
		if objective != null and targets.has(objective):
			continue
		if objective == null or defenders.has(objective) or attackers == 0:
			ai.set_objective(_nearest(targets, ai.get_squad().get_center()))
			attackers += 1
			changed = true
		else:
			defenders[objective] = true
	if changed:
		_assign_lanes()


## Alle Flaggen sind in eigener Hand: Flaggen ohne Halter bekommen den
## nächsten Trupp von einer Flagge, die mehrere Halter hat.
func _balance_defenders() -> void:
	var groups: Dictionary = {}
	for objective in _objectives:
		if is_instance_valid(objective):
			groups[objective] = _group_of(objective)
	var changed := false
	for objective: CapturePoint in groups:
		if not (groups[objective] as Array).is_empty():
			continue
		var best: SquadAI = null
		var best_distance := INF
		for other: CapturePoint in groups:
			var group: Array = groups[other]
			if group.size() < 2:
				continue
			for ai: SquadAI in group:
				var distance := ai.get_squad().get_center().distance_to(objective.global_position)
				if distance < best_distance:
					best_distance = distance
					best = ai
		if best:
			(groups[best.get_objective()] as Array).erase(best)
			best.set_objective(objective)
			(groups[objective] as Array).append(best)
			changed = true
	if changed:
		_assign_lanes()


## Verteilt die Bahnen je Flagge gleichmäßig um die Mitte (zwei Trupps: −10 m
## und +10 m), geordnet nach der seitlichen Lage der Trupps, damit sich ihre
## Wege nicht kreuzen.
func _assign_lanes() -> void:
	var groups: Dictionary = {}
	for ai in _living():
		var objective := ai.get_objective()
		if objective == null:
			continue
		if not groups.has(objective):
			groups[objective] = []
		groups[objective].append(ai)
	for objective: ObjectiveZone in groups:
		var ordered: Array = groups[objective]
		ordered.sort_custom(func(a: SquadAI, b: SquadAI) -> bool:
			return a.lateral_of(a.get_squad().get_center()) < b.lateral_of(b.get_squad().get_center()))
		var count := ordered.size()
		for i in count:
			(ordered[i] as SquadAI).set_lane_offset((i - (count - 1) / 2.0) * LANE_SPACING)


# ================================================================ Feldquartiere

## Liefert [code]true[/code], wenn das eigene Feldquartier bedrängt wird.
func _own_hq_threatened() -> bool:
	var hq := get_own_headquarters()
	return hq != null and hq.is_under_attack()


## Liefert [code]true[/code], wenn [param ai] eine Aufgabe an einem
## Feldquartier hat (verteidigen oder angreifen).
func _has_hq_duty(ai: SquadAI) -> bool:
	return ai.get_objective() is FieldHQ


## Liefert die lebenden KIs ohne Aufgabe an einem Feldquartier (sie teilen
## sich die Flaggen).
func _flag_squads() -> Array[SquadAI]:
	var result: Array[SquadAI] = []
	for ai in _living():
		if not _has_hq_duty(ai):
			result.append(ai)
	return result


## Zählt die Flaggen, die die KI hält.
func _flags_held() -> int:
	var count := 0
	for objective in _objectives:
		if is_instance_valid(objective) and objective.get_owner_faction() == _faction:
			count += 1
	return count


## Zählt die gültigen Flaggen.
func _flag_count() -> int:
	var count := 0
	for objective in _objectives:
		if is_instance_valid(objective):
			count += 1
	return count


## Liefert, wie viele Trupps das feindliche Feldquartier angreifen sollen
## (0 = kein Angriff). "Stark genug" heißt: Die KI hält die Mehrheit der
## Flaggen und hat nach Abzug der Verteidiger des eigenen Feldquartiers mehr
## Trupps, als es Flaggen gibt; ein Trupp je Flagge bleibt zurück. Begonnen
## wird erst mit [constant HQ_ASSAULT_MIN_SQUADS] überzähligen Trupps; ein
## laufender Angriff geht weiter, solange noch einer überzählig ist.
func _assault_size(defenders: int) -> int:
	var hq := get_enemy_headquarters()
	if hq == null or hq.is_captured():
		return 0
	var flags := _flag_count()
	if flags > 0 and _flags_held() * 2 <= flags:
		return 0
	var surplus := _living().size() - defenders - flags
	var running := not _group_of(hq).is_empty()
	return surplus if surplus >= (1 if running else HQ_ASSAULT_MIN_SQUADS) else 0


## Verteilt die Aufgaben an den Feldquartieren: Verteidiger für das eigene,
## solange es bedrängt wird, und Angreifer für das feindliche, wenn die KI
## stark genug ist. Liefert [code]true[/code], wenn sich ein Ziel geändert hat.
func _assign_hq_duties() -> bool:
	var defenders := mini(HQ_DEFENDERS, _living().size()) if _own_hq_threatened() else 0
	var changed := _fill_duty(get_own_headquarters(), defenders)
	return _fill_duty(get_enemy_headquarters(), _assault_size(defenders)) or changed


## Sorgt dafür, dass genau [param wanted] Trupps das Feldquartier [param hq]
## als Ziel haben: Fehlen welche, kommen die nächsten Trupps von den Flaggen
## dazu (zuletzt solche, die allein eine Flagge halten); sind es zu viele,
## bekommen die entferntesten wieder eine Flagge. Liefert [code]true[/code]
## bei einer Änderung.
func _fill_duty(hq: FieldHQ, wanted: int) -> bool:
	if hq == null:
		return false
	var current := _group_of(hq)
	var here := hq.global_position
	var by_distance := func(a: SquadAI, b: SquadAI) -> bool:
		return a.get_squad().get_center().distance_to(here) < b.get_squad().get_center().distance_to(here)
	if current.size() > wanted:
		current.sort_custom(by_distance)
		for i in range(wanted, current.size()):
			current[i].set_objective(null)
			_assign_new(current[i])
		return true
	if current.size() == wanted:
		return false
	var free: Array[SquadAI] = []
	var holders: Array[SquadAI] = []
	for ai in _flag_squads():
		if _is_sole_holder(ai):
			holders.append(ai)
		else:
			free.append(ai)
	free.sort_custom(by_distance)
	holders.sort_custom(by_distance)
	var candidates := free + holders
	var changed := false
	for i in mini(wanted - current.size(), candidates.size()):
		candidates[i].set_objective(hq)
		changed = true
	return changed


## Liefert [code]true[/code], wenn [param ai] als einziger Trupp eine sichere
## Flagge hält.
func _is_sole_holder(ai: SquadAI) -> bool:
	var flag := ai.get_objective() as CapturePoint
	return flag != null and _is_secure(flag) and _group_of(flag).size() == 1


## Das Feldquartier von [param faction] wird angegriffen: Ist es das eigene,
## werden die Ziele sofort neu verteilt (nicht erst im nächsten Takt).
func _on_hq_attacked(faction: int) -> void:
	if faction == _faction:
		_reassign_left = 0.0


# ================================================================ Verstärkung

## Kauft den nächsten Trupp oder Panzer des Plans, sobald die Punkte reichen.
## Ein Panzer, der nicht geht (Höchstzahl, kein Panzer der Partei), wird
## übersprungen.
func _purchase() -> void:
	if _reinforcements == null or _faction < 0:
		return
	var entry := PURCHASE_PLAN[_plan_index % PURCHASE_PLAN.size()]
	var type_id := _next_tank_type() if entry == TANK_ENTRY else entry
	var reason := _reinforcements.check_request(_faction, type_id) if type_id != &"" else ReinforcementManager.UNKNOWN_TYPE
	if entry == TANK_ENTRY and reason in [ReinforcementManager.TANK_LIMIT, ReinforcementManager.UNKNOWN_TYPE]:
		_plan_index += 1
		return
	if reason != ReinforcementManager.OK:
		return
	if _reinforcements.request(_faction, type_id):
		_plan_index += 1
		if entry == TANK_ENTRY:
			_tank_index += 1


## Liefert die Kennung des nächsten Panzers der eigenen Partei (reihum) oder
## [code]&""[/code], wenn die Partei keine Panzer hat.
func _next_tank_type() -> StringName:
	var types := TankTypes.all_for(_faction as Faction.Id)
	if types.is_empty():
		return &""
	return types[_tank_index % types.size()].id


## Ein Panzer ist eingetroffen: eigene (nicht vom Spieler gesteuerte) übernehmen.
func _on_tank_arrived(tank: Tank) -> void:
	if tank.get_faction() == _faction and not tank.is_player_controlled():
		add_tank(tank)


## Ein Trupp ist eingetroffen: eigene übernehmen.
func _on_squad_arrived(squad: Squad) -> void:
	if squad.get_faction() != _faction or squad.is_player_controlled() or squad.is_garrison():
		return
	for ai in _ais:
		if ai.get_squad() == squad:
			return
	add_squad(squad, _default_rally if _has_rally else squad.get_center())
