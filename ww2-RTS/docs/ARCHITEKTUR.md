# Architektur der Spiellogik

Stand: 20.12.2026 (Schritt 4: Flagge und Gegner-KI). Zuständig: Agent „Gameplay-Logic“.

Der Code folgt den OOP-Prinzipien Kapselung (private Felder mit `_`, Zugriff nur über Methoden oder schreibgeschützte Eigenschaften), Einzelverantwortung (eine Aufgabe pro Klasse), Offen-Geschlossen (neue Verhaltensweisen als neue Unterklassen statt als Änderung) und Programmieren gegen Schnittstellen (abstrakte Basisklassen mit `@abstract`, ab Godot 4.5). Jede Klasse, Methode, Eigenschaft und jedes Signal hat einen `##`-Dokumentationskommentar; im Godot-Editor erscheint er in der Hilfe (F1 → Klassenname) und als Tooltip.

## Entwurfsmuster (GoF) im Überblick

| Muster | Wo | Wozu |
|---|---|---|
| **State** | `SoldierState` mit `SoldierIdleState`, `SoldierMovingState`, `SoldierInCoverState`, `SoldierDeadState`; `SoldierStateMachine` | Verhalten des Soldaten hängt vom Zustand ab. |
| **Strategy** | `FormationStrategy` → `LineFormation`; `CoverSelectionStrategy` → `ScoredCoverSelection`; `HitChanceModel` → `RealisticHitChance`; `TargetSelector` → `NearestVisibleTargetSelector`; `DetectionModel` → `RealisticDetection` | Aufstellung, Deckungsbewertung, Trefferchance, Zielwahl und Entdecken austauschbar. |
| **Command** | `UnitCommand` → `MoveCommand` (gehen/rennen), `StanceCommand`, `AttackCommand`, `FireModeCommand`, `StopCommand`, `RejoinCommand`; Invoker `CommandInvoker`; Receiver `OrderReceiver` | Spieler und (ab Schritt 4) KI nutzen dieselben Befehle; Protokoll, später Warteschlangen. |
| **Composite** | `OrderReceiver` (Component), `SquadOrderAdapter` und `SoldierOrderAdapter` (Leaf), `OrderGroup` (Composite, verschachtelt: Trupps und eine enger gefächerte Gruppe einzelner Soldaten) | Ein Befehl an einen Soldaten, einen oder mehrere Trupps funktioniert gleich. |
| **Adapter** | `SquadOrderAdapter`, `SoldierOrderAdapter` | `Squad` ist ein `Node3D` und kann nicht zusätzlich von `OrderReceiver` erben. |
| **Abstract Factory** | `FactionFactory` → `GermanFactory`, `SovietFactory` | Soldaten mit passender Partei und Bewaffnung je Rolle. |
| **Template Method** | `FactionFactory.create_soldier`, `Destructible.knock_down` (Hooks `_play_fall`, `_on_fallen`) | Fester Ablauf, anpassbare Einzelschritte. |
| **Builder** | `SquadBuilder` (Director: `GameSetup`) | Trupps Schritt für Schritt mit Standardwerten bauen. |
| **Flyweight** | `WeaponData`, verwaltet von `Weapons`; extrinsischer Zustand im `WeaponHandler` je Soldat | Jeder Waffentyp existiert einmal und wird von allen Soldaten geteilt. |
| **Prototype** | `OrderMarker.create_prototype` / `spawn_copy`; Vorlagen in `CombatEffects` | Markierung und Effekte einmal bauen, für jede Verwendung kopieren. |
| **Mediator** | `PlayerController` | Verbindet Auswahl, Picking, Strahltests, Auswahlrahmen, Befehle, Markierung, Befehlsleiste (`CommandBar`) und Trupp-Icons (`SquadIconLayer`). |
| **Observer** | Signale: `GameEvents`, `SquadRegistry`, `SelectionModel.changed`, `Squad.roster_changed`, `SoldierMotor.arrived` u. a. | Lose Kopplung; Oberfläche aktualisiert sich nur bei Änderungen. |
| **State** (KI) | `SquadAIState` mit `SquadAIAdvanceState`, `SquadAICaptureState`, `SquadAIHoldState`, `SquadAIRetreatState`; Kontext `SquadAI` | Verhalten eines KI-Trupps hängt von der Lage ab. |
| **Strategy** (KI) | `BoundSelector` → `CoverBoundSelector` | Wohin der nächste Sprung geht, austauschbar. |
| **Singleton** | Autoloads `InputSetup`, `GameEvents`, `SquadRegistry`, `CombatEffects`, `VisionService` (`VisionSystem`) | Genau eine globale Instanz je Dienst. |

## Ablauf eines Bewegungsbefehls

1. `PlayerController` erkennt Rechtsklick (über `DragGesture` und `ScreenRaycaster`).
2. Er erzeugt ein `MoveCommand` und übergibt es mit `SelectionModel.as_order_receiver()` (ein `OrderGroup`) an den `CommandInvoker`.
3. `OrderGroup` fächert das Ziel je Trupp seitlich auf und ruft `SquadOrderAdapter.receive_move` auf.
4. `Squad.execute_move` fragt `ScoredCoverSelection` nach Deckung und `LineFormation` nach Formationsplätzen, ordnet über `SlotAssignment` die Soldaten zu.
5. `Soldier.move_to` reserviert die Deckung (`CoverReservation`) und wechselt in `SoldierMovingState`.
6. `SoldierMotor` meldet `arrived`; der Zustand wechselt zu `SoldierInCoverState` oder `SoldierIdleState`.

Soldaten kollidieren nicht miteinander (sie würden sich in Grabenrampen und Türen verkeilen). Damit sie trotzdem nicht ineinander stehen, ergänzt `SoldierSeparation` jede Bewegung um ein Ausweichen: Laufende weichen Kameraden unter 0,9 m aus, an Stehenden nur seitlich vorbei (nie zurück, damit niemand hängen bleibt), hinter Laufenden bremsen sie ab. Stehende rücken bei Überlappung unter 0,6 m langsam zur Seite; Soldaten in Deckung und Gefallene bleiben stehen. Haltung und Animation richten sich weiter nach der gewollten Bewegung.

## Kampf (Schritt 3)

Jeder Soldat hat ein `SoldierCombat`. Alle 0,5 s wählt der `NearestVisibleTargetSelector` den nächsten Gegner, den der eigene Trupp gerade sieht (siehe „Sicht“), der in Waffenreichweite ist und zu dem der Schütze selbst eine Sichtlinie hat; der befohlene Zieltrupp hat Vorrang. Danach zielt der Soldat kurz und feuert, sobald der `WeaponHandler` es erlaubt (Schussabstand, Feuerstöße, Nachladen). Der `ShotResolver` würfelt mit der Chance aus `RealisticHitChance`:

- Grundgenauigkeit der Waffe × Entfernungsfaktor. Jede Waffe hat eine wirksame Reichweite (`effective_range`) und eine größte Reichweite (`max_range`). Bis zur wirksamen Reichweite sinkt der Faktor sanft von 1,0 auf 0,5, danach exponentiell bis 0,04 bei der größten Reichweite, darüber 0. Werte: Kar98k/Mosin 225/500 m, MP40/PPSh-41 50/120 m, MG34 300/800 m, DP-28 275/800 m (`scripts/data/weapons.gd`). Grundgenauigkeit: Gewehre 0,18, MP40 0,17, PPSh-41 0,15, MGs 0,06 je Kugel.
- Schütze: liegend 1,2, hockend 1,0, stehend 0,8; verwundet × 0,6; niedergehalten bis × 0,4
- Schießen in Bewegung hängt von der Waffengattung ab (`Weapons.MOVING_FIRE`, je Waffe überschreibbar): MGs schießen nur im Stand. MPs im Gehen × 0,35, im Rennen × 0,15, bis zur wirksamen Reichweite. Gewehre im Gehen × 0,1, im Rennen × 0,03 und nur bis 45 % der wirksamen Reichweite (rund 100 m). Werte für Pistolen (0,3/0,12) und Schrotflinten (0,4/0,2) stehen bereit. Wer nicht schießen darf, sucht in Bewegung kein Ziel (`Soldier._physics_process`), die Zielwahl begrenzt die Entfernung (`WeaponData.moving_range`).
- Ziel: stehend 1,0, hockend 0,7, liegend 0,4; laufend × 0,9
- Deckung, die zum Schützen zeigt: × (1 − protection)

Ein Treffer tötet mit 50 % Wahrscheinlichkeit, sonst ist der Soldat verwundet (langsamer, ungenauer); der zweite Treffer tötet. Ein Fehlschuss fliegt seitlich vorbei, schlägt im Gelände ein und hält das Ziel und Soldaten im Umkreis von 3 m nieder (`Suppression`). Niedergehaltene gehen eine Haltung tiefer, ab 0,9 (festgenagelt) schießen sie nicht mehr und gehen auch gegen einen Haltungsbefehl des Spielers eine Stufe tiefer. Bäume fangen Kugeln zu 70 %, Zäune zu 30 % ab. Zäune fallen nach 10 Treffern, Bäume nach 60, Zäune auch beim Dagegenlaufen.

Deckung wird nicht geometrisch, sondern über `CoverPoint.protection` berechnet: Hindernisse im Umkreis von 2,5 m um Soldaten in Deckung ignoriert der Strahltest. So schießen Soldaten über Grabenwand und Sandsäcke, sind aber trotzdem geschützt.

## Handgranaten

- `Grenades` / `GrenadeData` (Flyweight wie die Waffen): Wehrmacht Stielhandgranate 24 (Zünder 4,5 s, Wurfweite 35 m, Todesradius 3 m, Splitter bis 9 m), Rote Armee F-1 (3,8 s, 30 m, 4 m, 12 m).
- `SoldierGrenadier` (je Soldat, neben `SoldierCombat`): eine Granate. Jede Sekunde prüft er, ob ein Gegner in 8 m (Todesradius plus 5 m) bis zur Wurfweite steht, dessen Position der Trupp kennt (gesehen oder kürzlich verloren). Bevorzugt die Stelle mit den meisten Gegnern, wirft nicht bei Kameraden nahe dem Ziel und nur bei freier Flugbahn. Pro Trupp höchstens ein Wurf alle 6 s (`Squad.claim_grenade_throw`). Gestreut wird mit 1 m plus 6 % der Entfernung, mehr bei Niederhaltung und verlorenem Kontakt. Während des Wurfs (1 s) schießt der Soldat nicht.
- `Grenade` (RigidBody3D, Ebene 0): Wurfparabel unter 40°, prallt ab, rollt kurz aus. Beim ersten Aufschlag `grenade_landed`, dann warnt `GrenadeAlarm` alle Soldaten im Gefahrenbereich, die die Stelle sehen (oder näher als 3 m sind). Nach 0,3 bis 0,9 s Schrecksekunde suchen sie Deckung (`GrenadeEscape`): bleiben, wenn sicher, sonst nächster sicherer Deckungsplatz, sonst weg aus dem Splitterradius, sonst hinwerfen. Der bisherige Befehl ist damit beendet.
- `GrenadeBlast`: unter 1 m waagerecht tot, mit 75 % reißen 1 bis 3 Körperteile ab (`SoldierModel.dismember`, `soldier_dismembered`); im Todesradius tot mit 85 %, sonst verwundet; bis zum Splitterradius Splittertreffer mit fallender Chance (Liegende 40 %, Hockende 75 % Fläche). Gelände, Gräben und Mauern schützen ganz, Bäume und Zäune halb. Niederhaltung bis zum 1,6-fachen Splitterradius. Bäume und Zäune in 3 m fallen um. Die Splitter treffen jede Partei.

## Flagge und Punkte

- `CapturePoint` (`scripts/objectives/`, angelegt von `GameSetup` am Marker `SpawnPoints/Flag`, sonst bei (0, 0, 0)): Viermal je Sekunde werden lebende Soldaten im waagerechten Radius 15 m (höchstens 6 m Höhenunterschied) gezählt. Ist nur eine Partei da, wandert die Kontrolle (−1 sowjetisch … +1 deutsch) zu ihr: 20 s von neutral bis ganz erobert mit einem Soldaten, je weiterem Soldaten 25 % schneller (bis 4). Erst wird die gegnerische Flagge neutralisiert, dann die eigene gehisst. Sind beide Parteien da, ist sie umkämpft und die Kontrolle steht still. Signale `owner_changed`, `contested_changed`, global `GameEvents.flag_captured(faction, position)` (−1 = neutralisiert) und `flag_contested(contested, position)`. Optik: `res://scenes/objectives/flag.tscn` mit `set_owner_faction(int)` und `set_progress(float)` (Graphics), sonst Platzhalter-Mast.
- `ConquestRules` (Kind von `GameSetup`): Wer die Flagge hält, bekommt 1 Punkt je Sekunde; 300 Punkte gewinnen (`GameSetup.score_to_win`). Wer keine lebenden Soldaten mehr hat, verliert sofort; fallen beide Seiten im selben Bild, endet die Runde unentschieden. Ende: `GameEvents.match_ended(winner, reason)` mit `&"score"`, `&"elimination"` oder `&"draw"` (dann `winner` = −1).
- `ObjectiveHud` (oben in der Mitte): Halter oder „umkämpft“, Anwesende beider Seiten, Kontrollbalken, Punktebalken; am Ende „Sieg“, „Niederlage“ oder „Unentschieden“, das Spiel hält an, „Neu starten“ lädt die Karte neu.

## Gegner-KI (Schritt 4)

Die KI spielt nach denselben Regeln wie der Spieler: Sie gibt nur Marsch- und Haltungsbefehle (`Squad.execute_move`, `execute_stance`); schießen und Granaten werfen die Soldaten selbst. Sie weiß nur, was ihre Trupps sehen oder kürzlich gesehen haben (`SquadKnowledge`), dazu Ort und Halter der Flagge (zeigt das HUD auch dem Spieler).

- `EnemyCommander` (Kind von `GameSetup`, startet nach der Wegfindung plus 5 s): führt alle Gegner-Trupps. Jeder Trupp bekommt eine eigene Angriffsbahn (20 m seitlich versetzt, Ziel innerhalb des Flaggenradius), damit die Trupps nicht in dieselbe Deckung drängen. Feuer und Bewegung: Kennt irgendein Trupp Gegner, springt immer nur ein Trupp, die anderen geben aus der Deckung Feuerschutz (`may_bound`).
- `SquadAI` je Trupp, entscheidet jede Sekunde über ihren Zustand:
  - **Vorrücken**: Weit von der Flagge (über 150 m) und ohne Feindkontakt Anmarsch auf gerader Linie in Abschnitten bis 70 m (Enden nicht in Gräben oder Stellungen). Sonst Sprünge von Deckung zu Deckung (`CoverBoundSelector`: 12 bis 45 m, mindestens 8 m näher am Ziel, bevorzugt Gruppen freier Deckungsplätze, guten Schutz, Ausrichtung zur Bedrohung, Nähe zur eigenen Bahn; Abzug näher als 25 m an bekannten Gegnern). Nach jedem Sprung sichern: 1 s ohne Kontakt, 6 bis 10 s im Gefecht. Im Gefecht gehen sie geduckt, kurze Sprünge bis 35 m rennen sie. Unter Feuer (mittlere Niederhaltung ab 0,3 oder Verluste) im Sprung oder ohne Deckung: sofort beste Deckung im Umkreis von 30 m, 8 s Pause. Wer im Gefecht ohne Deckung steht, hockt, unter Feuer liegt er.
  - **Flagge einnehmen** (ab 25 m vor dem Radius): in den Radius, Deckungsplätze dort werden besetzt; alle 15 s neu, falls Soldaten draußen sind.
  - **Flagge halten**: in Deckung bleiben, Feuer erwidern; geht sie verloren oder wird umkämpft, wieder einnehmen.
  - **Rückzug**: hat der Trupp seit dem letzten Sammeln die Hälfte verloren oder weniger als 4 Soldaten, rennt er zu seinem Grabenplatz (`EnemyPosition1/2`), sammelt 40 s und rückt dann wieder vor, wenn er noch mindestens 4 Soldaten hat.
- Startaufstellung mit KI: Gegner beginnen an `EnemySquad1/2` (gleich weit zur Flagge wie der Spieler). `GameSetup.enemy_start_in_trench` stellt sie wie früher in den Graben, `enemy_ai_enabled = false` schaltet die KI ab.

## Sicht (Sichtsystem)

Alle Werte stehen in `scripts/data/vision_config.gd` (`VisionConfig`), der Code in `scripts/vision/`.

1. **Sichtlinie** (`LineOfSight.visibility_between`): Strahl vom Auge des Betrachters zum Auge (Kopf) des Ziels, also symmetrisch: Wer über die Brustwehr schaut, ist auch zu sehen. Gelände (Hügel, Grabenwände) und Gebäude sperren ganz. Jeder Baum lässt 50 % Sicht durch, jeder Zaun 85 %, mehrere multiplizieren sich; unter 10 % gilt die Linie als gesperrt. Harte Obergrenze 120 m.
2. **Entdecken** (`RealisticDetection`): Reichweite = Haltung des Ziels (stehend 85 m, hockend 40 m, liegend 17 m) × 1,25 wenn es läuft × 0,6 in Deckung × Restsicht der Linie. Bis 30 % dieser Reichweite wird sicher entdeckt, danach sinkt die Chance je Prüfung linear auf 10 % an der Grenze. Mündungsfeuer verrät den Schützen 4 s lang bis 120 m (× Restsicht).
3. **Verfolgen**: Ein entdecktes Ziel bleibt bekannt, solange die Sichtlinie besteht und es näher als das 1,5-Fache der Reichweite ist. Ohne neue Sichtung verfällt der Kontakt nach 1 s; die letzte Position merkt sich der Trupp 30 s (`SquadKnowledge.last_known_positions`, für Schritt 4 und spätere Marker).
4. **Lagebild je Trupp** (`SquadKnowledge`, `Squad.get_knowledge()`): Was ein Soldat sieht, weiß der ganze Trupp. Neue Sichtungen meldet `GameEvents.enemy_spotted(spotter_squad, enemy, position)`.
5. **Ablauf und Leistung** (`VisionSystem`, Autoload `VisionService`): Alle lebenden Soldaten stehen in einer Runde, pro Physikschritt kommt nur der Anteil dran, der 4 Prüfungen je Soldat und Sekunde ergibt. Strahlen nur für Ziele, die nach Entfernung überhaupt entdeckbar wären. Die Zeit (`VisionService.now()`) zählt Physikschritte.
6. **Nebel des Krieges** (`FogOfWar`, von `GameSetup` angelegt): Gegner, die gerade kein Spieler-Trupp sieht, werden ausgeblendet und lassen sich nicht anklicken (`UnitPicker.enemy_squad_at`). Im Debug-Build schaltet F8 den Nebel aus und ein.

Startaufstellung (`GameSetup`): Die Positionen kommen aus den Markern der Karte unter `SpawnPoints` (`PlayerSquad1/2`, `EnemyPosition1/2`, Rückfall `EnemySquad1/2`); die Blickrichtung ist die lokale −Z des Markers. Fehlen die Marker, gelten feste Rückfallpunkte. Spieler-Trupps beginnen hockend, die Gegner sitzen sofort auf ihren Grabenplätzen (`Soldier.settle_at_destination`).

Wegfindung (`NavRegion`): Das Netz wird in Kacheln von 100 × 100 m gerechnet (Karte 1000 × 1000 m = 100 Kacheln). Die Kollisionsgeometrie unter dem Knoten `Navigation` wird einmal eingelesen, danach rechnen mehrere Hintergrund-Threads je eine Kachel (`filter_baking_aabb` plus 1 m Rand, den `border_size` wieder abschneidet, damit die Kanten exakt passen). Jede Kachel ist ein eigener `NavigationRegion3D`; der NavigationServer verbindet sie. `nav_ready` kommt erst, wenn der NavigationServer jede Kachel übernommen hat (je Kachel wird der Mittelpunkt des mittleren Polygons auf der Karte gesucht), damit Wegsuchen beim Signal schon das ganze Netz finden. Fällt ein Baum oder Zaun, meldet `Destructible` über `GameEvents.world_geometry_changed_at(area)` den Bereich, und nur die berührten Kacheln werden neu gerechnet. `GameEvents.world_geometry_changed` rechnet weiterhin alles neu. Soldaten-Agenten durchsuchen bis zu 100.000 Polygone, damit auch Wege quer über die Karte gefunden werden (Godot-Standard 4096 reicht dafür nicht).

Weitere Regeln (seit den QA-Korrekturen): Kugeln und Sicht werden ab Augenhöhe geprüft, nicht ab der Mündung. Nie wird auf die eigene Partei geschossen, auch nicht per Angriffsbefehl. Ein festhängender Soldat weicht bis zu zweimal kurz zum vorigen Wegpunkt zurück und setzt neu an; erst danach gibt er auf und bezieht seine Deckung nur aus höchstens 1 m Abstand. Bewegungsbefehle vor dem Ende der Wegfindung warten, bis das Netz da ist (die teure Prüfung läuft je Soldat nur, bis sie einmal bestanden ist). Wegpunkte hakt der `SoldierMotor` selbst waagerecht ab (0,3 m Reichweite, Ecken werden nicht abgekürzt), weil das Netz bis zu 0,7 m über dem Boden liegt; Stufen bis 0,5 m steigt der Soldat in drei Prüfhöhen hinauf, die kleinste passende zählt (Türstürze). Kapselradius 0,25 m. Wirkungslose Befehle (Angriff auf einen verschwundenen Trupp) werden weder ausgeführt noch gemeldet.

Alle Ereignisse laufen über `GameEvents` (Audio und Effekte hören zu, die Spiellogik kennt beide nicht).

## Steuerung, Auswahl und HUD

- **Auswahl** (`SelectionModel`): ganze Trupps und/oder einzelne Soldaten. Linksklick auf einen Soldaten wählt seinen Trupp, Doppelklick nur diesen Soldaten (Shift: hinzufügen/entfernen; ist der ganze Trupp gewählt, wird er dabei in Einzelsoldaten aufgelöst). Befehle gehen über `as_order_receiver()` an ein verschachteltes `OrderGroup`.
- **Einzelbefehle und eigenständige Soldaten** (`SoldierOrderAdapter`): Jeder Einzelbefehl setzt den Soldaten eigenständig (`Squad.set_member_detached`, hellblauer Ring). Truppbefehle (`Squad.execute_move/stance/stop/fire_mode/attack`) gehen dann nur an `attached_soldiers()`; ein eigenständiger Soldat behält Position, Haltung, Feuerbefehl und Ziel, bis er wieder eingegliedert wird (`RejoinCommand`, Taste R oder Knopf „Eingliedern“). Bewegen läuft über `Squad.execute_member_move` (Deckungssuche für einen Platz). Klick auf einen eigenständigen Soldaten wählt nur ihn. Der Auswahlrahmen wählt genau die Soldaten darin: Liegen alle nicht eigenständigen Soldaten eines Trupps im Rahmen, den Trupp, sonst die Soldaten einzeln; eigenständige Soldaten immer einzeln. Wird ein eigenständiger Soldat zusammen mit seinem Trupp ausgewählt und befehligt, gliedert er sich automatisch wieder ein (`SelectionModel.rejoin_members_of_selected_squads`). Trupp-Icon und `Squad.get_center()` beziehen sich auf die nicht eigenständigen Soldaten.
- **Rennen**: Doppel-Rechtsklick wiederholt den letzten Marschbefehl mit `run = true` (`MoveCommand.get_order_kind()` = `run`). Rennende sind aufrecht, 4,5 m/s schnell (`Soldier.RUN_SPEED`, Gehen stehend 3,0 m/s); unterwegs schießen sie nur mit MP halbwegs gezielt (siehe Kampf). Das Modell bekommt `set_running`, `set_aiming` (solange ein Ziel bekämpft wird) und `play_reload` (beim Nachladen), falls es sie anbietet. Bei Ankunft endet das Rennen.
- **Halt** (`StopCommand`, `Soldier.halt`): Marsch abbrechen, nur reservierte Deckung freigeben.
- **Befehlsleiste** (`CommandBar`, unten rechts): Bewegen, Rennen, Angreifen (warten auf Linksklick, Rechtsklick oder Esc bricht ab), Halt, Feuer halten, Stehen, Hocken, Liegen, Auto, Eingliedern. Meldet Wünsche an `PlayerController.request_*`.
- **Trupp-Icons** (`SquadIconLayer`, `SquadIcon`): Rechteck mit Infanteriekreuz über eigenen Trupps, Raute über entdeckten Feinden; grau und halb durchsichtig, hervorgehoben bei Auswahl (halb, wenn nur einzelne Soldaten gewählt sind). Feind-Icons nur über gesehenen Soldaten. Klick auf eigenes Icon wählt den Trupp, Rechtsklick auf Feind-Icon greift an. Grafiken optional unter `assets/ui/icons/squad_friendly.png` und `squad_hostile.png`.
- Beide Ansichten legt der `PlayerController` beim Start im HUD an (keine Szenenknoten nötig).

## Ordner (nur Code)

- `scripts/core/` Grundtypen (`Faction`, `Stance`, `SoldierRole`, `PhysicsLayers`), Autoloads (`InputSetup`, `GameEvents`, `SquadRegistry`), `GameSetup`, `ScreenRaycaster`, `RayHit`
- `scripts/data/` `Weapons`, `WeaponData`, `VisionConfig` (zentrale Werte)
- `scripts/commands/` Befehle und Empfänger
- `scripts/combat/` Trefferchance, Zielwahl, Sichtlinie, Schussausführung, Oberflächen; `effects/` Platzhalter-Effekte (Autoload `CombatEffects`)
- `scripts/vision/` Sichtsystem: `VisionSystem` (Autoload `VisionService`), `DetectionModel`/`RealisticDetection`, `SquadKnowledge`, `Contact`, `FogOfWar`
- `scripts/units/` `Soldier` und Bausteine (`SoldierMotor`, `SoldierSeparation`, `SoldierPosture`, `CoverReservation`, `SelectionRing`, `SoldierHealth`, `SoldierCombat`, `WeaponHandler`, `Suppression`), `Squad`, `SquadBuilder`, `SlotAssignment`
- `scripts/units/states/` Zustände des Soldaten
- `scripts/units/formation/`, `scripts/units/cover/` Strategien
- `scripts/units/factions/` Fabriken der Parteien
- `scripts/units/soldier_model.gd` Modell und Animation (gehört „Graphics-Modelling“)
- `scripts/player/` `PlayerController`, `SelectionModel`, `UnitPicker`, `DragGesture`, `OrderMarker`
- `scripts/ui/` `CommandBar`, `SquadIcon`, `SoldierIcon` (eigenständige Soldaten), `SquadIconLayer`, `SelectionBox`, `SquadPanel`, `SquadButton`, `HelpPanel`, `ObjectiveHud`
- `scripts/world/` `CoverPoint`, `Destructible`, `NavRegion`
- `scripts/objectives/` `CapturePoint` (Flagge), `ConquestRules` (Punkte, Sieg)
- `scripts/ai/` Gegner-KI: `EnemyCommander`, `SquadAI`, `BoundSelector`/`CoverBoundSelector`, `states/` Zustände
- `scripts/camera/` `RTSCamera`, `EdgeScroller`
- `scripts/debug/` `DebugTools`

## Erweitern (Beispiele für Schritt 3 und 4)

- Neuer Soldatenzustand: Unterklasse von `SoldierState` anlegen, `physics_update`, `get_automatic_stance`, `get_state_name` umsetzen, mit `Soldier.change_state` betreten.
- Neuer Befehl (z. B. Rückzug): Unterklasse von `UnitCommand`, passende Methode in `OrderReceiver`, `SquadOrderAdapter`, `OrderGroup`.
- Neue Partei: Unterklasse von `FactionFactory`, Eintrag in `Faction.Id` und `FactionFactory._create_for`.
- Gegner-KI: erzeugt dieselben `UnitCommand`-Objekte und führt sie über einen eigenen `CommandInvoker` aus.
