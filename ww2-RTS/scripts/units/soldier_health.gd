class_name SoldierHealth
extends RefCounted
## Gesundheitszustand eines Soldaten: gesund, leicht verwundet, schwer verwundet
## (liegt am Boden und verblutet) oder tot.
##
## Ein Treffer setzt oft außer Gefecht ([constant LETHAL_CHANCE], seit dem
## Balancing vom 19.12.2026 "insgesamt weniger tödlich" 50 % statt 70 %); sonst
## ist der Soldat leicht verwundet (langsamer, ungenauer), und der nächste
## Treffer setzt ihn außer Gefecht. Außer Gefecht heißt: mit
## [constant DOWNED_CHANCE] schwer verwundet, sonst sofort tot. Ein schwer
## Verwundeter verblutet nach [constant BLEED_OUT_TIME] Sekunden, wenn ihn
## niemand versorgt ([method treat]); ein weiterer Treffer tötet ihn.

## Der Soldat wurde leicht verwundet.
signal wounded
## Der Soldat ist gefallen.
signal died

## Mögliche Zustände.
enum Condition {
	HEALTHY,  ## unverletzt
	WOUNDED,  ## leicht verwundet, kämpft weiter
	DOWNED,   ## schwer verwundet: liegt am Boden und verblutet
	DEAD,     ## gefallen
}

## Wahrscheinlichkeit, dass der erste Treffer außer Gefecht setzt.
const LETHAL_CHANCE: float = 0.5
## Wahrscheinlichkeit, dass ein Treffer, der außer Gefecht setzt, nicht sofort
## tötet, sondern schwer verwundet.
const DOWNED_CHANCE: float = 0.33
## So lange (s) lebt ein schwer Verwundeter, bis er verblutet.
const BLEED_OUT_TIME: float = 90.0

## Aktueller Zustand.
var _condition: Condition = Condition.HEALTHY
## Restzeit (s) bis zum Verbluten (nur im Zustand DOWNED von Bedeutung).
var _bleed_left: float = 0.0


## Verarbeitet einen Treffer. [param roll] (0 bis 1) entscheidet, ob er außer
## Gefecht setzt, [param survival_roll] (0 bis 1), ob der Soldat das schwer
## verwundet überlebt. Liefert den neuen Zustand.
func apply_hit(roll: float, survival_roll: float = 1.0) -> Condition:
	match _condition:
		Condition.HEALTHY when roll >= LETHAL_CHANCE:
			_change_to(Condition.WOUNDED)
		Condition.HEALTHY, Condition.WOUNDED:
			_change_to(Condition.DOWNED if survival_roll < DOWNED_CHANCE else Condition.DEAD)
		Condition.DOWNED:
			_change_to(Condition.DEAD)
	return _condition


## Tötet sofort (z. B. Explosion aus nächster Nähe).
func kill() -> void:
	if _condition != Condition.DEAD:
		_change_to(Condition.DEAD)


## Lässt einen schwer Verwundeten [param delta] Sekunden bluten. Liefert
## [code]true[/code], wenn er dabei verblutet.
func bleed(delta: float) -> bool:
	if _condition != Condition.DOWNED:
		return false
	_bleed_left = maxf(_bleed_left - delta, 0.0)
	if _bleed_left > 0.0:
		return false
	_change_to(Condition.DEAD)
	return true


## Versorgt einen schwer Verwundeten: Er ist danach nur noch leicht verwundet.
## Liefert [code]false[/code] (und tut nichts) in jedem anderen Zustand.
func treat() -> bool:
	if _condition != Condition.DOWNED:
		return false
	_change_to(Condition.WOUNDED)
	return true


## Liefert den aktuellen Zustand.
func get_condition() -> Condition:
	return _condition


## Liefert die Restzeit (s) bis zum Verbluten, 0 außer bei schwer Verwundeten.
func get_bleed_time_left() -> float:
	return _bleed_left if is_downed() else 0.0


## Liefert [code]true[/code], solange der Soldat lebt und einsatzfähig ist
## (gesund oder leicht verwundet).
func is_alive() -> bool:
	return _condition == Condition.HEALTHY or _condition == Condition.WOUNDED


## Liefert [code]true[/code], wenn der Soldat leicht verwundet ist.
func is_wounded() -> bool:
	return _condition == Condition.WOUNDED


## Liefert [code]true[/code], wenn der Soldat schwer verwundet am Boden liegt.
func is_downed() -> bool:
	return _condition == Condition.DOWNED


## Liefert [code]true[/code], wenn der Soldat gefallen ist.
func is_dead() -> bool:
	return _condition == Condition.DEAD


## Setzt den Zustand und sendet das passende Signal.
func _change_to(next: Condition) -> void:
	_condition = next
	match next:
		Condition.WOUNDED:
			wounded.emit()
		Condition.DOWNED:
			_bleed_left = BLEED_OUT_TIME
		Condition.DEAD:
			died.emit()
