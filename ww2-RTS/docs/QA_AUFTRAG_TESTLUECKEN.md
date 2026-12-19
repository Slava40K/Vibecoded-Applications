# QA-Auftrag: Testlücken schließen und Tests ausführen

Stand: 19.12.2026, erstellt auf dem Linux-Rechner. Für den Agenten „Testing-QA".

**Auftrag des Nutzers (19.12.2026, ausdrücklich):** Fehlende Tests schreiben und alle Tests ausführen. Fallen dabei Fehler auf, behebt sie der zuständige Agent (Gameplay-Logic, Graphics-Modelling oder Audio-Design), danach Nachtest.

**Wo ausführen:** auf einem Rechner mit Godot 4.8. Auf dem Linux-Rechner fehlte Godot am 19.12.2026, deshalb wurde dieser Auftrag dort nur vorbereitet.

**Wie die Lücken ermittelt wurden:** rein statisch, ohne Godot. Für jede Klasse unter `scripts/` wurde gezählt, wie oft ihr Name und ihre öffentlichen Methoden in `tests/` vorkommen. „Nicht erwähnt" heißt nicht zwingend „ungetestet" (indirekte Abdeckung ist möglich), und kein einziger Test ist für diese Analyse gelaufen. Prüfe die Liste beim Schreiben gegen den Code.

## Ausgangslage

- Letzter Testlauf laut `tests/BERICHT_SCHRITT3.md`, Runde 3: 276 Tests, 275 grün, 1 rot (S1).
- Die Testdateien wurden zuletzt am 19.12.2026 um 19:24 geändert. Danach kamen ohne neue Tests: Sichtsystem (19:48), Befehlsleiste und Trupp-Icons (20:17), Animationen am Soldatenmodell (20:21), Einzelbefehle und eigenständige Soldaten (20:34).
- Spezifikation für alle Tests: `docs/ARCHITEKTUR.md` und die Verträge in `HANDOFF.md`.

## Schritt 0: Bestand ausführen

Alle vorhandenen Tests einmal laufen lassen und das Ergebnis als Ausgangswert festhalten, bevor du etwas änderst.

## Schritt 1: Veraltete Tests an die geänderte Spezifikation anpassen

Drei Testdateien (zusammen 33 Tests) greifen auf Namen zu, die es seit dem Sichtsystem nicht mehr gibt. Vermutlich laden diese Dateien gar nicht mehr.

| Datei | Verwendet | Gibt es nicht mehr in |
|---|---|---|
| `tests/integration/test_target_selection.gd` | `visibility_range_of`, `REVEAL_TIME` | `NearestVisibleTargetSelector` |
| `tests/integration/test_qafix1_regression.gd` | `visibility_range_of` | `NearestVisibleTargetSelector` |
| `tests/unit/test_weapons.gd` | `SIGHT_RANGE`, `FIRING_VISIBILITY` | `NearestVisibleTargetSelector` |

Das ist eine geänderte Spezifikation, kein Fund im Spielcode: Die Sichtweiten stehen jetzt in `VisionConfig` (stehend 400 m, hockend 200 m, liegend 80 m, × 1,25 laufend, × 0,6 in Deckung, Mündungsfeuer 4 s bis 500 m), die Reichweite berechnet `RealisticDetection.max_reach`. Die Zielwahl wählt nur noch Gegner, die der eigene Trupp laut `SquadKnowledge` gerade sieht. Tests mit den alten Werten (250 m, × 0,45, × 0,7, × 1,6) passt du an die neue Vorgabe an und nennst das im Bericht. Bleibt nach der Anpassung ein Test rot, ist es ein Fund.

## Schritt 2: Fehlende Tests schreiben

Reihenfolge nach Risiko. „Zuständig" nennt den Agenten, der Funde behebt.

### A. Sichtsystem (hoch, zuständig: Gameplay-Logic)

Kein Test erwähnt `VisionService`, `VisionConfig`, `Contact`, `SquadKnowledge`, `RealisticDetection`, `FogOfWar` oder das Signal `enemy_spotted`.

- Unit `RealisticDetection`: `max_reach` je Haltung, laufend, in Deckung, Deckel bei 500 m. `detection_chance`: sicher bis 30 % der Reichweite, linear fallend auf 10 % an der Grenze, 0 dahinter, 0 bei Restsicht unter 10 %. `tracking_reach` = 1,5-fach, gedeckelt.
- Unit `Contact` und `SquadKnowledge`: `report_seen` meldet nur eine neue Sichtung als neu. Kontakt verfällt nach 1 s ohne Sichtung, letzte Position bleibt 30 s. Verhalten bei gefallenem und bei freigegebenem Gegner.
- Integration `LineOfSight.visibility_between`: Baum lässt 50 % durch, Zaun 85 %, mehrere multiplizieren sich, unter 10 % gesperrt, Gelände und Gebäude sperren ganz, symmetrisch von Auge zu Auge.
- Integration `VisionSystem`: 4 Prüfungen je Soldat und Sekunde, `now()` zählt Physikschritte, was ein Soldat sieht, weiß der ganze Trupp, `enemy_spotted` genau einmal je neuer Sichtung, Mündungsfeuer verrät 4 s lang, `is_known_to_faction`, austauschbares Modell über `set_detection_model`.
- Integration `FogOfWar`: Ungesehene Gegner sind ausgeblendet und über `UnitPicker.enemy_squad_at` nicht anklickbar, gesehene sichtbar, F8 schaltet nur im Debug-Build.
- System: Beim Start sehen sich beide Seiten auf rund 255 m noch nicht.

### B. Einzelbefehle und eigenständige Soldaten (hoch, zuständig: Gameplay-Logic)

Kein Test erwähnt `SoldierOrderAdapter`, `RejoinCommand`, „detach" oder „rejoin".

- `SoldierOrderAdapter`: Jeder Einzelbefehl macht den Soldaten eigenständig. Alle `receive_*` einzeln.
- `Squad`: `set_member_detached`, `attached_soldiers`, `detached_soldiers`, `execute_rejoin`, `execute_member_move`. Truppbefehle (Bewegen, Haltung, Halt, Feuermodus, Angriff) gehen nur an nicht eigenständige Soldaten. Ein eigenständiger Soldat behält Position, Haltung, Feuerbefehl und Ziel. `get_center()` bezieht sich auf die nicht eigenständigen.
- `SelectionModel`: `select_soldier_only`, `toggle_soldier`, `set_selection`, Auflösen eines ganz gewählten Trupps in Einzelsoldaten bei Shift, `rejoin_members_of_selected_squads`, `has_members_of`, verschachteltes `OrderGroup` aus `as_order_receiver()` (Abstand 18 m zwischen Trupps, 2,5 m zwischen Einzelsoldaten).
- Auswahlrahmen: Liegen alle nicht eigenständigen Soldaten eines Trupps im Rahmen, wird der Trupp gewählt, sonst die Soldaten einzeln; eigenständige immer einzeln.
- Randfälle: eigenständiger Soldat fällt, letzter nicht eigenständiger fällt, freigegebener Soldat in der Auswahl, Eingliedern eines Gefallenen.

### C. Rennen und Halt (hoch, zuständig: Gameplay-Logic)

Kein Test erwähnt `run` oder `is_running`.

- `MoveCommand` mit `run = true`: Befehlsart `run`, 4,5 m/s statt 3,0 m/s, aufrecht, schießt unterwegs nicht, Rennen endet bei Ankunft, Verwundete langsamer.
- `StopCommand` und `Soldier.halt`: Marsch bricht ab, nur reservierte Deckung wird freigegeben, besetzte bleibt.
- `GameEvents.order_issued` meldet `run`, `stop` und `rejoin`.
- Modell-Hooks `set_running`, `set_aiming`, `play_reload` werden nur aufgerufen, wenn das Modell sie anbietet (Attrappe ohne diese Methoden darf keinen Fehler auslösen).

### D. Steuerung und HUD (mittel, zuständig: Gameplay-Logic)

- `PlayerController`: `request_stance`, `request_toggle_hold_fire`, `request_rejoin`, `request_stop`, `request_attack`, wartender Befehl (`request_pending_order`, `cancel_pending_order`, `get_pending_order`): Angriff wartet auf Linksklick, Rechtsklick oder Esc bricht ab.
- Eingaben: Doppel-Rechtsklick rennt, Doppelklick wählt nur den Soldaten, R gliedert ein, H hält das Feuer.
- `CommandBar`: Jeder Knopf löst die passende `request_*`-Methode aus.
- `SquadIconLayer` und `SquadIcon`: Icons über eigenen Trupps, Rauten nur über gesehenen Feinden, Hervorhebung (keine, teilweise, ganz), Klick wählt den Trupp, Rechtsklick auf Feind-Icon greift an.
- `UnitPicker`: `soldier_at`, `squad_at`, `squads_in_rect`, `soldiers_in_rect`.

### E. Bewegung (mittel, zuständig: Gameplay-Logic)

- `SoldierMotor` direkt: `set_destination`, `compute_velocity`, `stop`, Signale `arrived` und `stuck`.
- `SoldierMovingState` direkt (bisher nur indirekt).
- Offener Fund S1 aus Runde 3: verwundeter, kriechender Soldat bleibt an einer 0,3-m-Stufe hängen (`test_all_movement_speeds_climb_step`). Prüfen, ob er noch rot ist.

### F. Audio (mittel, zuständig: Audio-Design)

Für `scripts/audio/` (16 Dateien) gibt es keinen einzigen Test. Headless läuft Godot ohne Tonausgabe: Getestet wird die Logik, nicht der Klang.

- Unit `DelayedSoundQueue`: Reihenfolge von `push` und `pop_due`, `clear`, `size`.
- Unit Schallausbreitung: `AcousticPropagation` (Verzögerung 0 bis 25 m, darüber Entfernung / 343 m/s; nahe Schicht voll bis 40 m und ab 220 m stumm, ferne Schicht umgekehrt; dazwischen gleiche Gesamtleistung, also nah² + fern² = 1), `InstantPropagation`, `SoundPropagation.gain_to_db` mit Grenzwert `SILENT_DB`.
- Unit `SoundLibrary` und `SoundLibraryBuilder`: Ordnerpfad wird zur Kennung, Varianten je Ordner, Presets, nur Dateien mit den Endungen wav, ogg, mp3, leerer Ordner ergibt keinen Klang.
- Unit `VoicePool`: Obergrenzen (48 Stimmen 3D, 8 Stimmen 2D), `release_all`, `get_active_3d_count`.
- Unit `GameEventSoundMapper`: `bind` überspringt fehlende Signale ohne Fehler und liefert die Namen der verbundenen, `language_of` je Partei, Todesschrei-Chance mit festem Seed.
- Unit `FootstepMonitor`: Hörweite, Mindesttempo, Kriechen statt Schritt im Liegen.
- Vertrag: Jede im Code verwendete Klang-Kennung existiert als Ordner unter `assets/audio/`. Jede Datei unter `assets/audio/` ist durch einen Eintrag in `assets/audio/LIZENZEN.md` abgedeckt. F9 und F10 wirken nur im Debug-Build.

### G. Grafik-Verträge (mittel, zuständig: Graphics-Modelling)

- `TerrainData.height_at` und `Terrain.height_at`: Interpolation zwischen Rasterpunkten, Kartenrand, außerhalb der Karte. Übereinstimmung mit einem senkrechten Strahl gegen die Kollision, ausdrücklich auch auf ganzzahligen x/z-Koordinaten (Hinweis aus Runde 3).
- Gelände-Vertrag aus `HANDOFF.md`: Dorf, Straßen, Spawnzonen und Grabenlinien eben auf y = 0, Hänge höchstens 40°, Grabensohle y = −1,2.
- `SoldierModel`: `build` für beide Parteien und alle sechs Waffen ohne Fehler. Alle Vertragsmethoden vorhanden (`update_pose`, `set_running`, `set_aiming`, `play_reload`, `play_fire`, `play_hit`, `play_death`, `get_muzzle_position`). Mündung endlich und vor dem Modell (−Z). `update_pose` für alle Haltungen, `play_death` ohne Folgefehler.
- `CombatEffects` (Platzhalter): reagiert auf `shot_fired`, `bullet_path`, `bullet_impact` ohne Fehler.

### H. Kleinere Lücken (niedrig, zuständig: Gameplay-Logic)

- `OrderGroup.receive_stop` und `receive_rejoin`, dieselben Methoden an `SquadOrderAdapter`.
- `StopCommand` und `RejoinCommand`: `describe`, `get_order_kind`.
- `Squad.set_formation`, `set_cover_selection` (Strategie wirklich austauschbar).
- `ScreenRaycaster.cast`, `EdgeScroller.get_input`, `SelectionRing`, `SquadRegistry` direkt.
- `InputSetup`: Jede in `README.md` genannte Taste hat eine Aktion.

## Schritt 3: Ausführen und berichten

- Alle Ebenen ausführen, bei Auffälligkeiten dreimal wiederholen.
- Ergebnis als „Runde 4" an `tests/BERICHT_SCHRITT3.md` anhängen oder als neuer Bericht `tests/BERICHT_SCHRITT4_VORBEREITUNG.md`, im bisherigen Format (Hoch, Mittel, Niedrig, Fragen zur Spezifikation).
- Bei jedem Fund den zuständigen Agenten nennen.

## Schritt 4: Beheben und nachtesten

Die Hauptsitzung gibt die Funde an den zuständigen Agenten. Nach der Korrektur laufen alle Tests erneut. Rote Tests werden nicht abgeschwächt.

## Bereits bekannt und offen

- Balancing: 20:0 bzw. 20:1 Gefallene zugunsten der Verteidiger im 3-Minuten-Gefecht. Entscheidung des Nutzers steht aus; nach dem Sichtsystem neu messen.
- S1 (siehe E).
