# Testbericht „Testlücken" (19.12.2026)

Auftrag des Nutzers: fehlende Tests schreiben und ausführen; gefundene Fehler behebt der zuständige Agent.
Umgebung: Godot 4.8-stable, headless, Linux. Befehl: `godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn`.

## Ergebnis
| | Tests | grün | rot | nicht ladbar |
|---|---|---|---|---|
| vorher | 217 | 206 | 6 | 5 Dateien |
| nachher | 884 | 884 | 0 | 0 |

Nach allen Korrekturen lief die ganze Reihe dreimal grün (je etwa 160 s). In einem Lauf dazwischen war `test_06_scout_reveals_trench_and_enemies_hide_again` einmal rot: Der Test prüfte die Gegensichtung im selben Bild, obwohl die Trupps ihre Sicht zeitversetzt prüfen. Er wartet jetzt bis zu 2 s darauf.

## Reparierte Tests (Testing-QA)
- Fünf Dateien luden nicht mehr, weil sie alte Schnittstellen nutzten (`receive_move` mit drei Argumenten, `NearestVisibleTargetSelector.SIGHT_RANGE`, `visibility_range_of`, `REVEAL_TIME`). Alle Prüfungen sind auf `VisionService`/`VisionConfig` übertragen, keine wurde ersatzlos gestrichen.
- Fünf rote Tests prüften alte Werte (tödliche Treffer 70 % statt 50 %, Sandsackhöhe bei Sicht Auge zu Auge, sofort wirkende Haltungsvorgabe, Angriff auf unentdeckten Gegner). Einer zählte fremde Szenenknoten mit.
- `tests/framework/sandbox.gd` wartet jetzt bis zu 10 s Echtzeit auf das Navigationsnetz (vorher 60 Bilder; führte unter Last zu „Navigationsnetz nicht bereit").

## Neue Tests
- Sicht, Nebel des Krieges, Zielwahl, Einzelbefehle, Rennen/Halt, Befehlsleiste, Trupp-Icons: 13 Dateien, 297 Tests.
- Audio, Gelände, Kamera: 11 Dateien, 286 Tests.
- Zusätzliche Tests in den reparierten Dateien (u. a. `StopCommand`, `RejoinCommand`, Rennen per Doppel-Rechtsklick).

## Gefundene und behobene Fehler
| Bereich | Fehler | Behebung |
|---|---|---|
| Gameplay | Genau 8 Zäune sperrten die Sicht ganz (erwartet 0,85^8 ≈ 0,27) | `LineOfSight.visibility_between` prüft nach dem achten Hindernis noch, ob die Linie frei ist |
| Gameplay | Trupp kam nicht aus dem Graben (5–9 von 10 blieben am Rampenfuß stehen) | `Soldier.WALL_MIN_SLIDE_ANGLE = 0`: Soldaten gleiten immer an Wänden entlang |
| Audio | Befehle `run`, `stop`, `rejoin` stumm | Platzhalter-Stimmen de/ru ergänzt |
| Audio | `enemy_spotted` ohne Zuruf | Handler im `GameEventSoundMapper`, höchstens ein Zuruf je Trupp in 8 s |
| Grafik | Kraterhang 40,41° (> 40°) | Generator flacht Krater auf höchstens 39° ab |
| Grafik | Krater auf Straßen und im Dorf | `crater_ok` hält Abstand zu allen ebenen Bereichen; Gelände neu erzeugt |
| Grafik | Doku nannte Senken bis −4,7 m, tatsächlich −3,7 m | `HANDOFF.md` und Test berichtigt |
| Projekt | `SoldierModel` wurde auf `_backup_grafik/soldier_model_vor_kampf.gd` aufgelöst | `.gdignore` in `_backup_grafik/` |
| Doku | Veraltete Doc-Kommentare (`vision_config.gd`, `game_events.gd`, `selection_model.gd`) | angeglichen |

## Offen
- Die neuen Stimmen hat niemand angehört (nur Pegel und Länge gemessen). Die deutschen nutzen MBROLA de6 und sind nur nicht-kommerziell nutzbar.
- Godot meldet beim Beenden geleakte Objekte, wenn noch ein Klang läuft. Das tritt auch ohne Projektcode auf; der Rückgabewert ist nicht betroffen.
- Trifft ein Soldat exakt senkrecht auf eine Wand, gleitet er weiterhin nicht. Im Test kam das nicht vor.
- Der in `BERICHT_SCHRITT3.md` genannte rote Fall (kriechender Verwundeter an 0,3-m-Stufe) trat nicht mehr auf; `test_step_up.gd` ist grün. Ob er behoben ist oder nur nicht mehr ausgelöst wird, ist nicht untersucht.
- Balancing: Im 3-Minuten-Gefecht fielen im Lauf vor den Korrekturen 20 Angreifer gegen 0 Verteidiger.
- `tests/README.md` und `tests/BERICHT_SCHRITT3.md` nennen noch alte Werte (70 % tödlich, Sichtweite 250 m, Laufzeiten).
- Nicht geprüft: Zeichnen der Oberfläche, hörbarer Klang, Icon-Grafiken (`assets/ui/icons/` fehlt), Kamera mit echten Tasten.
