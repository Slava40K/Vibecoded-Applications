class_name ArmorFirstTargetSelector
extends AtGunTargetSelector
## Zielwahl einer Panzerabwehrkanone: [b]Panzer zuerst[/b], sonst Infanterie
## (Vorgabe des Nutzers vom 22.12.2026).
##
## 1. Gibt es einen gegnerischen Panzer, den das Geschütz bekämpfen kann
##    (in Reichweite, im Richtbereich, freie Schussbahn), nimmt es den
##    nächsten.
## 2. Nur wenn kein Panzer bekämpfbar ist, nimmt es den nächsten bekannten
##    gegnerischen Soldaten.
##
## Gegnerische Panzer in Kampfentfernung gelten wie bei den Panzern als
## bekannt (groß, laut, nicht zu verstecken). Soldaten kennt das Geschütz
## nur, wenn ein Trupp der eigenen Partei sie gerade sieht
## ([method Squad.get_knowledge]); die Bedienung gehört selbst zu einem Trupp.

## Höchstens so viele Kandidaten je Art werden auf freie Schussbahn geprüft
## (die nächsten zuerst), damit die Zielsuche billig bleibt.
const MAX_CHECKS: int = 6


## Liefert den nächsten bekämpfbaren Panzer, sonst den nächsten bekämpfbaren
## Soldaten, sonst [code]null[/code].
func select(gun: AntiTankGun) -> Node3D:
	var tank := _nearest_engageable(gun, enemy_tanks(gun))
	if tank:
		return tank
	return _nearest_engageable(gun, known_soldiers(gun))


## Liefert alle fahrbereiten gegnerischen Panzer in Reichweite von [param gun].
static func enemy_tanks(gun: AntiTankGun) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not gun.is_inside_tree():
		return result
	var origin := gun.global_position
	for node in gun.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank == null or not tank.is_alive() or tank.get_faction() == gun.get_faction():
			continue
		if origin.distance_to(tank.global_position) <= gun.get_reach():
			result.append(tank)
	return result


## Liefert alle lebenden gegnerischen Soldaten, die ein Trupp der Partei von
## [param gun] gerade sieht (jeden nur einmal).
static func known_soldiers(gun: AntiTankGun) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var now := VisionService.now()
	for squad in SquadRegistry.get_squads_of(gun.get_faction()):
		for soldier in squad.get_knowledge().current_contacts(now):
			if not result.has(soldier):
				result.append(soldier)
	return result


## Liefert aus [param candidates] das nächste Ziel, das [param gun] jetzt
## bekämpfen kann, oder [code]null[/code].
func _nearest_engageable(gun: AntiTankGun, candidates: Array[Node3D]) -> Node3D:
	var origin := gun.global_position
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	var checks := 0
	for candidate in candidates:
		if checks >= MAX_CHECKS:
			break
		checks += 1
		if gun.can_engage(candidate):
			return candidate
	return null
