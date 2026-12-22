class_name SoldierMedic
extends RefCounted
## Versorgung Verwundeter: Patienten suchen, hinlaufen, behandeln, zurückkehren.
##
## Einzelverantwortung (SRP) neben [SoldierCombat] und [SoldierGrenadier]; nur
## Soldaten mit der Rolle [constant SoldierRole.Id.MEDIC] haben diesen Baustein.
## Ablauf ohne Zutun des Spielers:
## 1. Steht der Sanitäter bereit (oder in Deckung), sucht er in
##    [constant SEARCH_RADIUS] m um seinen Posten den nächsten schwer
##    Verwundeten der eigenen Partei ([constant Soldier.DOWNED_GROUP]), um den
##    sich noch kein anderer Sanitäter kümmert ([method Soldier.get_caretaker]).
## 2. Er rennt hin und versorgt ihn ([SoldierTreatingState]).
## 3. Ist niemand mehr zu versorgen, geht er auf seinen Posten zurück (in seine
##    alte Deckung, falls sie noch frei ist).
## Befehle gehen vor: Jeder Marsch-, Halt- oder Wurfbefehl bricht ab
## ([method cancel]); danach sucht er vom neuen Platz aus weiter.

## Umkreis (m) um den Posten, in dem der Sanitäter Verwundete sucht.
const SEARCH_RADIUS: float = 40.0
## Abstand der Suchen in Sekunden.
const SEARCH_INTERVAL: float = 0.5
## Pause (s) bis zur nächsten Suche nach dem Befehl "Halt".
const HALT_PAUSE: float = 10.0
## So nah (m) neben dem Verwundeten kniet der Sanitäter.
const APPROACH_DISTANCE: float = 0.8
## Bis zu diesem Abstand (m) kann er behandeln.
const TREAT_DISTANCE: float = 1.8
## So lange (s) lässt er einen Verwundeten aus, den er nicht erreicht hat.
const UNREACHABLE_TIME: float = 15.0

## Der Sanitäter.
var _soldier: Soldier
## Aktueller Patient oder [code]null[/code]. Untypisiert, weil er inzwischen gelöscht sein kann.
var _patient: Variant = null
## Restzeit bis zur nächsten Suche (s).
var _search_left: float = SEARCH_INTERVAL
## Hat der Sanitäter seinen Posten für einen Patienten verlassen?
var _away: bool = false
## Läuft er gerade zurück auf seinen Posten (oder hat es versucht)?
var _returning: bool = false
## Posten, Blickrichtung und Deckung vor dem Aufbruch.
var _post: Vector3 = Vector3.ZERO
var _post_facing: Vector3 = Vector3.FORWARD
var _post_cover: CoverPoint = null
## Nicht erreichte Verwundete: Kennung -> Spielzeit, ab der er es wieder versucht.
var _skipped: Dictionary = {}


## Erzeugt die Versorgung für [param soldier].
func _init(soldier: Soldier) -> void:
	_soldier = soldier


## Ein Schritt. [param may_act] = der Soldat ist handlungsfähig und hat nichts
## Dringenderes zu tun (nicht festgenagelt, kein Wurf).
func update(delta: float, may_act: bool) -> void:
	if _patient != null:
		_follow_patient()
		return
	_search_left -= delta
	if not may_act or _search_left > 0.0:
		return
	_search_left = SEARCH_INTERVAL
	# Unterwegs sucht er nur auf dem eigenen Rückweg, nie auf einem befohlenen Marsch.
	if _soldier.is_moving() and not _away:
		return
	var next := _find_patient()
	if next:
		_go_to(next)
	elif _away and not _soldier.is_moving():
		_return_to_post()


## Bricht ab (neuer Befehl, verwundet, gefallen) und sucht frühestens nach
## [param pause] Sekunden weiter. Der Platz danach ist der neue Posten.
func cancel(pause: float = SEARCH_INTERVAL) -> void:
	_patient = null
	_away = false
	_returning = false
	_search_left = pause


## Liefert den Verwundeten, zu dem der Sanitäter unterwegs ist oder den er
## versorgt, sonst [code]null[/code].
func get_patient() -> Soldier:
	return _patient as Soldier if is_instance_valid(_patient) else null


## Verfolgt den aktuellen Patienten: ankommen, behandeln, abschließen.
func _follow_patient() -> void:
	var patient := get_patient()
	var state := _soldier.get_state()
	if patient == null or not patient.is_downed():
		_patient = null  # versorgt oder verblutet
		if state is SoldierMovingState:
			_soldier.change_state(SoldierIdleState.new(_soldier))
		return
	if state is SoldierMovingState or state is SoldierTreatingState:
		return
	if _flat_distance(_soldier.global_position, patient.global_position) <= TREAT_DISTANCE:
		_soldier.change_state(SoldierTreatingState.new(_soldier, patient))
	else:
		_skipped[patient.get_instance_id()] = VisionService.now() + UNREACHABLE_TIME
		_patient = null


## Liefert den nächsten freien Verwundeten im Umkreis des Postens oder [code]null[/code].
func _find_patient() -> Soldier:
	var origin := _soldier.global_position
	var center := _post if _away else origin
	var best: Soldier = null
	var best_distance := INF
	for node in _soldier.get_tree().get_nodes_in_group(Soldier.DOWNED_GROUP):
		var other := node as Soldier
		if other == null or other.get_faction() != _soldier.get_faction() or other.get_caretaker() != null:
			continue
		if _flat_distance(center, other.global_position) > SEARCH_RADIUS:
			continue
		if float(_skipped.get(other.get_instance_id(), 0.0)) > VisionService.now():
			continue
		var distance := _flat_distance(origin, other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


## Rennt zu [param patient] und merkt sich beim ersten Aufbruch den Posten.
func _go_to(patient: Soldier) -> void:
	if not _away:
		_away = true
		_post = _soldier.global_position
		_post_facing = _soldier.get_ordered_facing()
		_post_cover = _soldier.get_current_cover()
	_returning = false
	_patient = patient
	patient.assign_caretaker(_soldier)
	var target := patient.global_position
	var away := _soldier.global_position - target
	away.y = 0.0
	if away.length() > TREAT_DISTANCE:
		_soldier.move_on_own(target + away.normalized() * APPROACH_DISTANCE, -away, null, true)
	else:
		_soldier.change_state(SoldierTreatingState.new(_soldier, patient))


## Geht auf den Posten zurück. Steht er nach dem Rückweg wieder, ist er da (oder
## der Weg ist versperrt) und der Platz gilt als neuer Posten.
func _return_to_post() -> void:
	if _returning:
		_away = false
		_returning = false
		return
	_returning = true
	var cover := _post_cover if is_instance_valid(_post_cover) and _post_cover.is_free() else null
	_soldier.move_on_own(_post, _post_facing, cover)


## Liefert den waagerechten Abstand zweier Punkte in Metern.
static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
