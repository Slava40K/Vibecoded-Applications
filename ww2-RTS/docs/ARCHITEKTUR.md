# Architektur der Spiellogik

Stand: 20.12.2026 (Schritt 5: Trupptypen, drei Flaggen und Verstärkung). Zuständig: Agent „Gameplay-Logic“.

Der Code folgt den OOP-Prinzipien Kapselung (private Felder mit `_`, Zugriff nur über Methoden oder schreibgeschützte Eigenschaften), Einzelverantwortung (eine Aufgabe pro Klasse), Offen-Geschlossen (neue Verhaltensweisen als neue Unterklassen statt als Änderung) und Programmieren gegen Schnittstellen (abstrakte Basisklassen mit `@abstract`, ab Godot 4.5). Jede Klasse, Methode, Eigenschaft und jedes Signal hat einen `##`-Dokumentationskommentar; im Godot-Editor erscheint er in der Hilfe (F1 → Klassenname) und als Tooltip.

## Entwurfsmuster (GoF) im Überblick

| Muster | Wo | Wozu |
|---|---|---|
| **State** | `SoldierState` mit `SoldierIdleState`, `SoldierMovingState`, `SoldierInCoverState`, `SoldierDeadState`; `SoldierStateMachine` | Verhalten des Soldaten hängt vom Zustand ab. |
| **Strategy** | `FormationStrategy` → `LineFormation`; `CoverSelectionStrategy` → `ScoredCoverSelection`; `HitChanceModel` → `RealisticHitChance`; `TargetSelector` → `NearestVisibleTargetSelector`; `DetectionModel` → `RealisticDetection` | Aufstellung, Deckungsbewertung, Trefferchance, Zielwahl und Entdecken austauschbar. |
| **Command** | `UnitCommand` → `MoveCommand` (gehen/rennen), `StanceCommand`, `AttackCommand`, `FireModeCommand`, `StopCommand`, `RejoinCommand`, `EngineeringCommand` (Pioniere); Invoker `CommandInvoker`; Receiver `OrderReceiver` | Spieler und (ab Schritt 4) KI nutzen dieselben Befehle; Protokoll, später Warteschlangen. |
| **Composite** | `OrderReceiver` (Component), `SquadOrderAdapter` und `SoldierOrderAdapter` (Leaf), `OrderGroup` (Composite, verschachtelt: Trupps und eine enger gefächerte Gruppe einzelner Soldaten) | Ein Befehl an einen Soldaten, einen oder mehrere Trupps funktioniert gleich. |
| **Adapter** | `SquadOrderAdapter`, `SoldierOrderAdapter` | `Squad` ist ein `Node3D` und kann nicht zusätzlich von `OrderReceiver` erben. |
| **Abstract Factory** | `FactionFactory` → `GermanFactory`, `SovietFactory` | Soldaten mit passender Partei und Bewaffnung je Rolle bzw. je Trupptyp (`loadout_for`, `squad_name_for`). |
| **Template Method** | `FactionFactory.create_soldier`, `Destructible.knock_down` (Hooks `_play_fall`, `_on_fallen`), `EngineeringWork` (Hooks `_complete`, `_get_title`) | Fester Ablauf, anpassbare Einzelschritte. |
| **Builder** | `SquadBuilder` (Directors: `GameSetup`, `ReinforcementManager`) | Trupps Schritt für Schritt mit Standardwerten bauen, mit `of_type` nach Trupptyp. |
| **Flyweight** | `WeaponData` (verwaltet von `Weapons`, extrinsischer Zustand im `WeaponHandler` je Soldat), `SquadType` (verwaltet von `SquadTypes`), `GrenadeData` (`Grenades`) | Jeder Waffen-, Trupp- und Granatentyp existiert einmal und wird geteilt. |
| **Prototype** | `OrderMarker.create_prototype` / `spawn_copy`; Vorlagen in `CombatEffects` | Markierung und Effekte einmal bauen, für jede Verwendung kopieren. |
| **Mediator** | `PlayerController` | Verbindet Auswahl, Picking, Strahltests, Auswahlrahmen, Befehle, Markierung, Befehlsleiste (`CommandBar`) und Trupp-Icons (`SquadIconLayer`). |
| **Observer** | Signale: `GameEvents`, `SquadRegistry`, `SelectionModel.changed`, `Squad.roster_changed`, `SoldierMotor.arrived`, `ReinforcementManager.squad_arrived` u. a. | Lose Kopplung; Oberfläche aktualisiert sich nur bei Änderungen. |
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

Ein Treffer setzt mit 50 % Wahrscheinlichkeit außer Gefecht, sonst ist der Soldat leicht verwundet (langsamer, ungenauer) und kämpft weiter; der zweite Treffer setzt ihn sicher außer Gefecht. Außer Gefecht heißt seit 22.12.2026: mit 33 % (`SoldierHealth.DOWNED_CHANCE`) schwer verwundet, sonst sofort tot (siehe „Schwer Verwundete“). Ein Fehlschuss fliegt seitlich vorbei, schlägt im Gelände ein und hält das Ziel und Soldaten im Umkreis von 3 m nieder (`Suppression`). Niedergehaltene gehen eine Haltung tiefer, ab 0,9 (festgenagelt) schießen sie nicht mehr und gehen auch gegen einen Haltungsbefehl des Spielers eine Stufe tiefer. Bäume fangen Kugeln zu 70 %, Zäune zu 30 % ab. Zäune fallen nach 10 Treffern, Bäume nach 60, Zäune auch beim Dagegenlaufen.

Deckung wird nicht geometrisch, sondern über `CoverPoint.protection` berechnet: Hindernisse im Umkreis von 2,5 m um Soldaten in Deckung ignoriert der Strahltest. So schießen Soldaten über Grabenwand und Sandsäcke, sind aber trotzdem geschützt.

## Schwer Verwundete

- `SoldierHealth` kennt vier Zustände: gesund, leicht verwundet, schwer verwundet (`DOWNED`), tot. Ein schwer Verwundeter verblutet nach `BLEED_OUT_TIME` (90 s); ein weiterer Treffer (Kugel, Splitter, Explosion, Panzergranate) tötet ihn.
- `Soldier.is_alive()` heißt „lebt und ist einsatzfähig“. Schwer Verwundete (`is_downed()`) zählen deshalb nicht zur Truppstärke, nehmen keine Flaggen ein, nehmen keine Befehle an und sind kein Ziel. Ist im Trupp niemand mehr einsatzfähig, meldet er sich ab. Tot ist nur, wer `is_dead()` ist.
- Ablauf: `Soldier._go_down` wechselt in den `SoldierDownedState`, der die Zeit herunterzählt (`Soldier.bleed`). Gemeldet werden `GameEvents.soldier_hit` und danach `soldier_downed`, beim Verbluten wie immer `soldier_died`.
- Darstellung: `SoldierModel.play_downed` lässt ihn fallen und die Waffe neben ihm liegen; `WoundedPose` rechnet das Winden (Wälzen, Beine anziehen, Wunde halten) und wird schwächer, je näher der Tod ist.
- Versorgung (`SoldierMedic`, nur Rolle `MEDIC`): Der Sanitäter sucht alle 0,5 s im Umkreis von 40 m um seinen Posten den nächsten Verwundeten der eigenen Partei (`Soldier.DOWNED_GROUP`), um den sich noch niemand kümmert (`Soldier.get_caretaker`), rennt hin (`Soldier.move_on_own`), kniet 6 s neben ihm (`SoldierTreatingState`, so lange steht die Blutung) und ruft dann `Soldier.treat()` auf: Der Patient steht leicht verwundet auf, ein abgemeldeter Trupp meldet sich wieder an. Danach folgt der nächste Patient oder der Rückweg auf den Posten. Marsch-, Halt- und Wurfbefehle gehen vor; nach „Halt“ wartet er 10 s. Wen er nicht erreicht, lässt er 15 s aus.
- Markierung (`WoundedMarkerLayer`, HUD): Zeichen über dem Kopf schwer verwundeter eigener Soldaten, der Ring zeigt die Zeit bis zum Verbluten und ist grün, sobald sich ein Sanitäter kümmert. Gegner bekommen keins.

## Handgranaten

- `Grenades` / `GrenadeData` (Flyweight wie die Waffen): Wehrmacht Stielhandgranate 24 (Zünder 4,5 s, Wurfweite 35 m, Todesradius 3 m, Splitter bis 9 m), Rote Armee F-1 (3,8 s, 30 m, 4 m, 12 m).
- `SoldierGrenadier` (je Soldat, neben `SoldierCombat`): eine Granate. Jede Sekunde prüft er, ob ein Gegner in 8 m (Todesradius plus 5 m) bis zur Wurfweite steht, dessen Position der Trupp kennt (gesehen oder kürzlich verloren). Bevorzugt die Stelle mit den meisten Gegnern, wirft nicht bei Kameraden nahe dem Ziel und nur bei freier Flugbahn. Pro Trupp höchstens ein Wurf alle 6 s (`Squad.claim_grenade_throw`). Gestreut wird mit 1 m plus 6 % der Entfernung, mehr bei Niederhaltung und verlorenem Kontakt. Während des Wurfs (1 s) schießt der Soldat nicht.
- `Grenade` (RigidBody3D, Ebene 0): Wurfparabel unter 40°, prallt ab, rollt kurz aus. Beim ersten Aufschlag `grenade_landed`, dann warnt `GrenadeAlarm` alle Soldaten im Gefahrenbereich, die die Stelle sehen (oder näher als 3 m sind). Nach 0,3 bis 0,9 s Schrecksekunde suchen sie Deckung (`GrenadeEscape`): bleiben, wenn sicher, sonst nächster sicherer Deckungsplatz, sonst weg aus dem Splitterradius, sonst hinwerfen. Der bisherige Befehl ist damit beendet.
- `GrenadeBlast`: bis 1 m vom Körper tot, und es reißen immer 1 bis 3 Körperteile ab, mindestens ein Arm oder Bein (`SoldierModel.dismember`, `soldier_dismembered`), dazu eine doppelt so breite Blutlache (`SoldierModel.BLAST_POOL_FACTOR`); im Todesradius tot mit 85 %, sonst verwundet; bis zum Splitterradius Splittertreffer mit fallender Chance (Liegende 40 %, Hockende 75 % Fläche). Gelände, Gräben und Mauern schützen ganz, Bäume und Zäune halb. Niederhaltung bis zum 1,6-fachen Splitterradius. Bäume und Zäune in 3 m fallen um. Die Splitter treffen jede Partei.
- Direkter Treffer: `TankShell` prüft im Flug, ob ein gegnerischer Soldat in der Flugbahn steht, und ruft `Soldier.receive_direct_hit` auf. Der Körper zerreißt in Kopf, Arme, Beine, Rumpf und Becken (`SoldierModel.tear_apart`), gemeldet als `soldier_dismembered` mit `&"body"`. Sprenggranaten explodieren am Körper, Panzergranaten fliegen weiter (`ShellEffect.triggers_on_body`). Artillerie gibt es noch nicht; startet sie ihre Geschosse mit `TankShell.launch` (ohne Partei, wenn sie beide Seiten treffen soll), gilt dieselbe Regel.

## Rauchgranaten

- `Grenades.smoke_for_faction`: Nebelhandgranate 39 bzw. RDG-1 (Zünder 3 s, Wurfweite 35 m, Wolke 6,5 m Radius, 40 s). Eigener Vorrat im `SoldierGrenadier` (`SquadType.smoke_per_soldier`, nur Sanitätstrupp: 2 je Mann). Geworfen wird nur auf Befehl: Taste F oder Knopf „Rauchgranate“, dann Linksklick (`SmokeGrenadeCommand`, `OrderReceiver.receive_smoke`, `order_grenade(point, true)`).
- `Grenade` legt am Zünderende statt der Explosion eine `SmokeCloud`; es gibt keinen Alarm, keinen Schaden und keinen Ruf „Handgranate!“ (`GameEvents.grenade_thrown`). Einen eigenen Klang für den Rauch gibt es noch nicht.
- `SmokeCloud.blocks` sperrt eine Sichtlinie, wenn sie mehr als 3 m durch Rauch führt (mehrere Wolken zählen zusammen). Abgefragt über `LineOfSight.is_smoke_between` in `visibility_between`, `can_see`, der Panzer-Zielwahl der Panzerabwehr und `Tank.has_line_of_fire`. Kugeln fliegen hindurch.

## Trupptypen

Grundlage ist die Truppbeschreibung des Nutzers (`ww2_rts_infanterietrupps.md`): Der 10-Mann-Schützentrupp ist Referenz und größte Einheit, Spezialisten sind kleiner, aber in einem Bereich stärker.

- `SquadType` (Flyweight, `scripts/data/`), Katalog `SquadTypes`: Kennung (Vertrag mit Grafik und Audio: `rifle`, `assault`, `mg`, `at`, `sniper`, `pioneer`, `elite`, `recon`, `medic`), Name, Kosten, Granaten je Soldat, Wurfabstand des Trupps, Sicht- (`spotting`) und Tarnfaktor (`concealment`), Treffer- und Niederhaltungsfaktor, `can_build`.
- Bewaffnung je Soldat und Partei liefert die Fabrik (`FactionFactory.loadout_for(type_id)`, erster Eintrag = Truppführer), den Truppnamen `squad_name_for` (Elite: Fallschirmjägertrupp bzw. Gardesturmtrupp).

| Typ | Kosten | Wehrmacht | Rote Armee | Besonderheit |
|---|---|---|---|---|
| Schützentrupp | 100 | MP 40 (Führer), 9 × Kar98k | DP-27, 9 × Mosin | 1 Granate je Soldat |
| Sanitätstrupp | 110 | MP 40 (Führer), 3 × Kar98k (Sanitäter) | PPSch-41, 3 × Mosin | keine Handgranaten, 2 Rauchgranaten je Soldat, versorgt schwer Verwundete |
| Sturmtrupp | 120 | 4 × MP 40, 2 × Kar98k | 5 × PPSch-41, PPS-43 | 3 Granaten je Soldat, wirft alle 3 s |
| Aufklärungstrupp | 130 | 2 × MP 40, 2 × Kar98k | 2 × PPSch-41, 2 × Mosin | sieht 1,6-mal so weit, Tarnung 0,75 |
| MG-Trupp | 140 | MG 42, 3 × Kar98k | DP-27, 3 × Mosin | MG schießt nur im Stand |
| Scharfschützentrupp | 150 | Kar98k mit Zielfernrohr, Beobachter Kar98k | Mosin mit PU, Beobachter Mosin | sieht 1,5-mal so weit, Tarnung 0,6, Treffer × 1,1 |
| Pioniertrupp | 160 | 6 × Kar98k | 6 × Mosin | 2 Granaten, Feldstellung bauen, Hindernisse räumen |
| Panzerabwehrtrupp | 170 | Panzerfaust, 2 × Kar98k | PTRD-41, 2 × Mosin | gegen Infanterie nur bedingt |
| Eliteinfanterie | 220 | 5 × FG 42, 3 × MP 40 | 6 × PPSch-41, 2 × Mosin | 2 Granaten, Treffer × 1,2, Niederhaltung × 0,7 |

- Sicht und Tarnung wirken im `VisionSystem` wie eine kürzere bzw. längere Entfernung (auch auf die Obergrenze von 120 m), Treffer im `RealisticHitChance`, Niederhaltung in `Soldier.add_suppression`, Granatenzahl über `Soldier.set_starting_grenades` (vom `SquadBuilder`).
- Neue Waffen in `Weapons`: `mg42`, `stg44`, `g43`, `fg42`, `kar98k_scope`, `mosin_scope`, `pps43`, `ptrd41`, `panzerfaust` (Gattungen `assault_rifle` und `launcher` neu). Zielfernrohrgewehre und PTRD schießen nur im Stand. Die Panzerfaust verschießt Sprenggeschosse (`blast` → `Grenades["panzerfaust"]`: Todesradius 1,5 m, Splitter 5 m, Stärke 1,5): `ShotResolver._fire_explosive` lässt sie am Ziel, bei Fehlschuss 2 bis 7 m daneben oder am ersten Hindernis explodieren (`GameEvents.explosion`, Wirkung `GrenadeBlast`). Geschossen wird nur, wenn kein eigener Soldat näher als Splitterradius + 2 m am Ziel steht. Nach jedem Schuss 8 s „nachladen“ (nächste Panzerfaust).
- Pioniere (`scripts/units/engineering/`): `Squad.execute_engineering(TASK_BUILD | TASK_CLEAR)`, Befehl `EngineeringCommand` (Tasten B und N, Knöpfe „Stellung“ und „Räumen“). `EngineeringWork` (Template Method) schreitet voran, solange ein Soldat des Trupps in 12 m steht und sich nicht bewegt, und bricht nach 8 s ohne Arbeiter ab. `FortificationSite`: 3 m vor dem Trupp, Front in Feindrichtung, nach 20 s zwei `sandbags.tscn` (6 Deckungsplätze) unter der Wegfindung, `world_geometry_changed_at` für die Neuberechnung, danach besetzt der Trupp sie. Höchstens 3 je Trupp. `ObstacleClearing`: nach 8 s fallen Bäume und Zäune im Umkreis von 12 m.
- Ein ganz gefallener Trupp meldet sich beim `SquadRegistry` ab (Truppleiste, Icons, Höchstzahl); die Gefallenen bleiben liegen. Die Truppleiste nummeriert dann neu (Tasten 1 bis 6).

## Flaggen, Punkte und Verstärkung

- `CapturePoint` (`scripts/objectives/`, angelegt von `GameSetup` an den Markern `SpawnPoints/Flag1`, `Flag2`, `Flag3` … als Flagge A, B, C; ohne sie am alten Marker `Flag`, sonst bei (0, 0, 0)): Viermal je Sekunde werden lebende Soldaten im waagerechten Radius 15 m (höchstens 6 m Höhenunterschied) gezählt. Ist nur eine Partei da, wandert die Kontrolle (−1 sowjetisch … +1 deutsch) zu ihr: 20 s von neutral bis ganz erobert mit einem Soldaten, je weiterem Soldaten 25 % schneller (bis 4). Erst wird die gegnerische Flagge neutralisiert, dann die eigene gehisst. Sind beide Parteien da, ist sie umkämpft und die Kontrolle steht still. Signale `owner_changed`, `contested_changed`, global `GameEvents.flag_captured(faction, position)` (−1 = neutralisiert) und `flag_contested(contested, position)`. Optik: `res://scenes/objectives/flag.tscn` mit `set_owner_faction(int)` und `set_progress(float)` (Graphics), sonst Platzhalter-Mast.
- `ConquestRules` (Kind von `GameSetup`): Jede gehaltene Flagge bringt 1 Siegpunkt je Sekunde; 500 Punkte gewinnen (`GameSetup.score_to_win`). Wer keine lebenden Soldaten mehr hat und auch nicht mehr verstärken kann (`ReinforcementManager.can_recover`: kein Trupp unterwegs und zu wenig Punkte für einen Schützentrupp), verliert; fallen beide Seiten im selben Bild, endet die Runde unentschieden. Ende: `GameEvents.match_ended(winner, reason)` mit `&"score"`, `&"elimination"` oder `&"draw"` (dann `winner` = −1).
- `ReinforcementManager` (Kind von `GameSetup`): Nachschubpunkte je Partei, 0,5 je Sekunde plus 1,25 je gehaltener Flagge, höchstens 1000, Start 0. `request(faction, type_id)` zieht die Kosten ab und stellt den Trupp in die Warteschlange; nach 15 s trifft er an den Markern `PlayerReinforcement1/2` bzw. `EnemyReinforcement1/2` ein (abwechselnd, stehen dort noch Soldaten, 14 m weiter hinten). Höchstens 6 Trupps je Partei (lebende und angeforderte). Auch die Starttrupps (ein Schützentrupp je Seite an `PlayerSquad1` und `EnemySquad1`) baut er (`spawn_now`), damit die Namen fortlaufend sind („1. Schützentrupp“, „2. Sturmtrupp“ …). Signale `points_changed`, `queue_changed`, `squad_arrived`; global `GameEvents.reinforcement_requested(squad_type, faction)`, `reinforcement_arrived(squad, position)`, `reinforcement_denied(squad_type, faction)` (Audio).
- `ObjectiveHud` (oben in der Mitte): je Flagge ein Kästchen mit Halter („eigene“, „Feind“, „neutral“, „umkämpft!“), Anwesenden beider Seiten und Kontrollbalken; darunter die Siegpunkte; am Ende „Sieg“, „Niederlage“ oder „Unentschieden“, das Spiel hält an, „Neu starten“ lädt die Karte neu.
- `ReinforcementPanel` (oben rechts): Punkte, Zuwachs, Zahl der Trupps, je Trupptyp ein Knopf (Name, Mannstärke, Kosten; gesperrt bei zu wenig Punkten oder voller Höchstzahl, Tooltip mit Rolle, Bewaffnung, Granaten und Sperrgrund) und die Warteschlange mit Restzeit.

## Gegner-KI (Schritt 4, erweitert in Schritt 5)

Die KI spielt nach denselben Regeln wie der Spieler: Sie gibt nur Marsch- und Haltungsbefehle (`Squad.execute_move`, `execute_stance`); schießen und Granaten werfen die Soldaten selbst. Sie weiß nur, was ihre Trupps sehen oder kürzlich gesehen haben (`SquadKnowledge`), dazu Ort und Halter der Flagge (zeigt das HUD auch dem Spieler).

- `EnemyCommander` (Kind von `GameSetup`, startet nach der Wegfindung plus 5 s): führt alle Gegner-Trupps. Jeder Trupp hat seine eigene Flagge (`SquadAI.set_objective`): Neue Trupps greifen die nächste Flagge an, die nicht sicher in eigener Hand ist. Alle 5 s wird neu verteilt: Eine eingenommene Flagge hält ein Trupp, weitere Trupps dort ziehen zur nächsten; greift sonst keiner an, zieht auch der Halter weiter. Gehören alle Flaggen der KI, bekommt jede Flagge ohne Halter einen Trupp von einer Flagge mit mehreren. Trupps mit derselben Flagge bekommen eigene Angriffsbahnen (20 m seitlich versetzt, Ziel innerhalb des Flaggenradius). Feuer und Bewegung: Kennt ein Trupp mit derselben Flagge Gegner, springt immer nur einer, die anderen geben aus der Deckung Feuerschutz (`may_bound`). Verstärkung: alle 3 s kauft er den nächsten Eintrag seines Plans (Schützen, Sturm, MG, Panzer, Schützen, Scharfschützen, Panzerabwehr, Schützen, Panzer, Elite, Aufklärung, Sturm, Pioniere, MG, dann von vorn), sobald die Punkte reichen, und übernimmt eintreffende Trupps (`ReinforcementManager.squad_arrived`) und Panzer (`ReinforcementManager.tank_arrived`, Führung `TankAI`). Ein Panzer über der Höchstzahl wird übersprungen. Seit 21.12.2026, Details in `PANZER_VERSTAERKUNG.md`.
- `SquadAI` je Trupp, entscheidet jede Sekunde über ihren Zustand:
  - **Vorrücken**: Weit von der Flagge (über 150 m) und ohne Feindkontakt Anmarsch auf gerader Linie in Abschnitten bis 70 m (Enden nicht in Gräben oder Stellungen). Sonst Sprünge von Deckung zu Deckung (`CoverBoundSelector`: 12 bis 45 m, mindestens 8 m näher am Ziel, bevorzugt Gruppen freier Deckungsplätze, guten Schutz, Ausrichtung zur Bedrohung, Nähe zur eigenen Bahn; Abzug näher als 25 m an bekannten Gegnern). Nach jedem Sprung sichern: 1 s ohne Kontakt, 6 bis 10 s im Gefecht. Im Gefecht gehen sie geduckt, kurze Sprünge bis 35 m rennen sie. Unter Feuer (mittlere Niederhaltung ab 0,3 oder Verluste) im Sprung oder ohne Deckung: sofort beste Deckung im Umkreis von 30 m, 8 s Pause. Wer im Gefecht ohne Deckung steht, hockt, unter Feuer liegt er.
  - **Flagge einnehmen** (ab 25 m vor dem Radius): in den Radius, Deckungsplätze dort werden besetzt; alle 15 s neu, falls Soldaten draußen sind.
  - **Flagge halten**: in Deckung bleiben, Feuer erwidern; geht sie verloren oder wird umkämpft, wieder einnehmen. Pioniere bauen nach 5 s Ruhe einmal eine Feldstellung.
  - Ein Sprung gilt nach 10 s als beendet, wenn höchstens ein Viertel noch unterwegs ist (Nachzügler an engen Plätzen), spätestens nach 45 s.
  - **Rückzug**: hat der Trupp seit dem letzten Sammeln die Hälfte verloren oder weniger als 4 Soldaten (kleine Trupps: die halbe Sollstärke, `min_attack_strength`), rennt er zum Grabenplatz (`EnemyPosition1`), sammelt 40 s und rückt dann wieder vor, wenn er noch stark genug ist.
- Startaufstellung mit KI: Der Starttrupp beginnt an `EnemySquad1` (gleich weit zur Mitte wie der Spieler). `GameSetup.enemy_start_in_trench` stellt ihn in den Graben, `enemy_ai_enabled = false` schaltet die KI ab.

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

- **Auswahl** (`SelectionModel`): ganze Trupps und/oder einzelne Soldaten. Linksklick auf einen Soldaten wählt seinen Trupp, Doppelklick oder Alt + Klick nur diesen Soldaten (Shift: hinzufügen/entfernen; ist der ganze Trupp gewählt, wird er dabei in Einzelsoldaten aufgelöst). Befehle gehen über `as_order_receiver()` an ein verschachteltes `OrderGroup`. Die Untergruppe der Einzelsoldaten hat `keep_shape`: Beim Bewegen behält jeder seinen Versatz zur Gruppenmitte (die Aufstellung wandert als Ganzes), solange keiner weiter als `OrderGroup.MAX_SHAPE_RADIUS` (15 m) von der Mitte steht; weiter verstreute Einzelne werden mit 2,5 m Abstand aufgefächert.
- **Einzelbefehle und eigenständige Soldaten** (`SoldierOrderAdapter`): Jeder Einzelbefehl setzt den Soldaten eigenständig (`Squad.set_member_detached`, hellblauer Ring). Truppbefehle (`Squad.execute_move/stance/stop/fire_mode/attack`) gehen dann nur an `attached_soldiers()`; ein eigenständiger Soldat behält Position, Haltung, Feuerbefehl und Ziel, bis er wieder eingegliedert wird (`RejoinCommand`, Taste R oder Knopf „Eingliedern“). Bewegen läuft über `Squad.execute_member_move` (Deckungssuche für einen Platz). Klick auf einen eigenständigen Soldaten wählt nur ihn. Der Auswahlrahmen wählt genau die Soldaten darin: Liegen alle nicht eigenständigen Soldaten eines Trupps im Rahmen, den Trupp, sonst die Soldaten einzeln; eigenständige Soldaten immer einzeln. Wird ein eigenständiger Soldat zusammen mit seinem Trupp ausgewählt und befehligt, gliedert er sich automatisch wieder ein (`SelectionModel.rejoin_members_of_selected_squads`). Trupp-Icon und `Squad.get_center()` beziehen sich auf die nicht eigenständigen Soldaten.
- **Rennen**: Doppel-Rechtsklick wiederholt den letzten Marschbefehl mit `run = true` (`MoveCommand.get_order_kind()` = `run`). Rennende sind aufrecht, 4,5 m/s schnell (`Soldier.RUN_SPEED`, Gehen stehend 3,0 m/s); unterwegs schießen sie nur mit MP halbwegs gezielt (siehe Kampf). Das Modell bekommt `set_running`, `set_aiming` (solange ein Ziel bekämpft wird) und `play_reload` (beim Nachladen), falls es sie anbietet. Bei Ankunft endet das Rennen.
- **Halt** (`StopCommand`, `Soldier.halt`): Marsch abbrechen, nur reservierte Deckung freigeben.
- **Ausrichten** (`FaceCommand`, `OrderReceiver.receive_face`, `Soldier.face_towards`): Strg + Rechtsklick, Taste T oder Knopf „Ausrichten“ dreht die Auswahl auf der Stelle zum Punkt (jeder Soldat zum Punkt hin, nicht parallel). Marschierende nehmen die Richtung am Ziel ein; ein sichtbarer Gegner geht weiter vor.
- **Handgranate auf Befehl** (`GrenadeCommand`, `OrderReceiver.receive_grenade`, `Soldier.order_grenade`, `SoldierGrenadier.order_throw`): Taste G oder Knopf „Handgranate“, dann Linksklick. Je Trupp wirft der nächste nicht eigenständige Soldat mit Granate, der nicht zu nah steht (`Squad.execute_grenade`); jeder einzeln gewählte Soldat wirft selbst (und wird eigenständig). Ist das Ziel weiter als die Wurfweite, läuft der Soldat bis 2 m innerhalb heran. Geworfen wird, sobald er steht und nicht festgenagelt ist, auch bei „Feuer halten“, ohne Prüfung der Flugbahn und ohne Wurftakt des Trupps; Streuung wie beim eigenen Wurf. Ein neuer Marsch- oder Haltbefehl verwirft den noch nicht begonnenen Wurf. Keine Granate mehr oder Ziel näher als Todesradius + 5 m: der Befehl wird nicht angenommen.
- **Befehlsleiste** (`CommandBar`, unten rechts): Bewegen, Rennen, Angreifen (warten auf Linksklick, Rechtsklick oder Esc bricht ab), Halt, Feuer halten, Stehen, Hocken, Liegen, Auto, Eingliedern, Ausrichten und Handgranate (warten ebenfalls auf Linksklick), Stellung und Räumen (nur mit Pionieren in der Auswahl frei). Meldet Wünsche an `PlayerController.request_*`.
- **Trupp-Icons** (`SquadIconLayer`, `SquadIcon`): Rechteck über eigenen Trupps, Raute über entdeckten Feinden, jeweils mit dem Zeichen des Trupptyps (Schützentrupp: Infanteriekreuz); eigene Icons immer blass blau, feindliche immer blass rot (`SquadIcon.side_color`, gilt auch für `TankIcon`, `SoldierIcon` und die Zeichen in Truppleiste und Befehlsleiste); bei Auswahl weiße Umrandung (`SquadIcon.draw_selection_outline`; dünn, wenn nur einzelne Soldaten gewählt sind). Feind-Icons nur über gesehenen Soldaten. Klick auf eigenes Icon wählt den Trupp, Rechtsklick auf Feind-Icon greift an. Grafiken von „Graphics-Modelling“ unter `assets/ui/icons/squad_<typ>_friendly.png` bzw. `_hostile.png`, sonst `squad_friendly.png`/`squad_hostile.png`, sonst gezeichnet mit Kürzel (St, MG, PzA, Sf, Pi, E, A).
- Beide Ansichten legt der `PlayerController` beim Start im HUD an (keine Szenenknoten nötig).

## Ordner (nur Code)

- `scripts/core/` Grundtypen (`Faction`, `Stance`, `SoldierRole`, `PhysicsLayers`), Autoloads (`InputSetup`, `GameEvents`, `SquadRegistry`), `GameSetup`, `ScreenRaycaster`, `RayHit`
- `scripts/data/` `Weapons`, `WeaponData`, `SquadTypes`, `SquadType`, `Grenades`, `GrenadeData`, `VisionConfig` (zentrale Werte)
- `scripts/commands/` Befehle und Empfänger
- `scripts/combat/` Trefferchance, Zielwahl, Sichtlinie, Schussausführung, Oberflächen; `effects/` Platzhalter-Effekte (Autoload `CombatEffects`)
- `scripts/vision/` Sichtsystem: `VisionSystem` (Autoload `VisionService`), `DetectionModel`/`RealisticDetection`, `SquadKnowledge`, `Contact`, `FogOfWar`
- `scripts/units/` `Soldier` und Bausteine (`SoldierMotor`, `SoldierSeparation`, `SoldierPosture`, `CoverReservation`, `SelectionRing`, `SoldierHealth`, `SoldierCombat`, `WeaponHandler`, `Suppression`), `Squad`, `SquadBuilder`, `SlotAssignment`
- `scripts/units/states/` Zustände des Soldaten
- `scripts/units/formation/`, `scripts/units/cover/` Strategien
- `scripts/units/factions/` Fabriken der Parteien (Bewaffnung je Rolle und je Trupptyp)
- `scripts/units/engineering/` Pionierarbeit: `EngineeringWork`, `FortificationSite`, `ObstacleClearing`
- `scripts/units/soldier_model.gd` Modell und Animation (gehört „Graphics-Modelling“)
- `scripts/player/` `PlayerController`, `SelectionModel`, `UnitPicker`, `DragGesture`, `OrderMarker`
- `scripts/ui/` `CommandBar`, `SquadIcon`, `SoldierIcon` (eigenständige Soldaten), `SquadIconLayer`, `SelectionBox`, `SquadPanel`, `SquadButton`, `HelpPanel`, `ObjectiveHud`, `ReinforcementPanel`
- `scripts/world/` `CoverPoint`, `Destructible`, `NavRegion`
- `scripts/objectives/` `CapturePoint` (Flagge), `ConquestRules` (Siegpunkte, Sieg), `ReinforcementManager` (Nachschubpunkte, Verstärkung)
- `scripts/ai/` Gegner-KI: `EnemyCommander`, `SquadAI`, `BoundSelector`/`CoverBoundSelector`, `states/` Zustände
- `scripts/camera/` `RTSCamera`, `EdgeScroller`
- `scripts/debug/` `DebugTools`

## Erweitern (Beispiele für Schritt 3 und 4)

- Neuer Soldatenzustand: Unterklasse von `SoldierState` anlegen, `physics_update`, `get_automatic_stance`, `get_state_name` umsetzen, mit `Soldier.change_state` betreten.
- Neuer Befehl (z. B. Rückzug): Unterklasse von `UnitCommand`, passende Methode in `OrderReceiver`, `SquadOrderAdapter`, `OrderGroup`.
- Neue Partei: Unterklasse von `FactionFactory` (mit `loadout_for` für alle Trupptypen), Eintrag in `Faction.Id` und `FactionFactory._create_for`.
- Neuer Trupptyp: Eintrag in `SquadTypes._DATA` und `ORDER`, Ausstattung in `GermanFactory.loadout_for` und `SovietFactory.loadout_for`, Icons bei „Graphics-Modelling“ bestellen.
- Gegner-KI: erzeugt dieselben `UnitCommand`-Objekte und führt sie über einen eigenen `CommandInvoker` aus.
