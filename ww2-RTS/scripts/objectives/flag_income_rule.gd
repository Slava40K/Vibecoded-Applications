class_name FlagIncomeRule
extends ScoreIncomeRule
## Grundregel des Ertrags: eine kleine Grundmenge je Sekunde, dazu ein fester
## Betrag je gehaltener Flagge (Entscheidung des Nutzers in
## [code]konzepte/field_hq.md[/code], Abschnitt 3.1). Der Vorsprung spielt
## hier keine Rolle; die Bremse bei großem Vorsprung ergänzt
## [LeadBrakeIncomeRule].

## Grundertrag je Sekunde, auch ohne Flagge.
var base_per_second: float
## Ertrag je Sekunde und gehaltener Flagge.
var per_flag: float


## Erzeugt die Regel mit dem Grundertrag [param base] und dem Ertrag
## [param flag] je Flagge (beides Punkte je Sekunde).
func _init(base: float = 0.5, flag: float = 1.0) -> void:
	base_per_second = base
	per_flag = flag


## Liefert Grundertrag plus Flaggenertrag; [param _lead] bleibt unbeachtet.
func income_per_second(flags_held: int, _lead: float) -> float:
	return base_per_second + flag_income(flags_held)


## Liefert nur den Anteil aus [param flags_held] gehaltenen Flaggen.
func flag_income(flags_held: int) -> float:
	return per_flag * maxi(flags_held, 0)
