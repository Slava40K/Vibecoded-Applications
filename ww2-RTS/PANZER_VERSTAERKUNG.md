# Panzer als Verstärkung (21.12.2026)

Diese Notiz ist für den anderen Rechner und für die anderen Agenten gedacht. Sie beschreibt, wie Panzer auf die Testkarte kommen. Modelle, Schießen und Fahren stehen in `PANZER_MODELLE.md`, `PANZER_KAMPF.md` und `PANZER_FAHREN.md`.

**Auftrag des Nutzers:** „Implementiere nun die neuen Panzer als Verstärkung die man sich holen kann. Verdopple die nötige Punktzahl zum Gewinnen."

**Gewählte Lesart:** Panzer werden wie Trupps im Verstärkungsmenü oben rechts angefordert, mit Nachschubpunkten bezahlt und treffen am eigenen Kartenrand ein. Jede Seite bekommt die Panzer ihrer Partei. Die Gegner-KI kauft und führt ebenfalls Panzer, damit das Spiel ausgeglichen bleibt. Der Sieg braucht 1000 statt 500 Siegpunkte.

## Was es gibt

| Panzer | Partei | Kennung | Kosten |
|---|---|---|---|
| Panzer III Ausf. L | deutsch | `panzer3` | 320 |
| T-34/76 | sowjetisch | `t34` | 360 |
| Panzer IV Ausf. G | deutsch | `panzer4` | 400 |

- Ein Panzer trifft **25 s** nach der Anforderung am Verstärkungspunkt ein (Trupps: 15 s). Stehen dort Soldaten näher als 9 m oder ein Panzer oder Wrack näher als 12 m, rückt er in Schritten von 14 m nach hinten.
- Höchstens **3 Panzer** je Seite (fahrbereite und angeforderte). Sie zählen nicht zu den 6 Trupps. Ein Wrack gibt seinen Platz frei.
- Kosten sind eine erste Schätzung für das Balancing (Konzept Strategiekarte: „Panzer (später) 400"). Werte stehen in `scripts/data/tank_types.gd`, Höchstzahl und Lieferzeit als Exporte `max_tanks` und `tank_delivery_time` am `ReinforcementManager`.
- **Spieler:** Der Panzer gehört dem Spieler, die Steuerung (`TankController`) entsteht mit dem ersten eigenen Panzer von selbst: Linksklick oder Rahmen wählen, Rechtsklick fahren oder Gegner angreifen, H Feuer halten.
- **Gegner-KI:** Der Kaufplan des `EnemyCommander` enthält zwei Panzer (nach MG und nach dem dritten Schützentrupp). Jeder KI-Panzer hat eine `TankAI`: Sie fährt bis 30 m vor die nächste Flagge, die nicht sicher in KI-Hand ist, und bleibt dort stehen. Geschossen wird von selbst (feindliche Panzer zuerst).
- **Rundenende:** Eine Seite mit fahrbereitem Panzer ist nicht ausgeschaltet, auch wenn alle Soldaten gefallen sind. Ein angeforderter Panzer zählt als Aussicht auf Verstärkung.
- **Siegpunkte** (seit 22.12.2026 überholt: Die Siegpunkte sind entfernt, die Runde entscheidet das Feldquartier, siehe `konzepte/field_hq.md`)**:** 1000 statt 500 (`ConquestRules.score_to_win`, `GameSetup.score_to_win`). Mit einer Flagge dauert das knapp 17 Minuten, mit allen dreien gut 5½ Minuten. Anzeige oben in der Mitte und Hilfe (F1) nennen den neuen Wert.
- **Nebel des Krieges:** `GameSetup` benutzt jetzt `TankFogOfWar`, damit eigene Panzer Gegner aufdecken.

## Wie es gebaut ist

| Datei | Aufgabe | Muster |
|---|---|---|
| `scripts/data/tank_type.gd`, `tank_types.gd` | Katalog der Panzer je Partei mit Kosten und Beschreibung; Partei und Name aus `TankBlueprint` | Flyweight |
| `scripts/objectives/reinforcement_manager.gd` | `check_request`/`request` nehmen jetzt Trupp- oder Panzerkennungen; neu `spawn_tank_now`, `tank_count`, `pending_tank_count`, `alive_tanks`, `cost_of`, Signal `tank_arrived(tank)`, Gründe `TANK_LIMIT` und `UNKNOWN_TYPE` | Observer |
| `scripts/ai/tank_ai.gd` | Führung eines KI-Panzers | Mediator-Teilnehmer wie `SquadAI` |
| `scripts/ai/enemy_commander.gd` | kauft Panzer (`TANK_ENTRY` im Plan), übernimmt sie, `tank_objective_for` | |
| `scripts/objectives/conquest_rules.gd` | 1000 Punkte, fahrbereite Panzer zählen beim Ausschalten | |
| `scripts/ui/reinforcement_panel.gd` | Abschnitt „Panzer" im Verstärkungsmenü mit Zahl, Knöpfen und Tooltip (Kanone, Reichweite, MGs, Panzerung, Lieferzeit) | |
| `scripts/ui/help_panel.gd`, `README.md` | Texte | |

**Schnittstelle für Audio:** Angefordert und abgelehnt melden Panzer dieselben Signale wie Trupps (`reinforcement_requested`, `reinforcement_denied`) mit der Panzerkennung. Neu ist `GameEvents.tank_reinforcement_arrived(tank: Tank, position: Vector3)`; `reinforcement_arrived` bleibt den Trupps vorbehalten, weil es einen `Squad` erwartet. Audio-Design kann dort Motorklang oder Funkspruch anhängen.

## Tests

- `tests/integration/test_tank_reinforcement.gd` (22): Katalog, Anfordern, Höchstzahl, Eintreffen, Steuerung des Spielers, KI-Kauf und KI-Fahrt, Rundenende mit Panzer, Verstärkungsmenü, 1000 Siegpunkte.
- `tests/system/test_tank_reinforcement_map.gd` (3): auf der echten Karte Verstärkungsmenü, Panzer des Spielers und der KI.
- Angepasst auf 1000 Punkte: `test_conquest.gd`, `test_help_text.gd`, `test_conquest_map.gd`.

## Offen

- Panzer haben jetzt eigene Zeichen (`assets/ui/icons/tank_<typ>_friendly.png` / `_hostile.png`, erzeugt von `tools/icon_gen/make_icons.py`): Jeder eigene Panzer steht mit Zeichen und Kurznamen in der Truppleiste unten links (unter den Trupps, Klick wählt ihn, `TankButton`), und die Befehlsleiste zeigt Zeichen und Namen der ausgewählten Trupps und Panzer. Die Knöpfe der Befehlsleiste befehligen aber weiterhin nur Trupps; Panzer haben keine Zifferntaste.
- Die KI-Panzer greifen nicht gezielt an und ziehen sich nicht zurück; sie halten vor der Flagge und schießen auf alles in Reichweite.
- Infanterie kann Panzern noch nichts anhaben, auch Panzerfaust und PTRD-41 nicht (der Anschluss `Tank.receive_shell` ist da, siehe `PANZER_KAMPF.md`). Panzer bekämpfen sich bisher nur gegenseitig.
- Kein eigener Klang beim Eintreffen eines Panzers.
- Das Plugin „ponytail" ist auf diesem Konto weiterhin nicht verfügbar.
