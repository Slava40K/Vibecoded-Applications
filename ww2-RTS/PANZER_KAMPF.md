# Panzer schießen (21.12.2026)

Diese Notiz ist für den anderen Rechner und für die anderen Agenten gedacht. Sie beschreibt, wie T-34, Panzer III und Panzer IV schießen. Die Modelle dazu stehen in `PANZER_MODELLE.md`.

**Auftrag des Nutzers:** „Erstelle nun das Schießen für den Panzer. Ich denke seine Reichweite sollte bei ca. 300 Meter liegen. Auch die MGs auf den Panzern sollen funktionieren und analog zu den aktuellen MGs im Spiel designed werden."

**Gewählte Lesart:** Die Panzer stehen und schießen von selbst. Fahren, Auswahl und Befehle des Spielers gehören nicht zu diesem Schritt. Alle Waffen eines Panzers reichen höchstens 300 m weit.

**Nachtrag vom selben Tag:** Fahren, Auswahl und Befehle sind inzwischen da und stehen in `PANZER_FAHREN.md`. Für das Schießen hat sich dadurch zweierlei geändert: In der Fahrt treffen alle Waffen schlechter (Faktor 0,4), und ein Angriffsbefehl zieht das befohlene Ziel der normalen Zielwahl vor.

**Umfang:** Der Schritt fügt fast nur neue Dateien hinzu. Geändert wurden nur eigene Dateien der Panzermodelle (Marken für die MGs, Mündungsfeuer), dazu je ein Verweis in `HANDOFF.md`, `PANZER_MODELLE.md` und `assets/audio/LIZENZEN.md`. Vorhandene Spiellogik (`GameEvents`, `Weapons`, `ShotResolver`, `Soldier`, `GameSetup`) ist unverändert, damit der Zweig `gameplay/trupps-verstaerkung` ohne Konflikt dazukommt.

## Ausprobieren

Szene `scenes/vehicles/tank_firing_range.tscn` öffnen und F6. Der Schießstand zeigt alle Waffen:

- Panzer III und ein T-34 stehen sich auf 290 m gegenüber und beschießen sich mit Panzergranaten.
- Panzer IV und der zweite T-34 haben keinen Panzer in Reichweite. Sie bekämpfen die Infanterie in der Mitte mit Sprenggranaten, achsparallelem MG und Bug-MG.
- Zwei deutsche und zwei sowjetische Trupps liegen sich in der Mitte gegenüber und melden ihre Kontakte an die eigenen Panzer.

Tasten: 1 bis 4 Blick auf einen Panzer, 5 Infanterie, 6 Übersicht, Pfeiltasten Kamera, F Feuer frei oder halten, R Neustart. Oben links stehen Ziel, Ladezustand und Munition jedes Panzers und die letzten Treffer.

Die Panzer stehen noch nicht auf der Karte `test_map.tscn` und werden von `GameSetup` nicht aufgestellt.

## Was die Panzer können

| Panzer | Kanone | Nachladen | Durchschlag | MGs | Turm | Panzerung Bug / Seite / Heck |
|---|---|---|---|---|---|---|
| T-34/76 | 76-mm F-34 (`f34`) | 6,5 s | 70 | 2 × DP-28 (`dp28`) | 25 °/s | 90 / 60 / 50 |
| Panzer III L | 5-cm KwK 39 (`kwk39`) | 4,5 s | 62 | 2 × MG 34 (`mg34`) | 14 °/s | 70 / 30 / 50 |
| Panzer IV G | 7,5-cm KwK 40 (`kwk40`) | 6,0 s | 95 | 2 × MG 34 (`mg34`) | 16 °/s | 50 / 30 / 20 |

Durchschlag und Panzerung sind Vergleichswerte in Millimetern (Panzerung mit Schrägstellung eingerechnet). Alle Zahlen sind erste Schätzungen für das Balancing und stehen in `tank_guns.gd` und `tank_spec.gd`.

### Kanone

- **Reichweite 300 m** (`TankGuns.RANGE`). Gemessen wird von der Mündung.
- **Zielwahl:** Feindliche Panzer in Reichweite haben Vorrang, danach der nächste bekannte feindliche Soldat. Nötig sind freie Schusslinie und ein Ziel im Richtbereich des Rohrs.
- **Richten:** Der Turm dreht mit seiner Geschwindigkeit zum Ziel, das Rohr hebt und senkt sich. Geschossen wird erst, wenn das Rohr auf 0,6° genau liegt und die Zielzeit (0,7 bis 1,3 s, wie bei den Soldaten) abgelaufen ist. Ohne Ziel dreht der Turm nach 4 s zurück nach vorn.
- **Direkter Treffer (seit 22.12.2026):** Liegt der Körper eines gegnerischen Soldaten in der Flugbahn, zerreißt ihn die Granate in Teile. Die Sprenggranate explodiert dabei an ihm, die Panzergranate fliegt weiter. Eigene Soldaten in der Flugbahn werden wie bei Kugeln nicht getroffen.
- **Sprenggranate gegen Infanterie:** Sie fliegt als sichtbares Geschoss mit echter Flugzeit zu den Füßen des Ziels, streut mit der Entfernung (bei 200 m etwa 2,5 m) und explodiert am ersten Hindernis. Die Wirkung berechnet `GrenadeBlast`, also dieselben Regeln wie bei Handgranaten (Deckung schützt, liegende Soldaten überleben eher). Tödlich bis 4,5 m (5 cm: 3 m), Verwundung bis 14 m (5 cm: 10 m). Nicht geschossen wird unter 18 m (5 cm: 14 m) und wenn eigene Soldaten zu nah am Ziel stehen.
- **Panzergranate gegen Panzer:** Trefferwurf aus Genauigkeit der Kanone und dem Entfernungsfaktor der Infanteriewaffen, auf 250 m etwa 59 %. Ein Treffer fragt `TankArmor`: Getroffene Seite (Bug, Seite, Heck, je nach Schussrichtung zur Wanne) und Verhältnis Durchschlag zu Panzerung ergeben die Durchschlagswahrscheinlichkeit (unter 0,75 fast nie, über 1,25 fast immer). Ein Durchschlag zerstört den Panzer mit 65 %, sonst ist er beschädigt und der nächste Durchschlag zerstört ihn sicher. Abpraller und Durchschläge melden die Signale des Panzers.
- **Wrack:** Ein zerstörter Panzer schweigt, zeigt das Wrack-Modell und bleibt als Hindernis für Sicht und Schüsse stehen. Seit dem Nachtrag vom 21.12. brennt es dabei (nur Optik, siehe `PANZER_MODELLE.md`, Abschnitt „Effekte“).

### MGs

Beide MGs sind die MGs der Infanterie: dieselben Daten aus `Weapons` (MG 34 beziehungsweise DP-28: Schussfolge, Gurt oder Trommel, Nachladezeit, Feuerstöße, Niederhalten, Leuchtspur), derselbe `WeaponHandler` und dieselbe Schussauflösung (`MountedShotResolver` erbt von `ShotResolver`). Unterschiede:

- Der Schuss geht von der Mündung am Panzer aus statt von einem Soldaten.
- Die Lafette schießt ruhiger: Faktor 1,2 auf die Trefferchance, wie beim liegenden MG-Schützen. Haltung, Bewegung und Deckung des Ziels zählen wie bei der Infanterie (`MountedHitChance`).
- Reichweite höchstens 300 m.
- **Achsparalleles MG:** sitzt neben der Kanone und schießt auf das Ziel der Kanone, wenn das ein Soldat ist und der Turm auf 2° genau liegt.
- **Bug-MG:** sucht sich selbst den nächsten bekannten Soldaten und trifft nur einen Kegel vor der Wanne (T-34 ±12°, deutsche Panzer ±15°).

### Sicht

Ein Panzer kennt feindliche Soldaten, die er selbst sieht (dieselben Regeln wie die Infanterie, also höchstens 120 m und je nach Haltung des Ziels weniger), und alle, die ein eigener Trupp gerade sieht. Die Infanterie klärt also für die Panzer auf. Feindliche Panzer kennt er bis 300 m immer.

## Wie es gebaut ist

Alle Klassen liegen in `scripts/vehicles/`, haben `##`-Kommentare und sind typisiert.

| Datei | Aufgabe | Muster |
|---|---|---|
| `tank.gd` | Einheit: baut Modell, Körper, Besatzungssicht und Waffen zusammen; Feuerverbot, Treffer, Zerstörung | Fabrikmethode `create`, Beobachter (Signale) |
| `tank_spec.gd` | Kampfwerte eines Typs: Waffen, Richtgeschwindigkeit, Panzerung | Fabrikmethode `for_kind`, Fliegengewicht |
| `tank_guns.gd`, `tank_gun_data.gd` | Daten der Kanonen, analog zu `Weapons` und `WeaponData` | Fliegengewicht |
| `tank_armor.gd` | getroffene Seite und Durchschlagswahrscheinlichkeit | |
| `tank_weapon_station.gd` | Ablauf jeder Waffe: Ziel suchen, richten, zielen, schießen, nachladen | Schablonenmethode |
| `tank_main_gun.gd`, `tank_machine_gun.gd`, `tank_coaxial_mg.gd`, `tank_bow_mg.gd` | die drei Waffen | Schablonenmethode (Haken) |
| `tank_target_selector.gd`, `nearest_threat_target_selector.gd` | Zielwahl, austauschbar | Strategie |
| `tank_turret.gd` | Richtantrieb für Turm und Rohr | |
| `tank_observer.gd` | Lagebild der Besatzung | |
| `tank_shell.gd` | fliegende Granate | |
| `shell_effect.gd`, `shell_blast_effect.gd`, `shell_penetrator_effect.gd`, `shell_impact_effect.gd` | Wirkung am Ziel: Sprengwirkung, Treffer auf Panzer, Einschlag | Strategie |
| `mounted_shot_resolver.gd`, `mounted_hit_chance.gd` | MG-Schuss von der Lafette | Vererbung von `ShotResolver` |
| `combat_target.gd` | einheitliche Abfragen für Soldat oder Panzer als Ziel | |
| `tank_firing_range.gd` | Schießstand | |

### Knoten und Szenen

`scenes/vehicles/tank_unit_t34.tscn`, `tank_unit_panzer3.tscn` und `tank_unit_panzer4.tscn` sind die fertigen Einheiten: Wurzel `Tank` (Node3D) mit dem Modell als Kind `Visual` und dem zur Laufzeit gebauten `Body` (StaticBody3D, Ebene Welt, Oberfläche Metall). Im Code genügt `Tank.create(TankBlueprint.Kind.PANZER_4)`.

**Wichtig:** Den Ort eines Panzers vor `add_child` setzen. Der Körper meldet sich sonst für einen Physikschritt am Ursprung an und kann dort Sichtlinien blockieren.

### Schnittstelle für die Spiellogik

- `Tank.set_hold_fire(bool)`, `is_holding_fire()`: Feuerverbot wie beim Trupp.
- `Tank.receive_shell(penetration, direction, point) -> bool`: Treffer einer panzerbrechenden Waffe. Das ist der Anschluss für Panzerfaust und Panzerbüchse aus `gameplay/trupps-verstaerkung`.
- `Tank.destroy()`, `is_alive()`, `get_condition()`, `get_faction()`.
- Signale `destroyed(tank)`, `damaged(tank)`, `shell_bounced(tank, facing)`; an den Waffen `fired` und `target_changed(target)`, an der Kanone `shell_fired(impact)`.
- Gruppen `tanks` (fahrbereit) und `tank_wrecks`, Granaten im Flug in `tank_shells`.
- Ereignisse: Die Waffen melden `GameEvents.shot_fired`, `bullet_path`, `bullet_impact` und `explosion` wie die Infanterie. Effekte und Klang reagieren deshalb ohne Änderung.

### Änderungen an den Modellen

`TankVisual` hat zwei neue Marken (`BowMg` an der Wanne, `Turret/Gun/CoaxMuzzle` neben dem Rohr), die Abfragen `aim_angles_to`, `get_trunnion_position`, `get_coax_muzzle_position` und `get_bow_mg_position` sowie ein Mündungsfeuer bei `play_fire()`. Nachtrag 21.12.: Das Mündungsfeuer ist jetzt im Pixel-Look gezeichnet, die MG-Stationen zeigen über den Hook `_play_muzzle_flash()` ein eigenes kleines Mündungsfeuer (`TankVisual.play_mg_fire`), und `Tank.destroy()` ruft `TankVisual.ignite()`.

### Klang

`tools/audio_gen/make_tank_placeholders.py` erzeugt Platzhalter für die drei Kanonen unter `assets/audio/weapons/f34|kwk39|kwk40/near|far/`. Der Klang-Zuordner spielt sie über die Waffenkennung ohne Codeänderung. Audio-Design kann sie durch echte Aufnahmen ersetzen.

## Tests

- `tests/unit/test_tank_weapons.gd` (9): Daten der Kanonen, Kampfwerte, Panzerung, Reichweite.
- `tests/integration/test_tank_combat.gd` (19): Aufklärung, Zielwahl, Sprenggranate, Panzergranate, Abpraller, Wrack, beide MGs, Richtantrieb, Feuerverbot, Reichweite 300 m.
- `tests/system/test_tank_firing_range.gd` (3): Der Schießstand läuft, Feuerfreigabe und Feuerverbot wirken.
- `tests/integration/test_tank_visuals.gd`: ein neuer Test und zwei Prüfungen für die MG-Marken.

Aufruf nur dieser Tests: `godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn -- --filter=test_tank`

## Offen

- Fahren, Auswahl und Befehle sind erledigt, siehe `PANZER_FAHREN.md` (dort auch die offenen Punkte der Steuerung).
- Panzer auf der Karte und in `GameSetup`, Panzer als Ziel der Gegner-KI.
- Infanterie kann Panzern noch nichts anhaben. Soldaten schießen auch nicht gezielt auf Panzer.
- Kein Nebel des Krieges für Panzer: Feindliche Panzer sind immer sichtbar und bis 300 m immer bekannt.
- Die Blende des Bug-MG bewegt sich am Modell nicht mit.
- Die Trefferzonen sind grob (Bug, Seite, Heck); Turm und Wanne werden nicht unterschieden.
- Das Plugin „ponytail" ist auf diesem Konto weiterhin nicht verfügbar.
