class_name AtGunCrew
extends RefCounted
## Bedienung einer Panzerabwehrkanone ([AntiTankGun]).
##
## Das Geschütz hat keine eigenen Soldaten. Bedient wird es von lebenden
## Soldaten der eigenen Partei, die höchstens [constant RADIUS] Meter neben
## ihm stehen (am Feldquartier die Besatzung auf den Plätzen hinter dem
## Schild). Ohne Bedienung schweigt das Geschütz; rückt ein eigener Trupp
## nach, feuert es wieder. Mit nur einem Mann dauert das Laden länger
## ([method reload_factor]).
##
## So lässt sich das Geschütz mit denselben Mitteln ausschalten wie jede
## Stellung: Bedienung niederkämpfen (Gewehre, MG, Handgranaten,
## Sprenggranaten der Panzer).

## Höchster Abstand eines Soldaten zum Geschütz, um es zu bedienen (m).
const RADIUS: float = 4.0
## Volle Bedienung: so viele Mann laden ohne Verzögerung.
const FULL_STRENGTH: int = 2
## Faktor auf die Ladezeit mit nur einem Mann.
const SHORT_HANDED_RELOAD: float = 1.6
## Abstand der Prüfungen in Sekunden.
const CHECK_INTERVAL: float = 0.5

## Das bediente Geschütz.
var _gun: AntiTankGun
## Zahl der Soldaten am Geschütz bei der letzten Prüfung.
var _strength: int = 0
## Restzeit bis zur nächsten Prüfung (s).
var _check_left: float = 0.0


## Erzeugt die Bedienung für [param gun].
func _init(gun: AntiTankGun) -> void:
	_gun = gun


## Lässt die Zeit um [param delta] Sekunden fortschreiten und zählt die
## Bedienung neu, wenn es wieder so weit ist. Liefert [code]true[/code], wenn
## sich dabei geändert hat, ob das Geschütz bedient ist.
func update(delta: float) -> bool:
	_check_left -= delta
	if _check_left > 0.0:
		return false
	return refresh()


## Zählt die Bedienung sofort neu (z. B. direkt nach dem Aufstellen). Liefert
## [code]true[/code], wenn sich geändert hat, ob das Geschütz bedient ist.
func refresh() -> bool:
	_check_left = CHECK_INTERVAL
	var was_manned := is_manned()
	_strength = members().size()
	return was_manned != is_manned()


## Liefert die Soldaten, die das Geschütz gerade bedienen.
func members() -> Array[Soldier]:
	var result: Array[Soldier] = []
	if not _gun.is_inside_tree():
		return result
	var origin := _gun.global_position
	for squad in SquadRegistry.get_squads_of(_gun.get_faction()):
		for soldier in squad.alive_soldiers():
			if soldier.global_position.distance_to(origin) <= RADIUS:
				result.append(soldier)
	return result


## Liefert die Zahl der Soldaten am Geschütz (Stand der letzten Prüfung).
func get_strength() -> int:
	return _strength


## Liefert [code]true[/code], wenn mindestens ein Soldat das Geschütz bedient.
func is_manned() -> bool:
	return _strength > 0


## Liefert den Faktor auf die Ladezeit: 1 mit voller Bedienung,
## [constant SHORT_HANDED_RELOAD] mit nur einem Mann.
func reload_factor() -> float:
	return 1.0 if _strength >= FULL_STRENGTH else SHORT_HANDED_RELOAD
