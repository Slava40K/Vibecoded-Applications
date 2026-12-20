# QA-Bericht: Schritte 1–3 (inkl. Kampf)

Stand 19.12.2026, Testlauf mit Godot 4.8 headless (`--fixed-fps 60`) auf dem Projektstand vom 15:26.
Tests: `tests/` im Projektordner (Anleitung: `tests/README.md`). Start: `res://tests/run_tests.tscn`.

**Ergebnis: 236 Tests, 214 bestanden, 22 rot.** Drei Wiederholungen ergaben dieselben Ergebnisse (keine wackeligen Tests).
Jeder rote Test ist ein echter Fund (Bug, Edge-Case oder offene Frage), kein Testfehler. Er bleibt rot, bis der Code korrigiert ist.

Grün sind unter anderem: Waffendaten und Flyweight, Gesundheit (70 % tödlich, 2. Treffer tötet), Niederhaltung (Schwellen, Abklingen, Signal),
Nachladen und Feuerstöße, Haltungen, State-Maschine, Deckungspunkte und Reservierung, Deckungswahl, Formation, Befehle und Protokoll,
Trefferchance (Formel exakt nachgerechnet für alle Haltungen, Bewegung, Verwundung, Niederhaltung, Deckung), Sichtlinie (Wände, Bäume,
Deckungsradius), Zielwahl (Reichweite, Sichtweite je Haltung, Enttarnung), Bäume/Zäune (70 % / 30 % abgefangen, Fallen, Umlaufen),
Tod in Bewegung, Kartenaufbau (alle Deckungspunkte erreichbar, keine in Wänden, Bäume/Zäune am Boden), Steuerung per Maus und Tastatur.

## Hoch

**H1 – Befehl während „Wegfindung wird berechnet …“ schickt alle Soldaten nach (0,0,0) und geht verloren.**
Test: `system/test_startup.gd`. Alle 10 Formationsplätze lagen bei (0,0,0), der Trupp kam nie am Ziel an.
Ursache: `FormationStrategy.snap_to_navigation` (und `SoldierMotor._is_navigation_available`) prüfen nur `map_get_iteration_id != 0`.
Die Karte ist dann schon synchronisiert, aber noch leer, und `map_get_closest_point` liefert (0,0,0).
Vorschlag: Erst einrasten, wenn das Netz da ist (z. B. `NavRegion.is_nav_ready` oder Prüfung, ob der gefundene Punkt in der Nähe liegt), sonst den Punkt unverändert lassen. Bewegungen bis zur Fertigstellung puffern.

**H2 – Freundbeschuss: Ein AttackCommand auf einen eigenen oder verbündeten Trupp lässt Soldaten auf Kameraden (und sich selbst) schießen.**
Tests: `integration/test_target_selection.gd::test_focus_on_own_or_allied_squad_never_targets_friends`, `integration/test_squad.gd::test_attack_on_own_squad_causes_no_friendly_fire` (in 10 s gab es 88 bis 102 Schüsse und 9 bis 10 Tote).
Ursache: Der Fokus-Pfad in `NearestVisibleTargetSelector.select` prüft die Partei nicht. `Squad.execute_attack` nimmt jeden Trupp an, und `UnitPicker.enemy_squad_at` filtert „nicht vom Spieler gesteuert“ statt „gegnerische Partei“.
Über die Oberfläche ist das heute nicht auslösbar, mit der KI aus Schritt 4 aber schon (eigene KI-Trupps, Fehler bei der Zielwahl).
Vorschlag: In `select` nur Soldaten gegnerischer Partei zulassen. `execute_attack` ignoriert Trupps der eigenen Partei. `enemy_squad_at` filtert nach `Faction.opponent_of`.

**H3 – Absturz der Engine (Segmentation fault), wenn der PlayerController aus dem Baum genommen und wieder eingehängt wird.**
Test: `system/test_player_controls.gd::test_controller_survives_reentering_tree` (der Test repariert den Zustand, damit der Lauf weitergeht).
Ursache: `PlayerController._exit_tree()` gibt `_marker_prototype` frei. Danach stürzt der nächste Rechtsklick (`spawn_copy`) oder das Aufräumen der Szene (doppeltes `free()`) ab.
Auslöser später z. B. ein Pausenmenü oder das Umhängen von Knoten. Vorschlag: Vorlage in `_ready` erzeugen oder in `_notification(NOTIFICATION_PREDELETE)` freigeben.

## Mittel

**M1 – Gelöschtes Ziel erzeugt in jedem Bild Laufzeitfehler bei allen Schützen.**
Tests: `integration/test_soldier_combat.gd::test_target_freed_is_handled`, `integration/test_squad.gd::test_focus_target_freed` (58 bis 82 Fehler pro Sekunde).
Ursache: `SoldierCombat._is_valid_target(target: Soldier)` hat einen typisierten Parameter. Godot prüft den Typ des freigegebenen Objekts, bevor `is_instance_valid` greift.
Dasselbe Muster steckt in `CoverReservation.release()` (`for cover: CoverPoint in [...]`, Test `unit/test_cover.gd::test_release_with_freed_cover`).
Auslöser: künftiges Aufräumen von Leichen, Entfernen eines Trupps oder Szenenwechsel. Vorschlag: Parameter als `Object` bzw. untypisiert und zuerst `is_instance_valid` prüfen.

**M2 – Festgehangener Soldat „besetzt“ eine Deckung, die er nie erreicht hat.**
Tests: `integration/test_soldier_lifecycle.gd::test_blocked_soldier_does_not_claim_far_cover`, Invariante im Gefechtstest. Auf der echten Karte war „Feind 2/Soldat7“ das ganze Gefecht über 4,5 m von seinem Deckungspunkt entfernt im Zustand „In Deckung“.
Ursache: `SoldierMotor` meldet nach `STUCK_TIMEOUT` ebenfalls `arrived`, und `SoldierMovingState._on_arrived` besetzt die Reservierung ohne Abstandsprüfung. Der Soldat bekommt den Deckungsschutz (bis 80 %) und blockiert den Punkt für andere.
Vorschlag: eigenes Signal `stuck` oder Abstandsprüfung (< ca. 1 m) vor `occupy()`, sonst Reservierung freigeben und „Bereit“.

**M3 – Sicht und Schüsse gehen durch Wände, wenn vorher 4 Hindernisse im Deckungsradius übersprungen wurden.**
Test: `integration/test_line_of_sight.gd::test_many_obstacles_near_viewer_do_not_make_far_wall_transparent`.
Ursache: `LineOfSight.trace_between` meldet nach `MAX_SKIPS` Durchläufen „frei“ (`return RayHit.new()`), statt weiter zu prüfen. `ShotResolver._first_obstacle` hat dieselbe Schleife.
Vorschlag: Nach dem letzten Überspringen einen Strahl ohne Überspringen bis zum Ziel werfen oder den letzten Treffer liefern.

**M4 – Mit einem aufgeriebenen Trupp in der Auswahl geht der überlebende Trupp 9 m neben den Klickpunkt.**
Tests: `unit/test_commands.gd::test_group_skips_empty_members`, `integration/test_squad.gd::test_selection_with_wiped_out_squad_moves_survivor_to_click`.
Ursache: `OrderGroup.receive_move` und `get_center` zählen leere Mitglieder mit. Vorschlag: leere Mitglieder überspringen (oder gefallene Trupps aus der Auswahl entfernen).

**M5 – Balancing (kein Bug, zur Entscheidung):** Im 3-Minuten-Gefecht auf der echten Karte (beide Spielertrupps rücken bis ca. 150 m vor den Feindgraben vor)
fielen **20 Deutsche und 0 Sowjets**. Die Deutschen gaben 190 Schüsse ab, die Sowjets 843. Den ersten Gefallenen gab es nach ca. 35 s.
Grund: Verteidiger in Deckung sind nur bis ca. 131 m sichtbar (250 × 0,75 × 0,7) und bekommen 60 bis 80 % Schutz, Angreifer im offenen Feld nicht.
Realistisch gewollt? Dann braucht der Spieler Mittel wie Niederhalten mit dem MG, Nebel oder Umgehen. Sonst sollte die Sichtweite auf Schießende in Deckung steigen.

## Niedrig

- **L1** `Soldier.move_to` prüft nicht, ob der Soldat lebt. Eine Leiche läuft bei direktem Aufruf los (`test_corpse_ignores_direct_move_order`). Für die KI aus Schritt 4 relevant.
- **L2** Tötet ein anderer Beobachter von `SoldierMotor.arrived` den Soldaten, läuft `_on_arrived` trotzdem noch (Godot ruft während der Ausgabe getrennte Empfänger auf), und die Leiche wechselt nach „Bereit“ (`test_death_in_frame_of_arrival_handler_before`). Vorschlag: In `_on_arrived` prüfen, ob der Zustand noch aktuell ist.
- **L3** Ungültige Haltungswerte werden ungeprüft übernommen: `set_override(99)` ergibt die Haltung 99, und `Stance.speed_of` stürzt dann ab. `StanceCommand.describe()` meldet bei 7 einen Indexfehler (`test_invalid_override_rejected`, `test_stance_describe_invalid_value_does_not_crash`).
- **L4** Ein AttackCommand mit inzwischen gelöschtem Ziel tut nichts, wird aber protokolliert und als `order_issued(&"attack")` gemeldet. Audio spielt dann einen Funkspruch ohne Befehl (`test_invoker_attack_on_vanished_target_not_reported`).
- **L5** Feindrichtung (0,0,0) bei `SquadBuilder.facing(Vector3.ZERO)` oder senkrechter Richtung: Formationsplätze fallen auf einen Punkt (`test_squad_zero_enemy_direction_gets_fallback`, `test_zero_facing_does_not_collapse`, `test_group_zero_facing_still_spreads`).
- **L6** Eine Kugel, die 1 m vor dem Schützen in einer Mauer steckt, hält das 60 m entfernte Ziel trotzdem nieder (`ShotResolver._suppress_near` läuft immer). Das betrifft vor allem Soldaten, die hinter Hindernissen hervorschießen (`test_blocked_shot_near_shooter_does_not_suppress_far_target`).

## Frage zur Spezifikation

- **Q1** Laut ARCHITEKTUR.md gehen Niedergehaltene eine Haltung tiefer. Mit dem Befehl „stehen“ (V) bleibt ein niedergehaltener Soldat aber stehen, weil der Befehl Vorrang hat (`test_suppression_vs_ordered_stance`). Was ist gewollt? Je nach Antwort passe ich den Test an.

## Ablauf ab jetzt
Nach jedem Arbeitsschritt meldet Gameplay-Logic die Änderungen. QA ergänzt Tests, führt alle Tests aus und schickt die Ergebnisse zurück.
Korrigierte Bugs werden durch die oben genannten Tests bestätigt (rot → grün).

---

# Nachtest Runde 2 (19.12.2026, Korrekturen von Gameplay-Logic, 21 Dateien)

**Ergebnis: 261 Tests, 261 grün, 0 Laufzeitfehler.** Alle 22 Funde aus Runde 1 sind behoben und durch ihre Tests bestätigt (rot → grün).
Die Tests von Runde 1 waren unverändert. Drei Läufe kamen zum gleichen Ergebnis.

Neu sind 25 Regressionstests für den neuen Code (`unit/test_qafix1_regression.gd`, `integration/test_qafix1_regression.gd`), alle grün:
- `SoldierMotor.stuck`: wird einmal mit der Restentfernung gemeldet, kein `arrived`. Die Deckung wird freigegeben und ist für andere belegbar. Hängt der Soldat unter 1 m vor dem Punkt fest, zählt er als in Deckung. Tod im stuck-Handler und ein neuer Befehl nach dem Festhängen funktionieren.
- Q1 wie spezifiziert: Leicht niedergehalten gilt der Haltungsbefehl. Festgenagelt geht der Soldat eine Stufe tiefer und nach dem Abklingen zurück zur befohlenen Haltung.
- `Stance.is_valid` und `display_name`, ungültige Haltungsbefehle werden ignoriert, `force_lower` geht stehen → hocken → liegen.
- `is_executable`: Ein Angriff auf einen aufgeriebenen oder gelöschten Trupp wird weder ausgeführt noch gemeldet.
- `OrderGroup` mit nur leeren Mitgliedern und Blickrichtung null; `LineFormation` mit senkrechter Blickrichtung.
- Kein Fokus auf die eigene Partei, `execute_attack(null)` hebt den Fokus auf, und ein aufgeriebener Fokus fällt auf den nächsten Gegner zurück.
- `UnitPicker.enemy_squad_at` ignoriert verbündete KI-Trupps.
- Wer schießt, ist auf 400 m sichtbar (auch liegend in Deckung). Das MG erfasst ihn auf 390 m, die MP nicht.
- Schüsse ab Augenhöhe: Stehend geht der Schuss über eine 1,4-m-Mauer, hockend ohne Deckungspunkt schlägt er in die Mauer. Die Leuchtspur beginnt weiter an der Mündung. Ein Fehlschuss, der hinter dem Ziel einschlägt, hält das Ziel weiter nieder.

**Offen (Entscheidung des Nutzers):** Balancing. Im 3-Minuten-Gefecht stand es nach den Korrekturen 20:1 bzw. 20:0 Gefallene zugunsten der Verteidiger im Graben.

---

# Runde 3 (19.12.2026 abends): Reichweitenmodell, Stufensteigen, neues Gelände

**Ergebnis: 276 Tests, 275 grün, 1 rot.**

- Reichweitenmodell (effective_range/max_range, `distance_factor`): Tests angepasst, dazu neu `unit/test_distance_factor.gd`, alles grün.
- Stufensteigen (`Soldier._try_step_up`): neu `integration/test_step_up.gd` mit 8 Tests. Grün: 0,3-m-Kante, Plattform, Treppe mit 4 × 0,25 m, 0,5-m-Mauer bleibt unüberwindbar, kein „Erklimmen“ einer 0,6-m-Kante über einen 5-cm-Absatz, niedrige Decke, Stehende und Gefallene steigen nicht.
- **Fund S1 (niedrig bis mittel):** Ein **verwundeter, kriechender** Soldat (0,36 m/s) bleibt auf der Kante einer 0,3-m-Stufe hängen (Höhe 0,21 m, auf der Kante sitzend). Er wird nach 1 s als festgehangen gemeldet und kommt nie am Ziel an. Alle anderen Kombinationen (stehen, hocken, liegen, jeweils gesund/verwundet) schaffen die Kante. Vermutung: Nach dem Anheben um 0,35 m und 10 cm Vorschub sitzt die runde Kapselunterseite auf der Kante, und bei 0,36 m/s reicht `move_and_slide` nicht, um darüber zu rutschen. Danach ist `is_on_floor()` falsch, und es gibt keinen weiteren Versuch. Test: `test_all_movement_speeds_climb_step`.
- Gefechtstest an das unebene Gelände angepasst: Die Prüfung „unter der Karte“ (vorher y < −2 m) ist jetzt ein Strahltest gegen die Geländeoberfläche, weil die eingegrabenen Gräben tiefer liegen. Keine Verstöße. Balancing unverändert: 20:0 bzw. 20:1 für die Verteidiger.
- Hinweis für Graphics: Senkrechte Strahlen genau auf ganzzahligen x/z-Koordinaten trafen das Höhenfeld in Einzelfällen nicht (Bodenabfrage lieferte „kein Treffer“). Das betrifft die Spiellogik derzeit nicht, kann aber bei künftigen Bodenabfragen (Einschläge, Platzierung) auffallen.

---

# Runde 4 (19.12.2026 nachts): Testlücken geschlossen (Auftrag `docs/QA_AUFTRAG_TESTLUECKEN.md`)

Ausgeführt mit Godot 4.8-stable (Linux, headless, `--fixed-fps 60`), alle Ebenen. Alle Zahlen stammen aus echten Läufen.

| Stand | Tests | grün | rot | Laufzeitfehler | übersprungen | Exit |
|---|---|---|---|---|---|---|
| Schritt 0: Ausgangslage | 217 | 206 | 6 | 5 (fünf Dateien laden nicht) | 0 | 1 |
| nach Schritt 1 (veraltete Tests angepasst) | 279 | 279 | 0 | 0 | 0 | 0 |
| nach den neuen Tests (Blöcke A bis H) | 607 | 603 | 2 | 2 | 0 | 1 |
| nach den Korrekturen, drei Läufe hintereinander | 608 | 606 | 1 | 0 | 1 | 1 |

Die drei Läufe nach den Korrekturen waren identisch. Verteilung zuletzt: Unit 227 Tests in 19 Dateien, Integration 294 in 19 Dateien, System 87 in 8 Dateien (nach Schritt 1: 140, 113, 26). Der Lauf dauert rund 100 Sekunden.

**Der Gesamtlauf ist nicht grün.** Rot bleibt ein Test (Fund F1, fehlende Stimmen). Übersprungen ist ein Test, der eine offene Frage zur Spezifikation markiert (Frage 2).

## Schritt 0: Ausgangslage

Fünf Testdateien luden nicht mehr, nicht drei wie im Auftrag angenommen:
- `unit/test_commands.gd` und `unit/test_qafix1_regression.gd`: `OrderReceiver.receive_move` hat einen vierten Parameter `run`; `receive_stop` und `receive_rejoin` sind neu und abstrakt.
- `unit/test_weapons.gd`: `SIGHT_RANGE` und `FIRING_VISIBILITY` gibt es nicht mehr.
- `integration/test_qafix1_regression.gd` und `integration/test_target_selection.gd`: `visibility_range_of` und `REVEAL_TIME` gibt es nicht mehr.

Sechs Tests waren rot. Alle sechs gehen auf geänderte Vorgaben zurück, keiner auf einen Fehler im Spiel.

## Schritt 1: angepasste Tests (geänderte Spezifikation)

Kein Test wurde gelöscht. Angepasst wurde nur, wo `docs/ARCHITEKTUR.md` oder die Verträge heute etwas anderes vorgeben:
- Befehlssignatur: `receive_move(target, facing, use_cover, run)`, dazu `receive_stop` und `receive_rejoin` in den Test-Attrappen.
- Sichtsystem statt feste Sichtweite: Die Zielwahl-Tests melden den Gegner zuerst in das Lagebild des Trupps (neue Helfer `reveal_to`, `let_vision_run`, `knows` in `tests/framework/integration_case.gd`). Neu: Ein unbekannter Gegner wird nicht gewählt.
- Mündungsfeuer: bis 500 m (`VisionConfig.FIRING_REVEAL_RANGE`) statt 400 m. Liegend in Deckung jetzt 48 m.
- Tödlichkeit: 50 % statt 70 % (`test_lethal_boundary`, `test_lethal_ratio_statistics`).
- Sichtlinie Auge zu Auge: Die Sandsackmauer im Test ist 1,3 m statt 1,0 m hoch.
- `SoldierPosture.set_override` wirkt sofort (siehe Frage 1).
- Steuerungstests: Feinde halten das Feuer, Zielmarkierungen werden gezielt gezählt, ein Feind muss gesehen sein, bevor er sich anklicken lässt.

## Schritt 2: neue Tests

| Block | Dateien | Tests | Ergebnis |
|---|---|---|---|
| A Sichtsystem | `unit/test_vision_detection.gd`, `unit/test_vision_knowledge.gd`, `integration/test_vision_line_of_sight.gd`, `integration/test_vision_system.gd`, `integration/test_fog_of_war.gd`, `system/test_vision_startup.gd` | 88 | Fund A1 (behoben), Frage 2 |
| B Einzelbefehle | `integration/test_single_orders.gd`, Auswahlrahmen in `system/test_controls_and_hud.gd` | 50 | grün |
| C Rennen und Halt | `integration/test_run_and_halt.gd` | 26 | grün |
| D Steuerung und HUD | `system/test_controls_and_hud.gd` | 33 | grün |
| E Bewegung | `integration/test_soldier_motor.gd` | 19 | grün |
| F Audio | `unit/test_audio_logic.gd`, `integration/test_audio_events.gd` | 49 | Fund F1 (offen) |
| G Grafik-Verträge | `unit/test_graphics_contracts.gd`, `system/test_terrain_contract.gd`, `integration/test_combat_effects.gd` | 32 | grün |
| H Kleinere Lücken | `unit/test_small_gaps.gd`, `integration/test_small_gaps.gd`, `system/test_screen_raycaster.gd` | 32 | grün |

## Funde

### Hoch
Keine.

### Mittel
- **F1 (offen, zuständig: Audio-Design).** Für die Befehlsarten `run`, `stop` und `rejoin` gibt es keine Stimmen. `HANDOFF.md` nennt sie seit dem 19.12. abends als Teil von `order_issued`; `GameEventSoundMapper` bildet daraus `voices/de/run`, `voices/ru/run`, `voices/de/stop`, `voices/ru/stop`, `voices/de/rejoin`, `voices/ru/rejoin`. Diese sechs Ordner fehlen unter `assets/audio/voices/`. Folge im Spiel: Rennen, Halt und Eingliedern bleiben stumm, ohne Fehlermeldung. Roter Test: `integration/test_audio_events.gd::test_contract_voice_sounds_exist_for_every_order_kind`. Nicht behoben, weil die Korrektur neue Klangdateien braucht und der Auftrag das Laden neuer Assets ausschließt; `espeak-ng` war hier nicht installiert. Zu tun: Rufe für die drei Befehlsarten in `tools/audio_gen/make_placeholders.py` (`PHRASES`) ergänzen, Dateien erzeugen. Die Muster `voices/de/*/ph_*.wav` und `voices/ru/*/ph_*.wav` in `LIZENZEN.md` decken sie bereits ab.

### Niedrig
- **A1 (behoben, zuständig: Gameplay-Logic, `scripts/combat/line_of_sight.gd`).** `LineOfSight.visibility_between` lieferte 0, wenn die Sichtlinie durch genau acht dämpfende Hindernisse ging, auch wenn dahinter alles frei war. Acht Zäune ergeben nach Vorgabe 0,85^8 = 27 %. Ursache: Nach dem achten Hindernis wurde nicht mehr geprüft, ob die Linie frei ist. Korrektur: ein zusätzlicher Prüfdurchlauf. Test: `integration/test_vision_line_of_sight.gd::test_eight_fences_multiply`, jetzt grün.
- **T1 (behoben, zuständig: Testing-QA, `tests/framework/sandbox.gd`).** Im Gesamtlauf meldete die Sandbox zweimal „Navigationsnetz nicht bereit". Mit `--fixed-fps` laufen Physikschritte ungebremst, 60 Schritte Wartezeit reichten dem nebenläufigen NavigationServer nicht immer. Die Sandbox wartet jetzt zusätzlich in Echtzeit (höchstens rund 2 s). In drei Läufen danach kein Auftreten mehr.
- **S1 aus Runde 3 (nicht mehr reproduzierbar).** `integration/test_step_up.gd::test_all_movement_speeds_climb_step` war in allen fünf Gesamtläufen dieser Runde grün. Am Spielcode wurde dafür in dieser Runde nichts geändert.

## Fragen zur Spezifikation

1. **`SoldierPosture.set_override` wirkt sofort.** So steht es im Code-Kommentar, `docs/ARCHITEKTUR.md` sagt dazu nichts. Der alte Test `test_preview_has_no_side_effects` wurde entsprechend umgebaut. Bitte in der Architektur festhalten.
2. **Obergrenze der Hindernisse auf einer Sichtlinie.** Die Architektur sagt: Dämpfungen multiplizieren sich, unter 10 % ist die Linie gesperrt. Danach wären 9 bis 14 Zäune noch offen (23 % bis 10 %). Der Code sperrt ab dem neunten Hindernis (`VisionConfig.MAX_OBSTACLES = 8`). Welche Regel gilt? Markiert als übersprungener Test `test_nine_fences_open_question`. Am Spiel nichts geändert.
3. **Modell-Attrappe ohne Hooks.** `Soldier._model` ist als `SoldierModel` typisiert. Eine Attrappe ohne `set_running`, `set_aiming`, `play_reload` lässt sich deshalb nicht einsetzen; der Fall „Modell bietet die Methode nicht an" ist nur über `_call_model` mit einem unbekannten Methodennamen geprüft. Soll der Vertrag ein Modell ohne diese Methoden wirklich erlauben?
4. **Ergänzung für `HANDOFF.md`, Gelände (Datei nicht geändert).** „Grabensohle y = −1,2" gilt für die begehbare Fläche der Graben-Bausteine (`Earthworks`). Das Gelände darunter liegt bei −1,45. Vorschlag: im Vertrag ergänzen, dass `Terrain.height_at` im Graben nicht die Sohle liefert.
5. **Ergänzung für `HANDOFF.md`, Audio.** `GameEvents.enemy_spotted` hat keinen Klang; ist einer geplant? `voices/*/retreat` gibt es als Klang, aber keinen Befehl dazu.

## Was fehlt oder nur eingeschränkt geprüft ist

- **Straßen eben auf y = 0:** nicht geprüft. Die Karte enthält keine Knoten mit Straßenkoordinaten, und das Format der Farbmasken ist nicht dokumentiert. Dorf, Spawnzonen und Grabenlinien sind geprüft.
- **Hänge höchstens 40°:** geprüft für das ganze Höhenraster außer 16 × 8 m um jedes Grabensegment und 8 m um jeden Krater-Deckungspunkt (dort sind steile Wände gewollt). Kein Verstoß.
- **F8 und F9/F10 „nur im Debug-Build":** Die Tests laufen im Debug-Build. Geprüft ist, dass das Verhalten an `OS.is_debug_build()` hängt, nicht der Export-Build selbst.
- **`EdgeScroller.get_input`:** Headless hat das Fenster keinen Fokus und keine Mausposition. Geprüft ist nur der Wertebereich und „ohne Fokus kein Scrollen", nicht die vier Ränder.
- **`CommandBar` und `SquadIcon`:** Knöpfe und Icons werden über ihre Signale und `_gui_input` ausgelöst, nicht über echte Mausklicks durch die GUI. Das Zeichnen der Icons ist nicht geprüft.
- **Audio:** kein Klangtest (headless ohne Ton). Nicht abgedeckt, weil nicht im Auftrag genannt: `AmbiencePlayer`, `ListenerRig`, `AudioBuses`, die Verzögerung in `AudioFacade.play_at`/`play_layered`.
- **Lizenzliste:** geprüft über die Muster in der ersten Tabellenspalte von `LIZENZEN.md`, nicht Datei für Datei von Hand.

## Balancing (nur gemessen, nichts geändert)

3-Minuten-Gefecht, Gefallene Deutsche : Sowjets (Angreifer : Verteidiger im Graben):

| Lauf | Gefallene | Schüsse D / S | erster Gefallener nach |
|---|---|---|---|
| Schritt 0 | 20 : 0 | 879 / 1372 | 17,0 s |
| nach Schritt 1 | 20 : 0 | 589 / 1282 | 14,8 s |
| nach den neuen Tests | 20 : 1 | 513 / 993 | 4,5 s |
| nach Korrektur, Lauf 1 | 20 : 0 | 635 / 735 | 8,0 s |
| nach Korrektur, Lauf 2 | 20 : 0 | 487 / 1135 | 14,0 s |
| nach Korrektur, Lauf 3 | 20 : 0 | 544 / 960 | 13,9 s |

Auch mit dem Sichtsystem bleibt es bei 20:0 bzw. 20:1 für die Verteidiger. Die Entscheidung des Nutzers steht weiter aus.

## Geänderte Dateien außerhalb von `tests/`

- `scripts/combat/line_of_sight.gd` (Gameplay-Logic, Fund A1)
- `docs/QA_AUFTRAG_TESTLUECKEN.md` (neu, Auftragstext)

Hinweis: `tests/.tmp_append.md` liegt als Überbleibsel im Repository und wurde nicht angefasst.

# Runde 5 (20.12.2026 nachts): Testlücken nach Granaten, großer Karte und neuer Sichtweite

Auftrag des Nutzers (20.12., 01:25): vorhandene Tests im Repository analysieren, fehlende schreiben, ausführen, nötige Änderungen an Gameplay-Logic weitergeben. Geprüft gegen den **lokalen Spielstand vom 20.12., 01:26** (Projektordner des Nutzers), nicht gegen den älteren Spielcode im Repository. Godot 4.8-stable, Linux headless, `--fixed-fps 60`, alle Ebenen.

| Stand | Tests | grün | rot | Laufzeitfehler | übersprungen |
|---|---|---|---|---|---|
| Ausgangslage Unit + Integration | 474 (2 Dateien laden nicht) | 293 | 19 | 161 | 1 |
| Ausgangslage System | 87 | 76 | 10 | 1 | 0 |
| nach Anpassung und neuen Tests, Lauf 1 | 661 | 652 | 6 | 2 | 1 |
| Lauf 2 | 661 | 651 | 7 | 2 | 1 |
| Lauf 3 | 661 | 652 | 6 | 2 | 1 |

Alle roten Tests in den Läufen 1 bis 3 sind echte Funde (unten). Rund 2 Minuten je Lauf.

## Angepasste Tests (geänderte Vorgaben, kein Fehler im Spiel)

- **Testrahmen:** `test_runner.gd` setzt vor jedem Test die statischen Listen `PixelFX._decals` und `SoldierModel._gibs` zurück (Testisolation). Ohne das brachen 161 Tests mit Folgefehlern aus Fund P1 ab. Der Fund selbst ist in `integration/test_pixel_fx.gd` geprüft.
- **Sichtweite 120 m** (Nutzer, 19.12.): `unit/test_vision_detection.gd`, `integration/test_vision_system.gd`, `integration/test_target_selection.gd` rechnen alle Entfernungen jetzt aus `VisionConfig`. Feste Werte stehen nur noch in `test_config_contract_values`. Neu: `test_config_is_consistent`.
- `unit/test_weapons.gd::test_range_vs_sight`: Die Regel „MPs reichen weniger weit als die Sicht auf Stehende" entfällt (MP 120 m, Sicht stehend 85 m).
- `integration/test_qafix1_regression.gd`: `test_firing_soldier_visible_to_400m` heißt jetzt `test_firing_soldier_revealed_within_flash_range`.
- Gefechte in `test_soldier_combat.gd` und `test_squad.gd` finden auf kürzere Entfernung statt.
- **Audio:** `play_layered` hat den neuen Parameter `extra_db`. Die Test-Attrappen sind angepasst, deshalb laden die beiden Audio-Dateien wieder. `explosions/` gilt als bekanntes Klang-Schema.
- **Geometrie-Signal:** Destructible sendet nur noch `world_geometry_changed_at(area)`. Neu geprüft: Der Bereich enthält den Fußpunkt und ist 2 × `FALLEN_AREA_RADIUS` breit.
- **Motor:** `stuck` kommt erst nach `MAX_RECOVERIES` Befreiungsversuchen, also nach (2 + 1) × 1 s.
- **Stufenhöhe 0,5 m:** Die „hohe Mauer" ist jetzt `MAX_STEP_HEIGHT` + 0,2 m hoch. Neu: Eine Kante knapp unter `MAX_STEP_HEIGHT` wird erstiegen.
- **Große Karte:**
  - Die Startpunkte kommen aus den Markern unter `SpawnPoints`, mit neuen Tests für Blickrichtung und Startabstand über der Sichtweite.
  - Der Start-Test geht 30 m vor den eigenen Startpunkt.
  - Das 3-Minuten-Gefecht setzt die Spieler 110 m vor den Feindgraben, weil der Anmarsch über 590 m nicht Gegenstand des Tests ist.
  - Der Gelände-Vertrag liest Größe und Raster aus den Daten (siehe Frage 1).

## Neue Tests (53)

| Datei | Tests | Inhalt |
|---|---|---|
| `unit/test_grenades.gd` | 11 | Granatenwerte, Flyweight, Wurfparabel trifft das Ziel (auch bergauf, steiler, Grenzfälle), Körperteile, Konstanten, Modell-Hooks (`play_throw`, `get_hand_position`, `dismember`, `play_hit(direction)`), Optik-Szenen |
| `integration/test_grenades.gd` | 30 | Wirkung (Reichweiten, Todesradius, Mauer, Körperteile vor dem Tod, eigene Seite, Tote, Bäume/Zäune), Warnung (Sicht, Mauer, Nähe, Zünder zu kurz, gelöschter Soldat), Flucht (`is_safe`, bleiben/hinwerfen/weglaufen, sichere Deckung), Werfen (bekannter Gegner, zu nah/zu weit, Kamerad am Ziel, Feuer halten, Dach, ein Wurf je Trupp und Intervall, Tod vor dem Loslassen), Klänge |
| `integration/test_nav_tiles.gd` | 6 | Kachelzahl, `nav_ready` genau einmal, Weg über Kachelgrenzen, Neuberechnung nur betroffener Kacheln, Sammeln mehrerer Meldungen, Meldung vor dem ersten Backen |
| `integration/test_pixel_fx.gd` | 2 | Bodenflecken und Leichenteile nach Weltwechsel (Fund P1) |
| übrige | 4 | Stufe knapp unter der Höchsthöhe, Sicht-Stimmigkeit, zwei Startmarker-Tests |

## Funde

### Mittel
- **P1 (Graphics-Modelling, `scripts/graphics/pixel_fx.gd:129`, `scripts/units/soldier_model.gd:655`).** `PixelFX._decals` und `SoldierModel._gibs` sind statische Listen. Wird die Welt gelöscht (Neustart, Szenenwechsel), bleiben freigegebene Knoten darin. Beim Kürzen weist `var old: Decal = _decals.pop_front()` einen freigegebenen Knoten einer typisierten Variablen zu. Das ergibt bei jedem neuen Fleck einen Laufzeitfehler, im Test 2637 Fehler in einem Lauf. Korrektur: erst prüfen, dann typisieren, etwa `var old = _decals.pop_front()` und `if is_instance_valid(old): old.queue_free()`, oder die Liste beim Austritt der Welt leeren. Tests: `integration/test_pixel_fx.gd`.
- **G1 (Gameplay-Logic, `scripts/combat/grenades/grenade_blast.gd`, `_affect`).** Die Regel für abgerissene Körperteile (näher als 1 m) prüft keine Deckung. Ein Soldat 0,8 m hinter einer Mauer stirbt, obwohl die Klassenbeschreibung sagt: „Gelände, Gräben und Mauern schützen ganz." Typischer Fall: Eine Granate landet direkt vor der Hauswand oder der Grabenwand. Korrektur: `_exposure` vor der Körperteil-Regel prüfen. Test: `test_wall_protects_even_within_dismember_distance`.
- **F1 (offen seit Runde 4, Audio-Design).** Für `run`, `stop` und `rejoin` fehlen weiterhin Stimmen.

### Niedrig
- **G2 (Gameplay-Logic, `scripts/units/soldier.gd`, `notice_grenade`).** `_noticed_grenades` merkt sich bemerkte Granaten über die auf 0,5 m gerundete Landestelle und wird nie geleert. Landet später eine zweite Granate an derselben Stelle (Grabenplatz, Tür), reagiert der Soldat nicht mehr. Korrektur: als Schlüssel die Granate selbst (Instanz-ID) verwenden, oder Einträge nach Ablauf des Zünders löschen. Test: `test_second_grenade_at_same_spot_is_noticed_again`.
- **N1 (Gameplay-Logic, `scripts/world/nav_region.gd`, `_initial_bake`).** `_tile_of(_bounds.end)` nimmt die Kachel hinter dem Rand mit, wenn der Rand genau auf einer Kachelgrenze liegt. Die Karte −500 … 500 m bekommt deshalb 11 × 11 = 121 statt 100 Kacheln. Die 21 zusätzlichen Kacheln liegen außerhalb des Geländes und verlängern nur das Backen beim Start, das headless schon rund 1.000 Bilder dauert. Korrektur: Für das Ende `_tile_of(_bounds.end - Vector3(0.001, 0, 0.001))` verwenden, ebenso in `_tiles_touching`. Test: `test_tiles_cover_bounds_without_extra_ring`.
- **A1 (Rückfall, Gameplay-Logic, `scripts/combat/line_of_sight.gd`).** Die Korrektur aus Runde 4 (acht Zäune) steht nur im Repository, nicht im lokalen Projekt. Lokal ist `visibility_between` wieder auf dem alten Stand. Muss beim Abgleich von lokal und Repository übernommen werden, sonst überschreibt der lokale Stand die Korrektur.
- **K1 (Graphics-Modelling, Karte).** `Navigation/Fences/Fence89` bei (255,5, 0, −290) steht mit dem Ursprung mehr als 0,6 m neben dem Boden und kippt deshalb falsch (`test_destructibles_valid`, alle Läufe).
- **K2 (sporadisch, Graphics-Modelling oder Gameplay).** `Craters/Cover184` und `Cover185` bei x ≈ 422 m lagen in 2 von 4 Systemläufen 22 m neben dem Navigationsnetz, in den anderen nicht (`test_cover_points_valid`). Die Ursache ist unklar: Entweder fehlt dort zeitweise eine Kachel, oder die Kachel am Kartenrand wird unterschiedlich gebacken.

## Fragen zur Spezifikation

1. **HANDOFF.md, Abschnitt „Gelände" (Graphics).** Dort stehen noch die Werte der 400-m-Karte: 1-m-Raster, Hügel bis 7,5 m, Senken bis −4,7 m, sechs Häuser, zwei Grabenlinien mit je fünf Segmenten. Gemessen: 1000 m, 2-m-Grundraster mit feineren Teilrastern, Hügel bis 15,8 m, Senken bis −7,3 m, 14 Häuser, 15 Grabensegmente. Die Tests prüfen nur noch plausible Bereiche, bis der Vertrag aktualisiert ist.
2. **Sicht 120 m und Waffenreichweiten.** Gewehre (500 m) und MGs (800 m) können nie weiter als 120 m schießen, weil niemand weiter sieht. Ist das so gewollt? Am Spiel nichts geändert.
3. Frage 2 aus Runde 4 (Obergrenze der Hindernisse) ist weiterhin offen: Test übersprungen.

## Balancing (nur gemessen)

3-Minuten-Gefecht, Spieler 110 m vor dem Graben abgesetzt: 20 : 0, 20 : 1, 20 : 0, 20 : 3 Gefallene (Deutsche : Sowjets). Der erste Gefallene fällt nach 2 bis 6 s. Die Angreifer verlieren weiterhin alle.

## Geänderte Dateien

Nur unter `tests/`. Am Spielcode wurde nichts geändert. `tests/.tmp_append.md` (leeres Überbleibsel) wurde entfernt.


# Runde 6 (20.12.2026 nachmittags): Flagge, Punkte, Gegner-KI und Kartengenerator

Stand: Branch `sync/stand-runde6` (Commit 03a4128, lokaler Stand vom 20.12., 12:18).

| Stand | Tests | grün | rot | Laufzeitfehler | übersprungen |
|---|---|---|---|---|---|
| Ausgangslage | 648 | 634 | 10 | 3 | 1 |
| nach Anpassung und neuen Tests, Lauf 1 | 755 | 744 | 8 | 2 | 1 |
| Lauf 2 | 754 | 743 | 8 | 2 | 1 |
| Lauf 3 | 754 | 744 | 7 | 2 | 1 |
| nach den Korrekturen der Agenten (51b445b), Lauf 1 | 758 | 756 | 1 | 0 | 1 |
| Lauf 2 | 758 | 756 | 1 | 0 | 1 |

Lauf 1 enthielt noch die alten Graben-Tests (drei statt zwei). Der sporadische Fehler in Lauf 2 (`test_retargets_immediately_when_target_dies`) war ein Testproblem und ist behoben. Alle übrigen roten Tests sind echte Befunde (siehe unten).

## Angepasste Tests

- **Schießen in Bewegung:** `RealisticHitChance.SHOOTER_MOVING` gibt es nicht mehr; `test_hit_chance.gd` rechnet mit `WeaponData.moving_fire_factor`. In `test_run_and_halt.gd` prüft der Renner-Test das MG (schießt nie in Bewegung), der Geher-Test bekommt den Gegner gemeldet.
- **Ausweichen:** `test_squad_move_skips_detached` erlaubt 0,5 m Versatz (SoldierSeparation).
- **Sicht:** Startabstand nur noch "> 1,5 × MAX_SIGHT_RANGE" (Karte jetzt 860 m); Sichttests rechnen mit `_sure(STAND)`.
- **Gräben:** Die Gräben gräbt der Kartengenerator ins hügelige Gelände (Sohle 1,2 m unter dem Gelände an der Grabenmitte). Geprüft wird über die hohen Deckungen unter `TrenchCover`: auf der Sohle, im Mittel 1,2 m und überall mindestens 0,5 m tief, Wand davor mindestens 1,2 m über der Sohle. Hangprüfung ohne Graben-Ausnahme.
- **Gegner im Graben:** ersetzt durch "Sammelpunkte der KI liegen im Graben" und den Start an EnemySquad1/2 (`test_conquest_map.gd`).
- **Testrahmen:** `map_case.gd` wartet nach `nav_ready` in Echtzeit, bis das Server-Netz an jeder Kachel liegt (Befund N2). Doppelte Deckungspunkte werden mit Namen gemeldet.
- **Kampf:** `test_retargets_immediately_when_target_dies` tötet erst, wenn der Trupp zwei Gegner kennt.

## Neue Tests (110)

| Datei | Tests | Inhalt |
|---|---|---|
| `integration/test_conquest.gd` | 25 | CapturePoint (Radius und Höhe, 20 s Eroberung, mehr Soldaten bis 4, umkämpft, erst neutralisieren, abgewehrter Angriff, kein Verfall, Signale und GameEvents, echte Zählung lebender Soldaten, Optik), ConquestRules (Punkte je Sekunde, Sieg bei 300, nur einmal, Ausschalten, eigenständiger Überlebender), ObjectiveHud (Texte, Punkte, Ende-Anzeige, Pause) |
| `integration/test_enemy_ai.gd` | 25 | SquadAI-Zustände und Übergänge, Rückzugsschwellen (8 und 12 Mann), Sammeln 40 s, zu schwache Trupps, EnemyCommander (Feuer und Bewegung, Angriffsbahnen), CoverBoundSelector (Ziel in Reichweite, Anmarsch 70 m, Deckung 12–45 m mit 8 m Fortschritt, Gefahr, besetzte Deckung, offenes Feld 30 m, Deckung in der Nähe) |
| `integration/test_soldier_separation.gd` | 10 | Radien im Stand und Lauf, nur seitlich an Stehenden vorbei, Stockwerke, Gefallene, Deckung, Höchstgeschwindigkeit, Trupp ohne Überlappung |
| `unit/test_moving_fire.gd` | 7 | MOVING_FIRE vollständig, MG nur im Stand, Faktoren je Gattung, moving_range, MP am besten, Gewehr ca. 100 m |
| `integration/test_target_selection.gd` | +3 | Zielwahl in Bewegung bis moving_range, im Stand volle Reichweite, MG in Bewegung ohne Ziel |
| `system/test_conquest_map.gd` | 9 | Start an den Markern, Flagge am Marker und auf dem Netz, gleich weit zur Flagge, genug Deckung im Radius, Regeln und Anzeige verbunden, KI führt beide Trupps, KI rückt vor, Hilfefenster, Marker wie in karte.json |
| `system/test_controls_and_hud.gd` | +4 | Einzel-Icon (erscheint, Klick und Shift-Klick, verschwindet beim Eingliedern und Tod, nicht für Gegner) |
| `unit/test_help_text.gd` | 5 | Hilfetext passt zu Radius, Punkten, Sichtweiten, Gewehr in Bewegung, Wurfweite und Tasten |
| `unit/test_graphics_contracts.gd` | +3 | Fahne: Vertrag, Tuchhöhe, Farbe |
| `integration/test_audio_events.gd` | +3 | Flaggen- und Rundenend-Klänge vorhanden und richtig zugeordnet |
| `integration/test_nav_tiles.gd` | +1 | nav_ready erst, wenn jede Kachel abfragbar ist (N2) |
| Unentschieden | +4 | beide Seiten zugleich ausgelöscht: match_ended(−1, draw), keine Punkte danach, HUD "Unentschieden", Ton weder Sieg noch Niederlage |

Außerdem von Hand geprüft: Ein Neubau mit `tools/map_builder/build_map.py` aus `maps_src/test_map` ergibt Byte für Byte die eingecheckte Szene und das Gelände.

## Befunde

Bestätigt behoben: G1, G2, N1, A1 (Runde 5). K2 (Runde 5) ist durch N2 erklärt.

### Mittel
- **N2 (Gameplay-Logic, `scripts/world/nav_region.gd`, `_apply_tile`).** `nav_ready` kommt direkt nach dem Zuweisen der letzten Kachel, bevor der NavigationServer sie übernommen hat. Beim Signal fehlte auf der Karte der Streifen x > 300 m, in einer frischen Welt das ganze Netz. Vorschlag: auf `NavigationServer3D.map_changed` warten. Test: `test_nav_ready_means_every_tile_is_queryable`.
- **K4 (Terrain-Builder).** 23 hohe Graben-Deckungen ohne Wand in Blickrichtung (meist in eine Sappe oder einen Ausgang gerichtet); ein Stehender ist dort ungedeckt. Test: `test_trench_wall_in_front_of_fire_positions`.
- **P1 (Graphics-Modelling, offen seit Runde 5).** `pixel_fx.gd:129`. Tests: `test_pixel_fx.gd`.
- **F1 (Audio-Design, offen seit Runde 4).** Stimmen für run, stop, rejoin fehlen.

### Niedrig
- **K3 (Terrain-Builder).** FlagCover verdoppelt die Deckungspunkte von Sandbags8–11 (8 Paare). Test: `test_cover_points_valid`.
- **K5 (Terrain-Builder).** Cover157 (0,26 m) und Cover213 (0,32 m) kaum vertieft. Test: `test_trench_floor_about_1_2_m_below_ground`.
- **K1 (offen).** Fence46 und Fence93 nicht am Boden. Test: `test_destructibles_valid`.
- **H1 (Gameplay-Logic).** Taste R (Eingliedern) fehlt im Hilfetext. Test: `test_help_lists_the_player_keys`.
- Hinweise ohne Test: gleichzeitiges Ausschalten beider Seiten ergibt immer Sieg Sowjetisch; `SoldierSeparation._tie_breaker` ist nicht gegenläufig.

## Gegenprüfung nach den Korrekturen (Branch-Stand 51b445b)

Behoben und grün: N2 und H1 (Gameplay-Logic, dazu Unentschieden und gegenläufiger Tie-Breaker), K1, K3, K4, K5 (Terrain-Builder, FlagCover entfällt, 265 Grabenplätze), P1 (Graphics-Modelling), F1 (Audio-Design). Der Flaggen-Test verlangt kein FlagCover mehr, nur mindestens vier Deckungsplätze im Radius.

Zwischendurch gefunden und behoben: **A2 (Audio-Design, `game_event_sound_mapper.gd`, `_on_match_ended`).** Beim Unentschieden (winner −1) spielte die Niederlagen-Fanfare. Test: `test_draw_plays_neither_victory_nor_defeat`.

Endstand (Branch-Stand 6c660aa): **758 Tests, 757 grün, 0 rot, 1 übersprungen.** Keine offenen Befunde aus Runde 6.
