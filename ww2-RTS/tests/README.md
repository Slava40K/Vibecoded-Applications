# Tests (Agent „Testing/QA“)

Automatische Tests für die Spiellogik. Eigener kleiner Test-Runner in GDScript (xUnit-Stil), keine Plugins nötig.

## Starten

**Im Editor:** Szene `tests/run_tests.tscn` öffnen und **F6** (Aktuelle Szene starten). Das Ergebnis steht im Ausgabe-Fenster.

**Ohne Editor (Windows, Eingabeaufforderung im Projektordner):**
```
"C:\Pfad\zu\Godot_v4.8-stable_win64_console.exe" --headless --fixed-fps 60 --path . res://tests/run_tests.tscn
```
Rückgabewert 0 = alles grün, 1 = mindestens ein Test rot.

Optionen hinter `--`:
- `--level=unit` oder `--level=unit,integration` (Standard: alle drei Ebenen)
- `--filter=test_squad` nur Suiten oder Tests, deren Name den Text enthält
- `--report=user://qa_report.xml` JUnit-Bericht (Standard)
- `--verbose` auch bestandene Tests anzeigen

Laufzeit: ca. 10 s für Unit + Integration, ca. 45 s mit Systemtests.

## Aufbau (Testpyramide)

| Ordner | Was | Welt |
|---|---|---|
| `unit/` | jede Klasse einzeln, Zufall mit festem Seed, Attrappen statt Trupps | keine oder leerer Knoten |
| `integration/` | Zusammenspiel mehrerer Klassen (Sichtlinie, Schüsse, Zielwahl, Tod, Deckung, Befehle) | `framework/sandbox.gd`: ebener Boden 400 × 400 m, einfaches Navigationsnetz |
| `system/` | echte Karte `test_map.tscn`: Kartenaufbau, Steuerung per Eingabe-Ereignis, 3-Minuten-Gefecht mit Invarianten | echte Karte |

`perf/`: Messlauf für die Leistung (`perf_bench.tscn`, Anleitung in `perf/README.md`). Er gehört nicht zu den Tests und läuft nicht mit `run_tests.tscn`.

`framework/`: `test_case.gd` (Basisklasse mit Zusicherungen, Signal-Beobachtung, Warten), `test_runner.gd`, `qa_error_logger.gd` (jeder Engine-/Skriptfehler während eines Tests zählt als Fehlschlag), `sandbox.gd`, `integration_case.gd`, `map_case.gd`.

## Neue Tests schreiben

Datei `test_<thema>.gd` in den passenden Ordner legen:
```gdscript
extends "res://tests/framework/test_case.gd"   # bzw. integration_case.gd / map_case.gd

func test_etwas() -> void:
	var h := SoldierHealth.new()
	assert_eq(h.apply_hit(0.0), SoldierHealth.Condition.DEAD, "Wurf 0 tötet")
	await wait_seconds(1.0)   # Tests dürfen warten
```
Zusicherungen: `assert_true/false`, `assert_eq/ne`, `assert_almost`, `assert_between`, `assert_null/not_null`, `assert_has/not_has`, `assert_finite`, `fail`, `skip`, `allow_errors`. Signale: `var w := watch(obj.signal_name)` → `w["count"]`, `w["args"]`.

Regeln: keine `class_name` in Testdateien (hält die Klassenliste des Editors sauber), Spielcode wird von Tests nicht verändert. Ein roter Test ohne Bugfix bleibt rot – er wird nicht abgeschwächt.
