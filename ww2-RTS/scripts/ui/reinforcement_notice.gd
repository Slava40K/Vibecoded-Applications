class_name ReinforcementNotice
extends NoticeLabel
## Kurze Meldung oben in der Mitte (unter der Flaggenanzeige), wenn eine
## angeforderte Verstärkung des Spielers eingetroffen ist, z. B.
## "Verstärkung bereit: 2. Sturmtrupp" oder "Verstärkung bereit: Panzer IV".
## Anzeige, Dauer und Ausblenden kommen aus der Basisklasse [NoticeLabel].
##
## Entwurfsmuster: Ansicht im [b]Observer[/b]-Muster. Hört nur auf
## [signal GameEvents.reinforcement_arrived] und
## [signal GameEvents.tank_reinforcement_arrived] (die Starttrupps melden
## diese Signale nicht und erzeugen daher keine Meldung).

## Abstand zur oberen Bildkante in Pixeln (unter der [ObjectiveHud]).
const TOP_MARGIN: float = 150.0
## Schriftfarbe.
const COLOR: Color = Color(1.0, 0.92, 0.55)

## Partei des Spielers (nur deren Verstärkungen werden gemeldet).
var _faction: Faction.Id


## Erzeugt die Meldung für die Partei [param faction].
func _init(faction: Faction.Id) -> void:
	_faction = faction
	name = "ReinforcementNotice"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin = TOP_MARGIN
	text_color = COLOR


## Lage und Schrift (Basisklasse), dann die Signale.
func _ready() -> void:
	super._ready()
	GameEvents.reinforcement_arrived.connect(_on_squad_arrived)
	GameEvents.tank_reinforcement_arrived.connect(_on_tank_arrived)


## Ein angeforderter Trupp ist eingetroffen.
func _on_squad_arrived(squad: Squad, _position: Vector3) -> void:
	if is_instance_valid(squad) and squad.get_faction() == _faction:
		show_message("Verstärkung bereit: %s" % squad.get_display_name())


## Ein angeforderter Panzer ist eingetroffen.
func _on_tank_arrived(tank: Tank, _position: Vector3) -> void:
	if is_instance_valid(tank) and tank.get_faction() == _faction:
		show_message("Verstärkung bereit: %s" % tank_name(tank.kind))


## Liefert den Kurznamen des Panzertyps [param kind] (z. B. "Panzer IV"),
## ohne Eintrag im Katalog "Panzer".
static func tank_name(kind: TankBlueprint.Kind) -> String:
	for type in TankTypes.all():
		if type.kind == kind:
			return type.short_name
	return "Panzer"
