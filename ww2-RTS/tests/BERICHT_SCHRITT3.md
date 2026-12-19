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
