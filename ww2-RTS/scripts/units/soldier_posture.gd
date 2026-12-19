class_name SoldierPosture
extends RefCounted
## Verwaltet die Haltung eines Soldaten (stehen, hocken, liegen).
##
## Die Haltung ergibt sich aus zwei Quellen:
## 1. einer Vorgabe des Spielers (V/C/X), die Vorrang hat, oder
## 2. der automatischen Haltung des aktuellen Verhaltenszustands
##    ([method SoldierState.get_automatic_stance]).

## Die tatsächliche Haltung hat sich geändert.
signal stance_changed(stance: Stance.Id)

## Vorgabe des Spielers oder [constant Stance.AUTOMATIC].
var _override: int = Stance.AUTOMATIC
## Zuletzt ermittelte Haltung.
var _current: Stance.Id = Stance.Id.STAND


## Setzt die Vorgabe des Spielers; [constant Stance.AUTOMATIC] hebt sie auf.
## Ungültige Werte werden ignoriert.
## Eine gültige Vorgabe gilt sofort (nicht erst beim nächsten [method resolve]),
## damit z. B. das Sichtsystem einen frisch hockend aufgestellten Soldaten
## nicht noch einen Physikschritt lang als stehend sieht.
func set_override(value: int) -> void:
	if value == Stance.AUTOMATIC or Stance.is_valid(value):
		_override = value
	if has_override() and _override != _current:
		_current = _override as Stance.Id
		stance_changed.emit(_current)


## Liefert [code]true[/code], wenn der Spieler eine Haltung vorgegeben hat.
func has_override() -> bool:
	return _override != Stance.AUTOMATIC


## Ermittelt die Haltung aus Vorgabe und [param automatic] und merkt sie sich.
## [param force_lower] (Soldat festgenagelt) senkt eine Vorgabe des Spielers
## um eine Stufe (die automatische Haltung senkt der Soldat schon selbst).
## [param sprinting] (Soldat rennt): immer aufrecht, die Vorgabe ruht so lange.
func resolve(automatic: Stance.Id, force_lower: bool = false, sprinting: bool = false) -> Stance.Id:
	var resolved: Stance.Id = _override as Stance.Id if has_override() else automatic
	if force_lower and has_override() and resolved != Stance.Id.PRONE:
		resolved = (resolved + 1) as Stance.Id
	if sprinting:
		resolved = Stance.Id.STAND
	if resolved != _current:
		_current = resolved
		stance_changed.emit(resolved)
	return resolved


## Liefert die Haltung, die bei [param automatic] gelten würde, ohne sie zu übernehmen.
func preview(automatic: Stance.Id) -> Stance.Id:
	return _override as Stance.Id if has_override() else automatic


## Liefert die zuletzt ermittelte Haltung.
func get_current() -> Stance.Id:
	return _current
