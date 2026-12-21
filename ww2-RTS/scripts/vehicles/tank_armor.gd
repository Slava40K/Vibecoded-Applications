class_name TankArmor
extends Object
## Panzerung: von welcher Seite eine Granate trifft und ob sie durchschlägt.
##
## Vereinfachtes Modell: Die Wanne hat drei Seiten (Bug, Flanke, Heck) mit je
## einer wirksamen Dicke in Millimetern, in der die Neigung der Platten schon
## eingerechnet ist ([TankSpec]). Der Turm zählt wie die Wanne. Ob eine Granate
## durchschlägt, hängt vom Verhältnis Durchschlag zu Dicke ab: Bei gleichem
## Wert liegt die Chance bei der Hälfte, ab [constant SURE_RATIO] ist der
## Durchschlag fast sicher, unter [constant HOPELESS_RATIO] prallt fast alles ab.
##
## Die Klasse wird nie instanziiert; sie dient nur als Namensraum.

## Seite des Panzers, auf die eine Granate trifft.
enum Facing {
	FRONT,  ## Bug: im Winkel bis 45° zur Fahrtrichtung
	SIDE,   ## Flanke
	REAR,   ## Heck
}

## Verhältnis Durchschlag zu Panzerung, unter dem fast nichts durchgeht.
const HOPELESS_RATIO: float = 0.75
## Verhältnis, ab dem fast alles durchgeht.
const SURE_RATIO: float = 1.25
## Kleinste und größte Durchschlagschance (ein Glückstreffer bleibt möglich,
## ein Abpraller auch).
const MIN_CHANCE: float = 0.03
const MAX_CHANCE: float = 0.97
## Kosinus des halben Winkels von Bug und Heck (45°).
const FACING_LIMIT: float = 0.7071


## Liefert die Seite eines Panzers mit der Ausrichtung [param hull_basis], auf
## die ein Geschoss mit der Flugrichtung [param shot_direction] trifft.
static func facing_of(hull_basis: Basis, shot_direction: Vector3) -> Facing:
	var forward := -hull_basis.z
	forward.y = 0.0
	var incoming := -shot_direction
	incoming.y = 0.0
	if forward.length_squared() < 0.0001 or incoming.length_squared() < 0.0001:
		return Facing.SIDE  # senkrecht von oben: wie die dünnere Flanke
	var alignment := forward.normalized().dot(incoming.normalized())
	if alignment >= FACING_LIMIT:
		return Facing.FRONT
	if alignment <= -FACING_LIMIT:
		return Facing.REAR
	return Facing.SIDE


## Liefert die Chance (0–1), dass ein Geschoss mit [param penetration]
## Millimetern Durchschlag eine Panzerung von [param thickness] Millimetern
## durchschlägt.
static func penetration_chance(penetration: float, thickness: float) -> float:
	if thickness <= 0.0:
		return MAX_CHANCE
	var ratio := penetration / thickness
	var chance := (ratio - HOPELESS_RATIO) / (SURE_RATIO - HOPELESS_RATIO)
	return clampf(chance, MIN_CHANCE, MAX_CHANCE)


## Liefert einen lesbaren deutschen Namen der Seite [param facing].
static func display_name(facing: Facing) -> String:
	match facing:
		Facing.FRONT:
			return "Bug"
		Facing.REAR:
			return "Heck"
	return "Flanke"
