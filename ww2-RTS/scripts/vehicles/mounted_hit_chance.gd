class_name MountedHitChance
extends RefCounted
## Trefferchance eines fest eingebauten Maschinengewehrs (Panzer-MG) gegen
## einen Soldaten.
##
## Gleiche Rechnung wie [RealisticHitChance] für die MGs der Trupps, nur ohne
## einen Soldaten als Schützen:
## Chance = Grundgenauigkeit der Waffe
##        × Distanzfaktor  ([method RealisticHitChance.distance_factor])
##        × Lafette        ([constant MOUNT_STABILITY])
##        × Zielfaktor     (Haltung, Bewegung)
##        × Deckungsfaktor (1 − protection, wenn die Deckung zum Schützen zeigt)
## Verwundung und Niederhaltung entfallen: Die Besatzung sitzt hinter Panzerung.

## Ruhe der Waffe in der Blende: wie ein liegender MG-Schütze mit Zweibein
## ([constant RealisticHitChance.SHOOTER_STANCE] für liegend).
const MOUNT_STABILITY: float = 1.2


## Liefert die Wahrscheinlichkeit (0–1), dass ein Schuss mit [param weapon]
## von [param from] aus den Soldaten [param target] trifft.
func chance(weapon: WeaponData, from: Vector3, target: Soldier) -> float:
	var distance := from.distance_to(target.global_position)
	var result := weapon.accuracy * RealisticHitChance.distance_factor(distance, weapon)
	result *= MOUNT_STABILITY
	result *= target_factor(target)
	result *= cover_factor(from, target)
	return clampf(result, 0.0, RealisticHitChance.MAX_CHANCE)


## Faktor aus Haltung und Bewegung des Ziels (Werte von [RealisticHitChance]).
static func target_factor(target: Soldier) -> float:
	var factor: float = RealisticHitChance.TARGET_STANCE[target.get_stance()]
	if target.is_moving():
		factor *= RealisticHitChance.TARGET_MOVING
	return factor


## Faktor der Deckung: schützt nur, wenn sie ungefähr zum Schützen bei
## [param from] zeigt.
static func cover_factor(from: Vector3, target: Soldier) -> float:
	var cover := target.get_current_cover()
	if cover == null:
		return 1.0
	var to_shooter := from - target.global_position
	to_shooter.y = 0.0
	if cover.get_facing().dot(to_shooter.normalized()) < RealisticHitChance.COVER_MIN_ALIGNMENT:
		return 1.0
	return 1.0 - cover.protection
