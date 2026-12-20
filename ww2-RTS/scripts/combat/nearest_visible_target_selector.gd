class_name NearestVisibleTargetSelector
extends TargetSelector
## Wählt den nächsten entdeckten Gegner, auf den der Schütze freie Sicht hat
## und der innerhalb der größten Reichweite seiner Waffe ist (jenseits der
## wirksamen Reichweite trifft er nur selten, siehe
## [method RealisticHitChance.distance_factor]).
##
## Seit dem Sichtsystem kommen nur Gegner in Frage, die der eigene Trupp
## gerade sieht ([SquadKnowledge], gefüllt vom [VisionSystem]). Wer das sind,
## entscheiden Sichtweite, Haltung, Deckung, Bewuchs und Mündungsfeuer
## ([VisionConfig]). Weil der Trupp sein Wissen teilt, prüft die Auswahl noch
## eine eigene Sichtlinie des Schützen. Ist ein Zieltrupp befohlen
## ([param focus]) und davon jemand entdeckt, wird dieser bevorzugt.

## Höchstzahl Sichtlinienprüfungen je Auswahl (die nächsten Kandidaten zuerst).
const MAX_LOS_CHECKS: int = 6

## Sichtlinien-Dienst.
var _los: LineOfSight


## Erzeugt die Strategie mit dem Sichtlinien-Dienst [param los].
func _init(los: LineOfSight) -> void:
	_los = los


## Wählt das Ziel (siehe Klassenbeschreibung).
func select(shooter: Soldier, focus: Squad) -> Soldier:
	var squad := shooter.get_squad()
	if squad == null:
		return null
	var known := squad.get_knowledge().current_contacts(VisionService.now())
	if focus and is_instance_valid(focus) and focus.get_faction() != shooter.get_faction():
		var focused := _nearest_visible(shooter, known.filter(
				func(enemy: Soldier) -> bool: return enemy.get_squad() == focus))
		if focused:
			return focused
	return _nearest_visible(shooter, known)


## Liefert den nächsten Soldaten aus [param candidates] in Waffenreichweite
## (in Bewegung nur bis [member WeaponData.moving_range]),
## zu dem der Schütze eine Sichtlinie hat.
func _nearest_visible(shooter: Soldier, candidates: Array) -> Soldier:
	var origin := shooter.global_position
	var weapon := shooter.get_weapon()
	var reach := weapon.moving_range if shooter.is_moving() else weapon.max_range
	var in_range: Array[Soldier] = []
	for target: Soldier in candidates:
		if target.get_faction() == shooter.get_faction() or not target.is_alive():
			continue  # nie auf Kameraden oder Gefallene
		if origin.distance_to(target.global_position) <= reach:
			in_range.append(target)
	in_range.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))

	for target: Soldier in in_range.slice(0, MAX_LOS_CHECKS):
		if _los.can_see(shooter, target):
			return target
	return null
