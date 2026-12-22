class_name HQNotice
extends NoticeLabel
## Meldungen zu den Feldquartieren aus Sicht des Spielers
## ([code]konzepte/field_hq.md[/code], Abschnitt 4.4): "Unser Feldquartier
## wird angegriffen!" sobald der Gegner mit der Einnahme beginnt, dringlicher
## bei 50 % und 75 %, und entsprechend "Wir nehmen das feindliche
## Feldquartier ein." für den eigenen Angriff. Steht unter den Meldungen der
## Verstärkung ([ReinforcementNotice]).
##
## Entwurfsmuster: Ansicht im [b]Observer[/b]-Muster. Hört nur auf
## [signal GameEvents.hq_attacked] und [signal GameEvents.hq_alert].

## Abstand zur oberen Bildkante in Pixeln (unter der [ReinforcementNotice]).
const TOP_MARGIN: float = 250.0
## Schriftfarbe (Warnrot, damit sie sich von der Verstärkung abhebt).
const COLOR: Color = Color(1.0, 0.55, 0.45)

## Partei des Spielers.
var _faction: Faction.Id


## Erzeugt die Meldungen aus Sicht der Partei [param faction].
func _init(faction: Faction.Id) -> void:
	_faction = faction
	name = "HQNotice"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin = TOP_MARGIN
	text_color = COLOR


## Lage und Schrift (Basisklasse), dann die Signale.
func _ready() -> void:
	super._ready()
	GameEvents.hq_attacked.connect(_on_hq_attacked)
	GameEvents.hq_alert.connect(_on_hq_alert)


## Liefert die Meldung zum Beginn der Einnahme des Feldquartiers von
## [param hq_faction] aus Sicht von [param player_faction].
static func attack_text(hq_faction: int, player_faction: Faction.Id) -> String:
	if hq_faction == player_faction:
		return "Unser Feldquartier wird angegriffen!"
	return "Wir nehmen das feindliche Feldquartier ein."


## Liefert die dringlichere Meldung, wenn die Einnahme des Feldquartiers von
## [param hq_faction] den Stand [param progress] (0 … 1) erreicht hat.
static func alert_text(hq_faction: int, progress: float, player_faction: Faction.Id) -> String:
	var percent := int(round(progress * 100.0))
	if hq_faction == player_faction:
		return "Unser Feldquartier ist zu %d %% eingenommen!" % percent
	return "Feindliches Feldquartier zu %d %% eingenommen." % percent


## Die Einnahme eines Feldquartiers hat begonnen.
func _on_hq_attacked(hq_faction: int) -> void:
	show_message(attack_text(hq_faction, _faction))


## Die Einnahme eines Feldquartiers hat eine Warnstufe erreicht.
func _on_hq_alert(hq_faction: int, progress: float) -> void:
	show_message(alert_text(hq_faction, progress, _faction))
