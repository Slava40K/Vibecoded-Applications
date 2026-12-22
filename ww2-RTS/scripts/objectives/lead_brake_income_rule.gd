class_name LeadBrakeIncomeRule
extends FlagIncomeRule
## Ertragsregel mit Ausgleich bei großem Vorsprung
## ([code]konzepte/field_hq.md[/code], Abschnitt 6).
##
## Wer alle Flaggen hält, verdient mehr, kauft mehr Verstärkung und hält die
## Flaggen dadurch noch leichter. Damit die Gegenseite aufholen kann, bremst
## diese Regel den [b]Flaggenertrag[/b] der führenden Seite:
## - Maßgeblich ist der Vorsprung an insgesamt verdienten Punkten.
## - Bis [member brake_start] Punkte Vorsprung gibt es keine Bremse.
## - Darüber sinkt der Flaggenertrag stufenlos bis auf [member min_factor]
##   bei [member brake_full] Punkten Vorsprung, weiter nicht.
## - Der Grundertrag wird nie gebremst, und wer zurückliegt, bekommt keinen
##   Bonus (Zurückfallen soll kein Vorteil sein).
##
## Die Werte sind Platzhalter für das Balancing nach den ersten Testrunden.
## Ganz abschalten: [member min_factor] auf 1 setzen oder eine [FlagIncomeRule]
## verwenden.

## Vorsprung (Punkte), ab dem die Bremse einsetzt.
var brake_start: float = 150.0
## Vorsprung (Punkte), ab dem die Bremse voll wirkt.
var brake_full: float = 400.0
## Kleinster Anteil des Flaggenertrags (bei voller Bremse).
var min_factor: float = 0.5


## Liefert den Grundertrag plus den nach [param lead] gebremsten Flaggenertrag.
func income_per_second(flags_held: int, lead: float) -> float:
	return base_per_second + flag_income(flags_held) * brake_factor(lead)


## Liefert den Anteil des Flaggenertrags (1 = ungebremst bis
## [member min_factor]) bei [param lead] Punkten Vorsprung.
func brake_factor(lead: float) -> float:
	if lead <= brake_start or brake_full <= brake_start:
		return 1.0
	var share := clampf((lead - brake_start) / (brake_full - brake_start), 0.0, 1.0)
	return lerpf(1.0, min_factor, share)
