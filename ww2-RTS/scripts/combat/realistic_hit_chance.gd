class_name RealisticHitChance
extends HitChanceModel
## Konkretes Trefferchance-Modell nach Distanz, Haltung, Bewegung und Deckung.
##
## Chance = Grundgenauigkeit der Waffe
##        × Distanzfaktor  (siehe [method distance_factor])
##        × Schützenfaktor (Haltung bzw. aufgelegt in Deckung, Bewegung je Waffe,
##                          Verwundung, Niederhalten)
##        × Zielfaktor     (Haltung, Bewegung)
##        × Deckungsfaktor (1 − protection, wenn die Deckung zum Schützen zeigt)

## Genauigkeit des Schützen je Haltung (liegend am ruhigsten).
const SHOOTER_STANCE: Dictionary = { Stance.Id.STAND: 0.8, Stance.Id.CROUCH: 1.0, Stance.Id.PRONE: 1.2 }
## Genauigkeit eines Schützen in Deckung: Er legt die Waffe auf (Fensterbrett,
## Brustwehr, Sandsäcke) und schießt so ruhig wie liegend, auch wenn er dafür
## steht (Fenster, Grabenwand). Ohne das wäre ein Schütze am Fenster schlechter
## als ein Gegner, der offen im Feld liegt.
const SHOOTER_RESTED: float = 1.2
## Größe des Ziels je Haltung (liegend am kleinsten).
const TARGET_STANCE: Dictionary = { Stance.Id.STAND: 1.0, Stance.Id.CROUCH: 0.7, Stance.Id.PRONE: 0.4 }
## Faktor, wenn das Ziel läuft (ein laufender Mensch ist größer, aber schwerer zu treffen).
const TARGET_MOVING: float = 0.9
## Faktor für verwundete Schützen.
const SHOOTER_WOUNDED: float = 0.6
## Größter Abzug durch Niederhalten (bei voller Niederhaltung).
const SUPPRESSION_PENALTY: float = 0.6
## Mindestausrichtung der Deckung zum Schützen, damit sie schützt (Skalarprodukt).
const COVER_MIN_ALIGNMENT: float = 0.3
## Obergrenze der Chance je Schuss.
const MAX_CHANCE: float = 0.95
## Distanzfaktor an der wirksamen Reichweite.
const FACTOR_AT_EFFECTIVE: float = 0.5
## Distanzfaktor an der größten Reichweite.
const FACTOR_AT_MAX: float = 0.04
## Größe eines Panzers als Ziel im Vergleich zu einem stehenden Soldaten
## (die Grundgenauigkeit der Waffen gilt für Menschen). Panzerfaust aus
## nächster Nähe etwa 75 %, an ihrer wirksamen Reichweite (30 m) etwa 38 %.
const TANK_TARGET_SIZE: float = 3.0
## Faktor, wenn der Zielpanzer fährt.
const TANK_MOVING: float = 0.7


## Berechnet die Trefferchance (siehe Klassenbeschreibung).
func chance(shooter: Soldier, target: Soldier) -> float:
	var weapon := shooter.get_weapon()
	var distance := shooter.global_position.distance_to(target.global_position)
	var result := weapon.accuracy * distance_factor(distance, weapon)
	result *= _shooter_factor(shooter)
	result *= _target_factor(target)
	result *= _cover_factor(shooter, target)
	return clampf(result, 0.0, MAX_CHANCE)


## Trefferchance gegen einen Panzer: Grundgenauigkeit × Distanzfaktor ×
## Schützenfaktor × Größe des Panzers ([constant TANK_TARGET_SIZE]), fährt er,
## zusätzlich × [constant TANK_MOVING]. Deckung schützt einen Panzer nicht.
func chance_against_tank(shooter: Soldier, target: Tank) -> float:
	var weapon := shooter.get_weapon()
	var distance := shooter.global_position.distance_to(target.global_position)
	var result := weapon.accuracy * distance_factor(distance, weapon) * TANK_TARGET_SIZE
	result *= _shooter_factor(shooter)
	if target.get_drive().is_moving():
		result *= TANK_MOVING
	return clampf(result, 0.0, MAX_CHANCE)


## Liefert den Distanzfaktor (0–1) für einen Schuss über [param distance]
## Meter mit [param weapon]:
## - bis zur wirksamen Reichweite sanft (quadratisch) von 1 auf
##   [constant FACTOR_AT_EFFECTIVE],
## - danach steil (exponentiell) bis [constant FACTOR_AT_MAX] an der größten
##   Reichweite,
## - darüber 0.
static func distance_factor(distance: float, weapon: WeaponData) -> float:
	var effective := weapon.effective_range
	if distance <= effective:
		var near := distance / effective
		return 1.0 - (1.0 - FACTOR_AT_EFFECTIVE) * near * near
	if distance > weapon.max_range:
		return 0.0
	var t := (distance - effective) / (weapon.max_range - effective)
	return FACTOR_AT_EFFECTIVE * pow(FACTOR_AT_MAX / FACTOR_AT_EFFECTIVE, t)


## Faktor aus Haltung (in Deckung mindestens [constant SHOOTER_RESTED]),
## Bewegung, Verwundung und Niederhaltung des Schützen sowie seiner Ausbildung
## ([member SquadType.accuracy_factor]).
func _shooter_factor(shooter: Soldier) -> float:
	var factor: float = SHOOTER_STANCE[shooter.get_stance()]
	if shooter.get_current_cover():
		factor = maxf(factor, SHOOTER_RESTED)
	if shooter.is_moving():
		factor *= shooter.get_weapon().moving_fire_factor(shooter.is_running())
	if shooter.is_wounded():
		factor *= SHOOTER_WOUNDED
	factor *= 1.0 - SUPPRESSION_PENALTY * shooter.get_suppression()
	var type := shooter.get_squad_type()
	if type:
		factor *= type.accuracy_factor  # Ausbildung (z. B. Elite)
	return factor


## Faktor aus Haltung und Bewegung des Ziels.
func _target_factor(target: Soldier) -> float:
	var factor: float = TARGET_STANCE[target.get_stance()]
	if target.is_moving():
		factor *= TARGET_MOVING
	return factor


## Faktor der Deckung: schützt nur, wenn sie ungefähr zum Schützen zeigt.
func _cover_factor(shooter: Soldier, target: Soldier) -> float:
	var cover := target.get_current_cover()
	if cover == null:
		return 1.0
	var to_shooter := shooter.global_position - target.global_position
	to_shooter.y = 0.0
	if cover.get_facing().dot(to_shooter.normalized()) < COVER_MIN_ALIGNMENT:
		return 1.0
	return 1.0 - cover.protection
