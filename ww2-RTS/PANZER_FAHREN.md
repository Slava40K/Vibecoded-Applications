# Panzer fahren und steuern (21.12.2026)

Diese Notiz ist für den anderen Rechner und für die anderen Agenten gedacht. Sie beschreibt, wie der Spieler T-34, Panzer III und Panzer IV auswählt, bewegt und angreifen lässt. Das Schießen steht in `PANZER_KAMPF.md`, die Modelle in `PANZER_MODELLE.md`.

**Auftrag des Nutzers:** „Natürlich soll auch das Fahren und Steuern der Panzer möglich sein, für den Anfang reicht einfach nur ein Befehl, um den Panzer zu bewegen und zum Angreifen"

**Gewählte Lesart:** Panzer bekommen ein Fahrwerk und genau zwei Befehle, „Fahre dorthin" und „Greife an". Der Spieler wählt Panzer wie Trupps mit der Maus aus und befiehlt mit dem Rechtsklick. Dazu kommt „Feuer halten" (H), weil es das beim Schießen schon gab. Weitere Befehle (Rückwärtsgang, Wegpunkte, Formationen) gehören nicht zu diesem Schritt.

**Umfang:** Der Schritt fügt fast nur neue Dateien hinzu. Geändert wurden nur eigene Panzer-Dateien (`tank.gd`, `tank_main_gun.gd`, `tank_machine_gun.gd`, `tank_visual.gd`) und die Notizen. Die Steuerung der Trupps (`PlayerController`, `SelectionModel`, `UnitPicker`, `OrderReceiver`, `InputSetup`), `GameSetup` und `test_map.tscn` sind unverändert, damit der Zweig `gameplay/trupps-verstaerkung` ohne Konflikt dazukommt. Die Panzersteuerung läuft deshalb als eigener Knoten neben der Steuerung der Trupps.

## Ausprobieren

Szene `scenes/vehicles/tank_training_ground.tscn` öffnen und F6. Der Spieler führt einen Panzer IV, einen Panzer III und einen Trupp am Westrand. In der Mitte liegen ein Gehöft, Zäune, Sandsäcke und zwei sowjetische Trupps. Im Osten stehen zwei T-34 knapp 400 m entfernt, also außerhalb der Reichweite. Oben links stehen die Bedienung und der Zustand der eigenen Panzer (Befehl, Tempo, Ziel der Kanone).

| Eingabe | Wirkung |
|---|---|
| Linksklick auf eigenen Panzer | auswählen (Shift: hinzufügen oder entfernen) |
| Linke Maustaste ziehen | alle eigenen Panzer im Rahmen auswählen |
| Linksklick ins Leere | Auswahl aufheben |
| Rechtsklick auf den Boden | dorthin fahren |
| Rechte Maustaste ziehen | Blickrichtung der Wanne am Ziel festlegen (ab 2 m Zug) |
| Rechtsklick auf gegnerischen Panzer | angreifen |
| Rechtsklick auf entdeckten gegnerischen Trupp | angreifen |
| H | Feuer halten ein oder aus |

Ausgewählte Panzer tragen einen grünen Ring. Kamera und Trupps bedienen sich wie auf der Testkarte.

Die Panzer stehen weiterhin nicht auf der Karte `test_map.tscn` und werden von `GameSetup` nicht aufgestellt.

## Was die Panzer können

| Panzer | Höchsttempo | Beschleunigen | Bremsen | Wenden |
|---|---|---|---|---|
| T-34/76 | 7,0 m/s (25 km/h) | 1,8 m/s² | 4,0 m/s² | 32 °/s |
| Panzer III L | 5,5 m/s (20 km/h) | 1,6 m/s² | 4,0 m/s² | 30 °/s |
| Panzer IV G | 5,0 m/s (18 km/h) | 1,4 m/s² | 4,0 m/s² | 28 °/s |

Das sind Geländegeschwindigkeiten als erste Schätzung für das Balancing. Sie stehen in `tank_mobility.gd`.

### Fahren

- **Weg:** Der Weg kommt aus dem Wegenetz der Infanterie. Zwischenpunkte entfallen, wenn die gerade Strecke frei von festen Hindernissen ist. Ein Panzer fährt deshalb gerade durch Zäune und Bäume, um die das Wegenetz herumführt. Die verbleibenden Ecken werden um bis zu 2,4 m nach außen geschoben, weil ein Panzer breiter ist als ein Soldat. Ohne Wegenetz fährt der Panzer die gerade Strecke.
- **Lenken:** Liegt der nächste Wegpunkt mehr als 50° neben der Fahrtrichtung, wendet der Panzer auf der Stelle (die Ketten laufen gegeneinander). Darunter lenkt er in der Fahrt und wird in der Kurve langsamer. Volles Tempo gibt es bis 8° Abweichung.
- **Ankommen:** Der Panzer bremst rechtzeitig und hält höchstens 0,8 m neben dem Ziel. Mit befohlener Blickrichtung dreht er die Wanne am Ziel auf 2° genau.
- **Gelände:** Vier Taster unter den Kettenenden messen den Boden. Die Wanne folgt Höhe und Neigung des Geländes.
- **Zäune und Bäume:** Der Panzer walzt alles nieder, was ein `Destructible` ist. Das meldet wie bisher `GameEvents.tree_or_fence_fallen`.
- **Feste Hindernisse:** Vor Häusern, Mauern, Sandsäcken, Wracks und anderen Panzern hält er an (Vorausschau: Bremsweg plus 1,2 m). Dann weicht er seitlich aus (40°, 65°, 90° oder 115°, zuerst zu der Seite, auf der es weitergeht) und fährt 9 m am Hindernis vorbei. Nach fünf Ausweichversuchen oder wenn alle Seiten versperrt sind, gibt er die Fahrt nach 2 s auf und meldet `blocked`.
- **Mehrere Panzer:** Ein Fahrbefehl an mehrere Panzer verteilt die Ziele quer zur Fahrtrichtung mit 12 m Abstand.
- **Wrack:** Ein zerstörter Panzer rollt aus und bleibt stehen.

### Schießen in der Fahrt

Die Waffen arbeiten in der Fahrt weiter, treffen aber schlechter: Faktor 0,4 auf die Trefferchance von Panzergranate und MGs, die Sprenggranate streut 2,5-mal so weit (`Tank.MOVING_STABILITY`). Im Stand gilt wieder der volle Wert.

### Befehle

- **Fahre dorthin:** Der Panzer fährt zum Punkt. Am Ziel oder vor einem unüberwindbaren Hindernis ist der Befehl erledigt. Er schießt unterwegs von selbst auf Ziele in Reichweite, solange kein Feuerverbot gilt.
- **Greife an:** Ziel ist ein gegnerischer Trupp oder Panzer. Der Befehl hebt das Feuerverbot auf. Die Kanone bevorzugt das befohlene Ziel vor allen anderen. Kann sie es nicht bekämpfen (zu weit, verdeckt, noch nicht wieder aufgeklärt), fährt der Panzer heran, aber nie näher als 45 m. Sobald die Kanone wirken kann, hält er an und feuert. Bewegt sich das Ziel um mehr als 15 m, plant er den Weg neu. Ist das Ziel vernichtet, endet der Befehl.
- **Halt:** Beendet Fahrt und Angriff. Es gibt dafür noch keine Taste, aber `TankController.request_stop()`.
- **Feuer halten:** wie beim Schießen beschrieben, jetzt auch über H für die Auswahl.

### Nebel des Krieges

Unentdeckte Trupps lassen sich nicht angreifen. Ein Rechtsklick auf sie ist ein Fahrbefehl. Entdeckt heißt: Ein eigener Trupp oder ein eigener Panzer sieht den Soldaten gerade. `TankFogOfWar` zeigt auf dem Übungsplatz zusätzlich zu den Kontakten der Trupps auch die Soldaten, die ein eigener Panzer sieht. Gegnerische Panzer sind immer sichtbar und lassen sich immer anklicken.

## Wie es gebaut ist

Alle Klassen liegen in `scripts/vehicles/` (der Auswahlring in `scripts/graphics/vehicles/`), haben `##`-Kommentare und sind typisiert.

| Datei | Aufgabe | Muster |
|---|---|---|
| `tank_mobility.gd` | Fahrwerte eines Typs | Fabrikmethode `for_kind`, Fliegengewicht |
| `tank_route_planner.gd` | Fahrweg aus dem Wegenetz, Abkürzen und Ecken weiten | |
| `tank_ground_probe.gd` | Höhe und Neigung des Bodens unter den Ketten | |
| `tank_drive.gd` | Fahrwerk: Wegpunkte abfahren, wenden, bremsen, niederwalzen, ausweichen | Beobachter (`arrived`, `blocked`) |
| `tank_commander.gd` | hält den laufenden Befehl des Panzers | Zustand (Kontext) |
| `tank_order_state.gd`, `tank_idle_state.gd`, `tank_move_state.gd`, `tank_attack_state.gd` | die Befehle „wartet", „fährt", „greift an" | Zustand |
| `focus_target_selector.gd` | zieht das befohlene Ziel der normalen Zielwahl vor | Dekorierer um `TankTargetSelector` |
| `tank_order_adapter.gd` | macht einen Panzer zum `OrderReceiver` der Trupp-Befehle | Adapter |
| `tank_order_group.gd` | mehrere Panzer als ein Befehlsempfänger | Kompositum (erbt von `OrderGroup`) |
| `attack_tank_command.gd` | Befehl „Greife diesen Panzer an" | Befehl (erbt von `UnitCommand`) |
| `tank_selection.gd` | ausgewählte Panzer | Beobachter |
| `tank_picker.gd` | Panzer und entdeckte Trupps unter dem Mauszeiger | |
| `tank_controller.gd` | Maus und Tastatur des Spielers für Panzer | Vermittler |
| `tank_fog_of_war.gd` | Nebel des Krieges, der die Sicht der Panzer kennt | erbt von `FogOfWar` |
| `tank_training_ground.gd` | Übungsplatz | |
| `scripts/graphics/vehicles/tank_selection_ring.gd` | grüner Ring unter ausgewählten Panzern | |

Fahr-, Angriffs-, Halt- und Feuerbefehl sind die vorhandenen Befehlsklassen der Trupps (`MoveCommand`, `AttackCommand`, `StopCommand`, `FireModeCommand`) und laufen über einen `CommandInvoker`. Deshalb melden sie `GameEvents.order_issued` wie Trupp-Befehle, und der Klang reagiert ohne Änderung.

### Schnittstelle für die Spiellogik

- `Tank.order_move(target, facing = Vector3.ZERO)`, `Tank.order_attack(target)` (Trupp oder Panzer), `Tank.order_stop()`.
- `Tank.as_order_receiver()` liefert den Panzer als `OrderReceiver`, etwa für eine Gegner-KI, die schon Trupps befehligt.
- `Tank.get_commander().get_order_kind()` liefert `&"idle"`, `&"move"` oder `&"attack"`, das Signal `order_changed(kind)` meldet Wechsel.
- `Tank.get_drive()`: `is_driving()`, `get_speed()`, `get_route()`, Signale `arrived` und `blocked`.
- `Tank.set_selected(bool)`, `is_selected()`, Signal `selection_changed(selected)`.
- `TankController`: `get_selection()`, `request_move(target, facing)`, `request_attack_squad(squad)`, `request_attack_tank(tank)`, `request_stop()`, `request_toggle_hold_fire()`. Damit lassen sich Schaltflächen und Kürzel anschließen, ohne die Mausbehandlung zu ändern.

### Einen Panzer des Spielers auf eine Karte stellen

```gdscript
var tank := Tank.create(TankBlueprint.Kind.PANZER_4)
tank.player_controlled = true
tank.position = spawn_point        # vor add_child setzen
units_root.add_child(tank)
```

Ein Panzer mit `player_controlled` legt die Panzersteuerung von selbst neben sich an (`TankController.ensure_for`). Sie kann auch fest in der Szene liegen wie auf dem Übungsplatz. Den Rahmen beim Ziehen zeichnet die Steuerung der Trupps; ohne `PlayerController` in der Szene wählt der Rahmen trotzdem aus, ist aber nicht zu sehen. Damit der Spieler sieht, was seine Panzer sehen, braucht die Karte `TankFogOfWar` statt `FogOfWar`.

### Änderungen an vorhandenen Panzer-Dateien

- `tank.gd`: Fahrwerk, Kommandant, Auswahl, Schalter `player_controlled`, `get_fire_stability()`. Die Zielwahl der Kanone ist jetzt in `FocusTargetSelector` verpackt.
- `tank_main_gun.gd`, `tank_machine_gun.gd`: rechnen `get_fire_stability()` ein.
- `tank_visual.gd`: neue Abfrage `get_track_travel()`.

## Tests

- `tests/unit/test_tank_driving_logic.gd` (8): Fahrwerte, Wegpunkte ausdünnen, Abkürzen, Ecken weiten.
- `tests/integration/test_tank_driving.gd` (27): Fahren, Wenden, Blickrichtung, Gelände, Zäune und Bäume, Mauer umfahren, eingeschlossen aufgeben, Schießen in der Fahrt, Angriffsbefehl, Befehle über Adapter und Gruppe, Auswahl, Klicks und Rahmen, Nebel des Krieges mit `TankFogOfWar`, Taste H.
- `tests/system/test_tank_training_ground.gd` (3): Der Übungsplatz läuft, ein Panzer fährt gerade durch den Zaun, der Angriffsbefehl bringt ihn in Reichweite.

Aufruf nur dieser Tests: `godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn -- --filter=test_tank`

Gesamtlauf am 21.12.2026: 897 Tests, 895 bestanden, 1 übersprungen, 1 fehlgeschlagen. Der Fehlschlag ist `integration/test_nav_tiles.gd::test_nav_ready_means_every_tile_is_queryable`. Dieser Test hängt von der Rechenzeit ab und schwankt auf dem Rechner in der Cloud auch ohne die Panzer-Dateien: `NavRegion` wartet höchstens 120 Physikbilder auf den Abgleich der Karte, und im Testlauf ohne Bildausgabe vergehen die schneller als die Rechnung im Hintergrund. Er gehört nicht zu diesem Schritt und wurde nicht angefasst. Nach dem Gesamtlauf kam noch ein Test für `TankFogOfWar` dazu; danach liefen alle Panzer-Tests (`--filter=test_tank`) erneut ohne Fehler.

## Offen

- Panzer auf der Karte und in `GameSetup`, Gegner-KI für Panzer. Die T-34 auf dem Übungsplatz stehen und schießen nur.
- Die Befehlsleiste der Trupps kennt keine Panzer: Sie zeigt „Nichts ausgewählt", und ihre Schaltflächen erreichen Panzer nicht. Die Kürzel 1 bis 4 wählen nur Trupps. Für „Halt" gibt es bei Panzern noch keine Taste.
- Gemischte Auswahl: Sind Trupps und Panzer zugleich ausgewählt, bekommen beide den Rechtsklick. Ein Rechtsklick auf einen gegnerischen Panzer lässt die Panzer angreifen und die Trupps dorthin laufen.
- Kein Rückwärtsgang. Der Panzer wendet immer und zeigt dem Gegner dabei die Seite.
- Soldaten werden nicht überrollt und weichen Panzern nicht aus. Panzer fahren durch Soldaten hindurch.
- Das Wegenetz ist das der Infanterie. Abkürzungen prüfen nur feste Hindernisse, nicht die Steigung. Enge Durchfahrten zwischen Häusern erkennt erst die Vorausschau des Fahrwerks.
- Niedergewalzte Bäume bleiben als Stamm liegen und stehen danach im Modell des Panzers, wenn er darauf hält.
- Kein Motorgeräusch, keine Kettenspuren, kein Staub.
- Der Nebel des Krieges verbirgt gegnerische Panzer nicht.
- Das Plugin „ponytail" ist auf diesem Konto weiterhin nicht verfügbar.
