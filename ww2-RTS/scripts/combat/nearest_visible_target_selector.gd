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
##
## Panzerabwehrschützen ([member WeaponData.is_anti_tank]) suchen zusätzlich
## feindliche Panzer ([method select_tank]): Panzer sind groß und laut und
## werden bis [constant TANK_SIGHT_RANGE] ohne Lagebild bemerkt, wenn die
## Sichtlinie frei ist. Ein befohlener Zielpanzer geht vor.

## Höchstzahl Sichtlinienprüfungen je Auswahl (die nächsten Kandidaten zuerst).
const MAX_LOS_CHECKS: int = 6

## Entfernung (m), bis zu der ein Soldat feindliche Panzer bemerkt
## (so weit, wie Panzer einander kennen).
const TANK_SIGHT_RANGE: float = TankSpec.ENGAGEMENT_RANGE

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


## Wählt den Zielpanzer eines Panzerabwehrschützen (siehe Klassenbeschreibung).
func select_tank(shooter: Soldier, focus: Tank) -> Tank:
	var weapon := shooter.get_weapon()
	if not weapon.is_anti_tank or not shooter.is_inside_tree():
		return null
	var reach := minf(weapon.moving_range if shooter.is_moving() else weapon.max_range, TANK_SIGHT_RANGE)
	var origin := shooter.global_position
	if is_instance_valid(focus) and _is_enemy_tank(shooter, focus) \
			and origin.distance_to(focus.global_position) <= reach and _can_see_tank(shooter, focus):
		return focus
	var in_range: Array[Tank] = []
	for node in shooter.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and _is_enemy_tank(shooter, tank) and origin.distance_to(tank.global_position) <= reach:
			in_range.append(tank)
	in_range.sort_custom(func(a: Tank, b: Tank) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	for tank in in_range.slice(0, MAX_LOS_CHECKS):
		if _can_see_tank(shooter, tank):
			return tank
	return null


## Liefert [code]true[/code], wenn [param tank] ein fahrbereiter Panzer der
## Gegenseite von [param shooter] ist.
static func _is_enemy_tank(shooter: Soldier, tank: Tank) -> bool:
	return tank.is_alive() and tank.get_faction() != shooter.get_faction()


## Liefert [code]true[/code], wenn [param shooter] freie Sicht auf [param tank]
## hat. Bäume und Zäune verdecken einen Panzer nicht ganz (wie bei
## [method Tank.has_line_of_fire]); ob sie das Geschoss abfangen, würfelt der
## Schuss. Rauch nimmt die Sicht.
func _can_see_tank(shooter: Soldier, tank: Tank) -> bool:
	if LineOfSight.is_smoke_between(LineOfSight.eye_of(shooter), tank.get_aim_point()):
		return false
	var hit := _los.trace_between(LineOfSight.eye_of(shooter), tank.get_aim_point(),
			LineOfSight.peek_radius_of(shooter), tank.get_bounding_radius())
	return not hit.is_hit or hit.collider is Destructible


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
