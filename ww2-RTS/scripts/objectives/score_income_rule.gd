@abstract
class_name ScoreIncomeRule
extends RefCounted
## Regel, nach der eine Seite Punkte verdient (Entwurfsmuster [b]Strategy[/b]).
##
## Es gibt nur einen Punktestand je Seite: die Punkte, mit denen Trupps und
## Panzer angefordert werden ([ReinforcementManager]). Siegpunkte gibt es seit
## dem Feldquartier nicht mehr (Entscheidung des Nutzers, 22.12.2026). Wie
## viele Punkte eine Seite je Sekunde bekommt, entscheidet diese Regel; der
## [ReinforcementManager] kennt nur die Schnittstelle und lässt sich so mit
## einer anderen Regel bestücken (z. B. ohne Ertrag auf der Testmap).

## Liefert den Ertrag in Punkten je Sekunde für eine Seite, die
## [param flags_held] Flaggen hält und seit Rundenbeginn [param lead] Punkte
## mehr verdient hat als die Gegenseite (negativ = Rückstand).
@abstract func income_per_second(flags_held: int, lead: float) -> float
