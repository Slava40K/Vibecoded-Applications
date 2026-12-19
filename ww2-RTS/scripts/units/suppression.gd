class_name Suppression
extends RefCounted
## Niederhaltung eines Soldaten durch Beschuss (0 = ruhig, 1 = festgenagelt).
##
## Knappe Fehlschüsse erhöhen den Wert, er klingt mit der Zeit ab. Ab
## [constant SUPPRESSED] geht der Soldat von selbst tiefer in Deckung, ab
## [constant PINNED] schießt er nicht mehr zurück.

## Der Soldat ist gerade niedergehalten worden (Schwelle überschritten).
signal became_suppressed

## Schwelle "niedergehalten".
const SUPPRESSED: float = 0.45
## Schwelle "festgenagelt".
const PINNED: float = 0.9
## Abklingen pro Sekunde.
const DECAY_PER_SECOND: float = 0.25

## Aktueller Wert (0–1).
var _value: float = 0.0


## Erhöht die Niederhaltung um [param amount].
func add(amount: float) -> void:
	var was_suppressed := is_suppressed()
	_value = clampf(_value + amount, 0.0, 1.0)
	if not was_suppressed and is_suppressed():
		became_suppressed.emit()


## Lässt die Niederhaltung um [param delta] Sekunden abklingen.
func update(delta: float) -> void:
	_value = maxf(0.0, _value - DECAY_PER_SECOND * delta)


## Liefert den aktuellen Wert (0–1).
func get_value() -> float:
	return _value


## Liefert [code]true[/code] ab der Schwelle "niedergehalten".
func is_suppressed() -> bool:
	return _value >= SUPPRESSED


## Liefert [code]true[/code] ab der Schwelle "festgenagelt".
func is_pinned() -> bool:
	return _value >= PINNED


## Setzt den Wert auf 0 (z. B. beim Tod).
func reset() -> void:
	_value = 0.0
