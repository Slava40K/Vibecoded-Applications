# WW2-RTS – Übergabe an die Agenten „Graphics-Modelling“, „Gameplay-Logic“, „Audio-Design“, „Testing-QA“ und „Terrain-Builder“

Stand: 19.12.2026. Der Plan-Thread „Plan für WW2-Echtzeitstrategiespiel“ bleibt die Stelle, an der der Nutzer neue Arbeitsschritte vorgibt.

## Agenten im Überblick

| Agent (Thread) | Zuständig für | Besitzt vor allem |
|---|---|---|
| **Planung und Orchestrierung** (Plan-Thread und Koordinator) | Nimmt Aufträge des Nutzers entgegen, verteilt sie auf die Agenten, pflegt `HANDOFF.md`, gleicht mit GitHub ab und erstellt PRs auf Ansage | `HANDOFF.md`, GitHub-Abgleich |
| **Gameplay-Logic** | Gesamter Spielcode: Steuerung, Soldaten, Trupps, Deckung, Sicht, Kampf, Granaten, Flagge, Gegner-KI, HUD | `scripts/` (außer Audio, Grafik, Terrain), `docs/ARCHITEKTUR.md` |
| **Graphics-Modelling** | Modelle, Animationen, Texturen, Pixel-Shading, Licht, Effekte, Gore, Bausteine | `scenes/environment/`, `assets/` (Grafik), `scripts/units/soldier_model.gd` |
| **Audio-Design** | Sounds, Stimmen, Abmischung, Busse, Lizenzliste | `assets/audio/`, `default_bus_layout.tres`, `scripts/audio/` |
| **Terrain-Builder** | Karten und Gelände aus Skizzen, Kartenformat, Generator, Gräben, Marker | `maps_src/`, `scenes/maps/`, `tools/map_builder/`, `docs/KARTENFORMAT.md` |
| **Testing-QA** | Tests, Fehlersuche, Grenzfälle, Berichte. Ändert keinen Spielcode, testet nur auf Anweisung des Nutzers | `tests/` |

Die Einzelheiten stehen weiter unten unter „Zuständigkeiten“ und „Verträge zwischen beiden“. Der Nutzer gibt neue Arbeitsschritte im Plan-Thread vor.

## Projektanweisungen des Nutzers
- nutze immer das ponytail Plugin in diesem Projekt

## Projekt
- Engine: Godot 4.8 (Forward+, Jolt Physics), Sprache GDScript mit Typangaben. Kosten: keine (nur kostenlose Werkzeuge und CC0-Assets).
- Projektordner auf dem Windows-Rechner des Nutzers: `C:\Users\wjats\Documents\ww-2-rts` (über die Ordner-Werkzeuge erreichbar, in der VM unter `$HOME/mnt/ww-2-rts`). Nur in diesem Ordner arbeiten.
- Godot läuft nur beim Nutzer. Wir können das Spiel nicht selbst starten: Nach jeder Änderung bittet der Agent den Nutzer, „Projekt → Aktuelles Projekt neu laden“ und F5, und Fehler aus dem Ausgabe-Fenster zurückzumelden. Beim Neuladen nicht die alte Szene speichern lassen.
- Netzwerk: Die VM auf dem Rechner hat kein Internet; der Cloud-Container erreicht godotengine.org nicht. Asset-Downloads (z. B. Quaternius, Kenney, Mixamo) muss der Nutzer selbst herunterladen und in den Projektordner legen, oder die Hosts in den Umgebungseinstellungen freigeben.
- Kein Git-Repository bisher.

## Ziel erster Prototyp
Spielbare Karte, 1–2 Infanterie-Trupps (8–12 Mann) pro Seite, Spieler gegen KI. Low-Poly-3D, rudimentäre Animationen, deutsche und sowjetische Soldaten mit passender Bewaffnung. Steuerung ähnlich Gates of Hell, aber einfacher: Soldaten suchen selbst die beste Deckung (Haus, Graben). Realismus: Soldaten sterben schnell, große Reichweiten. Zerstörbare Bäume und Zäune. Panzer und Durchschlag kommen erst später.

## Erledigt
- Schritt 1: Testkarte 400 × 400 m (Dorf mit 6 Häusern, Straßen, Felder, Wald, ~200 Bäume, ~70 Zäune, zwei Grabenlinien, Sandsäcke), RTS-Kamera, Deckungspunkte, umwerfbare Bäume/Zäune (Strg+Klick als Test). Vom Nutzer gestartet, lief.
- Schritt 2: Soldaten (Platzhalter aus Grundformen, Code-Animation), Trupps, Auswahl, Bewegung mit Wegfindung, Formation, automatische Deckungsverteilung, Haltungen V/C/X, Trupp-Leiste. Erster Start brach ab („_spawn: add_child on null“); behoben durch NodePath-Exporte. Korrektur vom Nutzer bestätigt.

## Offene Schritte des Plans
- Schritt 3 (Gameplay-Logic): Schießen mit großer Reichweite, Trefferchance nach Distanz/Haltung/Deckung, schneller Tod, Bäume/Zäune durch Beschuss oder Durchlaufen umwerfbar.
- Schritt 4 (Gameplay-Logic): Gegner-KI (vorrücken, Deckung, Feuer erwidern, Rückzug) und Siegbedingung.
- Grafik (Graphics-Modelling): Platzhalter durch echte Low-Poly-Modelle ersetzen (Soldaten, Waffen, Häuser, Bäume, Zäune), Animationen (gehen, rennen, hocken, liegen, schießen, sterben), Gelände mit eingegrabenen Gräben, Licht und Shader.

## Konzept Strategiekarte und Kampagnen (Entwurf, 21.12.2026)
- `KONZEPT_STRATEGIEKARTE.md` beschreibt die geplante 2D-Strategiekarte im Total-War-Stil (Armeen zusammenstellen, rekrutieren, Wirtschaft und Unterhalt, Bewegung, Kampf bei Kontakt), datengetriebene Kampagnen (zuerst Stalingrad, später Kursk und Pazifik) und die Schnittstelle zum 3D-Gefecht (`BattleRequest`, `BattleResult`, `BattleGateway`). Es ist ein Entwurf zur Abstimmung: Nichts davon ist umgesetzt, die Verträge gelten noch nicht. Offene Fragen an den Nutzer stehen in Abschnitt 11, die Umsetzungsreihenfolge in Abschnitt 10.
- Das ponytail-Plugin war auf diesem Konto nicht verfügbar und wurde nicht benutzt.

## Code-Richtlinien (Vorgabe des Nutzers)
- Strikt objektorientiert (SOLID, Kapselung, Programmieren gegen Schnittstellen).
- GoF-Entwurfsmuster („Design Patterns: Elements of Reusable Object-Oriented Software“) wo immer sinnvoll einsetzen.
- Akribische Dokumentation: Doc-Kommentare (##) an jeder Klasse, Methode und Eigenschaft.
- Vor jeder Weiterentwicklung refaktoriert Gameplay-Logic den bisherigen Code nach diesen Regeln (Auftrag vom 19.12.2026).

## Stil (Vorgabe des Nutzers, 19.12.2026)
- Grafik: Low-Poly, aber „gritty“ und „dark“: entsättigt, schmutzig, düsteres Licht, Dunst, Rauch, Post-Processing. Stimmung ähnlich Call of Duty: World at War (nur als Stimmungsvorbild, keine Kopie).
- Audio: realistisch und angenehm abgemischt, keine schrillen oder übersteuerten Sounds.

## Zwei Rechner, zwei Konten (ab 20.12.2026)
Der Nutzer entwickelt abwechselnd von zwei Computern mit zwei Anthropic-Konten, je nachdem, wo das Nutzungslimit noch nicht erreicht ist. **GitHub (`slava40k/vibecoded-applications`, Ordner `ww2-RTS`) ist die gemeinsame Wahrheit**, nicht der lokale Ordner.
- Beim Start einer Arbeitssitzung: Stand von `main` mit dem lokalen Ordner vergleichen. Liegt auf GitHub Neueres, zuerst das übernehmen, nie blind darüber schreiben.
- **Pull Requests nur auf ausdrückliche Anweisung des Nutzers** (Vorgabe vom 20.12.2026). Ein Arbeitsschritt endet nicht automatisch mit einem PR. Auch Commits und Pushes nur auf Anweisung. Vor einem Rechnerwechsel bittet der Nutzer darum, den Stand zu sichern, dann wird gepusht und der PR erstellt. Ohne diesen Schritt fehlt die Arbeit auf dem anderen Rechner.
- Nur kleine, abgeschlossene Schritte mit klarer Commit-Nachricht. Nicht `.godot/`, `_transfer/` oder `_backup_*` einchecken.
- Neue Zuständigkeiten, Verträge und offene Punkte stehen in dieser Datei. Wer etwas ändert, trägt es hier nach, weil Gesprächsverläufe auf dem anderen Rechner nicht sichtbar sind.
- Gleichzeitig am selben Ort arbeiten nur Agenten eines Rechners. Der Wechsel erfolgt erst, wenn der Stand gepusht ist.

## Zuständigkeiten
Graphics-Modelling besitzt:
- `scenes/environment/*` (Bausteine), Aussehen und Layout von `scenes/maps/*`, `WorldEnvironment`/Licht, Materialien, Shader, ein künftiger Ordner `assets/`.
- `scripts/units/soldier_model.gd` (Modell und Animation des Soldaten).
- `tools/scene_gen/prefabs.py` und `scene.py` (Generator der Bausteine; überschreibt Szenen beim Ausführen). Karten baut seit 20.12.2026 der Terrain-Builder.
- `scripts/graphics/props/*`, `scripts/graphics/scatter/*`, `scripts/graphics/effects/*` (seit der Grafik-Überarbeitung vom 20.12.2026: Aussehen der Bausteine, Bodenbewuchs und Einschläge entstehen zur Laufzeit; Aufbau, Dateiliste und Hinweise zum Zusammenführen stehen in `GRAFIK_UPDATE.md`).
- `scripts/graphics/vehicles/*`, `scenes/vehicles/*` (seit 20.12.2026: Modelle für T-34, Panzer III und Panzer IV mit drehbarem Turm, Rohr, laufenden Ketten und Wrack-Fassung. Nur Optik, keine Kollision und keine Spiellogik. Aufbau, vorgeschlagene Schnittstelle `TankVisual` für eine künftige Panzer-Einheit und Vorschauszene stehen in `PANZER_MODELLE.md`. Seit 21.12.2026 dazu: Mündungsfeuer der Kanone und der MGs im Pixel-Look (`tank_muzzle_blast.gd`, `assets/shaders/pixel_muzzle_flash.gdshader`) und animierter Brand für zerstörte Panzer (`tank_fire.gd`, `assets/shaders/pixel_flame.gdshader`), beschrieben im Abschnitt „Effekte“ derselben Notiz. Gameplay-Logic ruft dafür nur `play_fire`, `play_mg_fire` und `ignite` auf).

Gameplay-Logic besitzt:
- `scripts/core/*` (Grundtypen, Autoloads, GameSetup), `scripts/commands/*`, `scripts/player/*`, `scripts/ui/*`, `scripts/data/*`, `scripts/debug/*`, `scripts/camera/*`, `docs/ARCHITEKTUR.md`.
- `scripts/units/*` außer `soldier_model.gd` (Soldat, Zustände, Trupp, Builder, Strategien, Fabriken).
- `scripts/world/cover_point.gd`, `scripts/world/destructible.gd`, `scripts/world/nav_region.gd`.
- Logik-Knoten in `test_map.tscn`: Navigation (Einstellungen des NavigationMesh), Units, HUD (inkl. Skript `HelpPanel` am Knoten `HUD/Help`), PlayerController, GameSetup, DebugTools.
- Autoloads in `project.godot`: `InputSetup`, `GameEvents`, `SquadRegistry`.
- `scripts/vehicles/*`, `scenes/vehicles/tank_unit_*.tscn`, `scenes/vehicles/tank_firing_range.tscn`, `scenes/vehicles/tank_training_ground.tscn` (seit 21.12.2026: Panzer als Einheit, die steht und von selbst schießt. Kanone mit 300 m Reichweite, Spreng- und Panzergranaten, achsparalleles MG und Bug-MG mit den MG-Daten der Infanterie, Panzerung, Wrack. Regeln, Werte, Schnittstelle `Tank` und Schießstand stehen in `PANZER_KAMPF.md`. Ebenfalls seit 21.12.2026: Fahrwerk, Fahr- und Angriffsbefehl, Auswahl und Rechtsklick-Befehle über einen eigenen `TankController` neben dem `PlayerController`, Übungsplatz `scenes/vehicles/tank_training_ground.tscn`; Steuerung, Werte und offene Punkte stehen in `PANZER_FAHREN.md`. Der Auswahlring `scripts/graphics/vehicles/tank_selection_ring.gd` ist nur Optik und darf von Graphics-Modelling ersetzt werden. Noch nicht auf der Karte und nicht in `GameSetup`).

Audio-Design besitzt:
- `assets/audio/*` (Sounds, .ogg), `default_bus_layout.tres` (Busse: Master, Waffen, Stimmen, Umgebung, Musik, Oberfläche), Sound-Ressourcen (z. B. `AudioStreamRandomizer`), `scripts/audio/*`, `assets/audio/LIZENZEN.md` (Quelle und Lizenz jeder Datei).
- Audio-Skripte reagieren als Observer auf Signale der Spiellogik; sie ändern keinen Spiellogik-Code.
- Platzhalter für die Panzerkanonen (`assets/audio/weapons/f34|kwk39|kwk40/`, erzeugt am 21.12.2026 mit `tools/audio_gen/make_tank_placeholders.py` im Zuge von `PANZER_KAMPF.md`) gehören ebenfalls Audio-Design und dürfen ersetzt werden.

Testing-QA besitzt:
- `tests/*` (Unit-, Integrations- und Systemtests, eigener Test-Runner, Testberichte `tests/BERICHT_*.md`). Ändert keinen Spiel-, Grafik- oder Audio-Code.
- Ablauf (geändert vom Nutzer am 19.12.2026, 19:26): Testing-QA schreibt und führt Tests **nur nach ausdrücklicher Anweisung des Nutzers** aus, nicht mehr automatisch nach jedem Arbeitsschritt. Gameplay-Logic kann QA weiterhin über Änderungen informieren (Dateien, Verhalten, Risiken); QA testet dann erst, wenn der Nutzer es verlangt. Ergebnisse gehen an Gameplay-Logic, das bei Bedarf korrigiert. Rote Tests werden nicht abgeschwächt, nur bei geänderter Spezifikation angepasst.
- Ablage (geändert vom Nutzer am 20.12.2026, 00:40/01:07): Tests liegen künftig im GitHub-Repository Vibecoded-Applications/ww2-RTS (Ordner tests/), nicht mehr dauerhaft lokal. Vor neuen Tests prüft QA zuerst, welche Tests es auf GitHub schon gibt, und füllt nur die Lücken. Neue Tests werden einmal lokal geschrieben und zusammen mit den nötigen Gameplay-Korrekturen ausgeführt, dann ins Repository gepusht und danach lokal gelöscht.
- Tests starten: Szene `tests/run_tests.tscn` (im Editor F6) oder headless `godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn` (Rückgabewert 0 = grün). Godot 4.8 headless lässt sich im Cloud-Container von GitHub-Releases laden (`github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip`), damit können alle Agenten das Spiel automatisch prüfen. Anleitung: `tests/README.md`.
- Die Systemtests prüfen auch Verträge von Graphics (Deckungspunkte erreichbar und nicht in Wänden, Destructibles mit CollisionShape3D am Boden, alle Szenen ladbar) und laden die echte Karte. Änderungen an `test_map.tscn` oder `scenes/environment/*` daher gern vorher mit den Tests prüfen oder QA Bescheid geben.

Terrain-Builder besitzt (seit 20.12.2026):
- Karten und Gelände: `scenes/maps/*` (Layout), Höhenprofile, Kartenformat und Generator, Platzierung von Dörfern, Wäldern, Straßen, Gräben, Kratern, Flaggen- und Startmarkern.
- Ablauf: Der Nutzer zeichnet eine Skizze nach der Zeichenlegende, der Terrain-Builder baut daraus die Karte.
- Werkzeug und Daten (seit 20.12.2026): Generator `tools/map_builder/` (Python, numpy, Pillow; enthält die von Graphics übernommenen `terrain_gen.py` und `trenches.py`), Kartenquellen `maps_src/<karte>/karte.json` plus `relief.png` (16-Bit-Höhenbild, 1 px = 1 m), Skizzenvorlage `maps_src/skizzenvorlage.png`. Bauen: `python3 tools/map_builder/build_map.py maps_src/test_map` (schreibt `scenes/maps/test_map.tscn`, `assets/terrain/test_map_terrain*.tres` und `maps_src/test_map/vorschau.png`). Format, Legende und Ablauf: `docs/KARTENFORMAT.md`.
- Der Generator schreibt die ganze Kartenszene neu, übernimmt aber aus der Vorlage unverändert: `WorldEnvironment`, `Sun`, `PostFX` (Graphics), `Navigation` mit NavigationMesh und Skript, `Units`, `HUD` (mit Kindern), `PlayerController`, `GameSetup`, `DebugTools` (Gameplay). Wer an diesen Knoten etwas in `test_map.tscn` ändert, verliert also nichts. Selbst erzeugt: `Navigation/Ground`, `Village`, `Fences`, `Fortifications`, `Trees`, `Atmosphere`, `OuterGround`, `Craters`, `TrenchProps`, `TrenchCover`, `SpawnPoints`, `RTSCamera`. Neue Knoten anderer Agenten, die erhalten bleiben sollen, bitte dem Terrain-Builder melden (Liste in `tools/map_builder/exporters.py`).
- Format der Gelände-Ressourcen (`TerrainData`, Masken, gleich große 20-m-Grabenkacheln) und von `TrenchProps` (12 Zahlen je Exemplar) bleibt wie mit Graphics vereinbart; Änderungen nur nach Absprache.
- Stand 20.12.2026: Testkarte überführt. Gelände, Dörfer, Straßen, Gräben, Marker und Deckung wie vorher; Bäume, Zäune und Krater neu verteilt (gleiche Gebiete und Anzahlen, jetzt ein Zufallsgenerator je Merkmal). Headless geprüft: alle Marker und 457/457 Deckungspunkte erreichbar, ganze Karte begehbar. Alter Stand: `_backup_terrain/vor_map_builder/`. Nicht mehr benutzt und löschbar: `assets/terrain/test_map_terrain_fine0–2.tres`.
- Graphics-Modelling liefert die Bausteine (Häuser, Bäume, Zäune, Materialien, Shader), Gameplay-Logic die Regeln (Wegfindung, Deckungspunkte, Marker).

Gemeinsame Datei `scenes/maps/test_map.tscn`: Vor einer Änderung neu lesen und nur die eigenen Knoten anfassen. Graphics ändert Gelände/Objekte unter `Navigation/…`, `Decals`, `Atmosphere`, `PostFX` (CanvasLayer 0, nur Farbkorrektur, fängt keine Mausklicks), Licht; Gameplay die Logik-Knoten.

## Verträge zwischen beiden
- Einheiten: 1 Einheit = 1 m. Modelle schauen nach −Z. Spieler im Süden (+Z), Gegner im Norden (−Z).
- Kollisionsebenen: 1 Welt (Boden, Gebäude, Gräben, Sandsäcke), 2 Soldaten, 3 (Wert 4) zerstörbare Objekte. Navigation wird aus statischen Kollisionen der Ebenen 1+3 unter dem Knoten `Navigation` berechnet (Agent-Radius 0,3 m, Höhe 1,75 m, Stufe 0,3 m). Durchgänge müssen mindestens ca. 1,6 m breit sein.
- Deckungspunkte: `Marker3D` mit Skript `CoverPoint` (Eigenschaften `cover_type` LOW/HIGH/WINDOW, `protection` 0–1), lokale −Z zeigt zum Feind. Graphics platziert sie in Bausteinen, Gameplay wertet sie aus.
- Zerstörbare Objekte: Wurzel `StaticBody3D` mit Skript `Destructible`, Ursprung am Fuß (dort kippt es), Methode `knock_down(direction)`, Export `fall_duration`. Eigene Fallanimationen: Unterklasse von `Destructible`, Hook `_play_fall(direction) -> Tween` überschreiben. Seit Schritt 3 Exporte `bullet_hits_to_fell` (Kugeltreffer bis zum Fallen, 0 = kugelfest, -1 = automatisch: Zaun 10, Baum 60) und `trampleable` (-1 automatisch: Zäune ja, Bäume nein).
- Oberflächen für Einschläge: Gameplay erkennt sie an den Szenengruppen (trees/fences = wood, buildings = stone, trenches/sandbags = earth, ground = ground). Graphics kann an jedem Knoten die Metadaten `surface` setzen (z. B. `metal`, `water`), das hat Vorrang.
- Kampfeffekte: Platzhalter-Autoload `CombatEffects` (`scripts/combat/effects/placeholder_combat_effects.gd`, gehört Gameplay bis Graphics übernimmt). Er hört auf `GameEvents.shot_fired`, `bullet_path(from, to, weapon_id, tracer)` und `bullet_impact`. Graphics kann einen eigenen Effekt-Dienst auf dieselben Signale setzen und den Platzhalter-Autoload dann entfernen.
- Soldatenmodell `SoldierModel` (Node3D): `build(faction: int, weapon_id: StringName)` und `update_pose(stance: int, speed: float, delta: float)`; stance 0 stehen, 1 hocken, 2 liegen; faction 0 deutsch, 1 sowjetisch. Neue Animationen (schießen, sterben, rennen) werden als zusätzliche Methoden vereinbart: Gameplay fragt an, Graphics baut sie.
  - Seit Schritt 3 optional (Gameplay ruft sie nur auf, wenn vorhanden): `play_fire()` bei jedem Schuss, `play_hit()` bei Verwundung, `play_death(direction: Vector3)` beim Tod (danach ruft Gameplay `update_pose` nicht mehr auf; ohne `play_death` liegt der Gefallene in der Liegend-Pose), `get_muzzle_position() -> Vector3` (Mündung in Weltkoordinaten; sonst schätzt Gameplay sie).
- Waffen-IDs aus `scripts/data/weapons.gd`: kar98k, mp40, mg34 (deutsch); mosin, ppsh41, dp28 (sowjetisch). Rolle 0 Schütze, 1 Truppführer, 2 MG-Schütze.
- Audio: Gameplay-Logic stellt Spielereignisse als Signale in `GameEvents` bereit; Audio verbindet sich nur dort (nie direkt mit Soldat/Trupp). Vereinbart am 19.12.2026, umgesetzt von Gameplay-Logic in Schritt 3:
  - `shot_fired(weapon_id: StringName, muzzle_position: Vector3, direction: Vector3, faction: Faction.Id)`
  - `bullet_impact(position: Vector3, surface: StringName)`, surface: `ground`, `earth`, `wood`, `stone`, `metal`, `water`, `flesh`
  - `soldier_hit(soldier: Soldier, position: Vector3)`, `soldier_died(soldier: Soldier, position: Vector3)`; Audio liest `soldier.get_faction()`
  - `order_issued(order_kind: StringName, faction: Faction.Id, position: Vector3)`, order_kind: `move`, `stance`, `attack`, `hold_fire`, `fire_at_will`, später `retreat`
  - Zusätzlich seit Schritt 3: `bullet_path(from: Vector3, to: Vector3, weapon_id: StringName, tracer: bool)` und `soldier_suppressed(soldier: Soldier, position: Vector3)`
  - `tree_or_fence_fallen(object: Destructible)`
  - Vorgemerkt: `explosion(position: Vector3, power: float)`
  - Schritte: Audio fragt pro Bild `SquadRegistry.get_all()` → `squad.alive_soldiers()` → `get_real_velocity()`, `get_stance()` ab (nur lesend).
  - Fehlende Signale überspringt Audio ohne Fehler.
- Audio-Dienst: Autoload `AudioService` (Klasse `AudioFacade`, `scripts/audio/audio_service.gd`). Andere Systeme dürfen direkt `AudioService.play_at(&"<id>", position)` oder `AudioService.play_ui(&"ui/click")` aufrufen. Kennung = Ordnerpfad unter `assets/audio/` (z. B. `weapons/kar98k/near`, `voices/de/move`); jeder Ordner mit Audiodateien wird automatisch ein Klang mit Varianten. Testtasten im Debug-Build: F9 Probeschüsse, F10 übrige Klänge (nicht anderweitig belegen). Granaten (vereinbart 19.12.2026): `grenade_thrown(thrower, from, target)`, `grenade_landed(position, surface)`, `grenade_warning(soldier, position)`, `explosion(position, power)`, `soldier_dismembered(soldier, position, part)`. Klänge hinter Welt-Geometrie (Ebene 1) laufen gedämpft über den Bus `Gedaempft`; Grafik-Effekte spielen keinen Ton. Flagge/Rundenende (20.12.2026): `flag_captured` → Hornruf steigend/fallend/neutral aus Sicht der Spielerpartei (`ui/flag_*`), `flag_contested(true)` → Trommel, `match_ended` → Gefechtsklänge stoppen, Fanfare `music/victory` oder `music/defeat` (läuft trotz Pause). Platzhalter neu erzeugen: `python3 tools/audio_gen/make_placeholders.py` im Projektordner; die Stimmen brauchen `espeak-ng` mit MBROLA-Stimme de6, sonst bleiben die vorhandenen Stimmdateien unverändert. Die deutsche MBROLA-Stimme ist nur nicht-kommerziell nutzbar (siehe `assets/audio/LIZENZEN.md`).
- Audio-Rohmaterial (Downloads) liegt in `_audio_rohmaterial/` (mit `.gdignore`, wird nicht importiert). Platzhalter-Sounds heißen `ph_*.wav` und kommen aus `tools/audio_gen/make_placeholders.py` (gehört Audio-Design).
- Tasten: H gehört Gameplay (Feuer halten), R gehört Gameplay (eingliedern), Esc gehört Gameplay (Befehl abbrechen), F8 gehört Gameplay (Nebel des Krieges, nur Debug); F9/F10 gehören Audio.
- Sichtsystem (Gameplay, 19.12.2026): Autoload `VisionService` (`scripts/vision/vision_system.gd`), Werte in `scripts/data/vision_config.gd`. Sicht höchstens 120 m (Entdecken stehend 85 m, hockend 40 m, liegend 17 m), Auge zu Auge; Gelände und Gebäude (Ebene 1) sperren die Sicht, `Destructible` dämpfen nur (Baum 50 %, Zaun 85 %). Für Graphics: Alles, was Sicht sperren soll (Hügel, Mauern, Hecken als Wand), braucht Kollision auf Ebene 1; Bäume als `Destructible` auf Ebene 3. Der Nebel des Krieges schaltet `visible` am Soldaten-Knoten der Gegner um.
- Große Karte und Wegfindung (Gameplay, 19.12.2026): `NavRegion` rechnet das Navmesh in Kacheln von 100 × 100 m über alles, was unter dem Knoten `Navigation` liegt (Kollision Ebene 1 und 3). `Destructible` meldet nach dem Fallen `GameEvents.world_geometry_changed_at(area: AABB)`; nur berührte Kacheln werden neu gerechnet. Startaufstellung über Marker unter `SpawnPoints` (`PlayerSquad1/2`, `EnemySquad1/2`, `EnemyPosition1/2`), Blickrichtung = lokale −Z des Markers. Kamera: `map_half_extent` Standard (500, 500), Zoom bis 220 m.
- Handgranaten (Gameplay, 20.12.2026): Signale in `GameEvents`: `grenade_thrown(thrower, from, target)`, `grenade_landed(position, surface)`, `grenade_warning(soldier, position)` je Soldat, der Deckung sucht, `explosion(position, power)` (1.0 = Handgranate), `soldier_dismembered(soldier, position, part)` je Teil vor `soldier_died`. Modell (optional, Graphics): `play_throw(target)`, `get_hand_position()`, Konstante `THROW_RELEASE`, `dismember(part, direction)` mit &"head", &"arm_l", &"arm_r", &"leg_l", &"leg_r", `play_hit(direction)`. Optik: `res://scenes/effects/grenade_m24.tscn` (deutsch), `grenade_f1.tscn` (sowjetisch) als Kind des Wurfkörpers, `grenade_explosion.tscn` instanziiert `CombatEffects` auf `explosion`; fehlen sie, gibt es Platzhalter. Werte und Regeln: `scripts/data/grenades.gd`, `docs/ARCHITEKTUR.md`.
  - Seit 19.12.2026 abends: `order_issued` kennt zusätzlich die Befehlsarten `run` (Doppel-Rechtsklick, Rennen), `stop` (Halt aus der Befehlsleiste) und `rejoin` (eigenständige Soldaten wieder eingliedern, Taste R).
- Rennen und Icons (Gameplay, 19.12.2026): Rennende Soldaten sind aufrecht und 4,5 m/s schnell (Gehen stehend 3,0 m/s); Gameplay ruft jedes Bild set_running(rennt) und set_aiming(bekämpft ein Ziel) sowie beim Nachladen play_reload() auf; `SoldierModel.update_pose(stance, speed, delta)` bekommt diese Geschwindigkeit, eine Rennanimation kann sich danach richten (`Soldier.is_running()` gibt es ebenfalls). Trupp-Icons zeichnet Gameplay selbst (`scripts/ui/squad_icon.gd`); Graphics kann Grafiken unter `assets/ui/icons/squad_friendly.png` und `squad_hostile.png` ablegen (weiß auf transparent, ca. 40 × 28 px), sie werden dann automatisch verwendet und eingefärbt.
  - Neues Signal für Audio: `GameEvents.enemy_spotted(spotter_squad: Squad, enemy: Soldier, position: Vector3)` bei neuer Sichtung (z. B. Zuruf "Feind gesichtet"); Partei über `spotter_squad.get_faction()`.
- Braucht ein Agent etwas aus dem Bereich des anderen, schreibt er dem anderen Thread, statt die Datei selbst zu ändern.

## Refactoring (19.12.2026)
Auf Wunsch des Nutzers wurde die Spiellogik streng nach OOP und GoF-Entwurfsmustern umgebaut und vollständig dokumentiert, Verhalten unverändert. Details: `docs/ARCHITEKTUR.md`. Die Verträge oben gelten weiter. Kollisionsebenen stehen jetzt als Konstanten in `PhysicsLayers`, Parteien/Haltungen/Rollen in `Faction.Id`, `Stance.Id`, `SoldierRole.Id` (gleiche Zahlenwerte wie vorher). (Der frühere Hinweis zu `tools/scene_gen/map.py` ist erledigt: Karten baut jetzt `tools/map_builder`, der HUD und DebugTools aus der Szene übernimmt.)

## Ordnerübersicht
Siehe `README.md` im Projektordner.

## Gelände (Graphics-Modelling, 19.12.)
- `Navigation/Ground` ist ein `Terrain` (StaticBody3D, Ebene 1, Gruppe "ground" und "terrain"). Mesh und ConcavePolygonShape3D werden in `_ready` aus `assets/terrain/test_map_terrain.tres` gebaut (1-m-Raster), vor dem ersten Navmesh-Backen. Bodenhöhe: `Terrain.height_at(x, z)`.
- Eben auf y = 0: Dorf, Straßen, Spawnzonen, Grabenlinien. Sonst Hügel bis etwa 7,5 m und Senken bis etwa −4,7 m, Hänge ≤ 40° (meist unter 10°).
- Gräben (neu 20.12.): zwei realistische Stellungen je Seite (Feuergraben mit Schützenbuchten und Querwällen, Verbindungsgräben, zweite Linie), erzeugt von `tools/map_builder/trenches.py` (früher `tools/scene_gen/`). Sohle y = −1,2, Wandmaske im Vertex-Alpha. Feine 0,5-m-Kacheln `assets/terrain/test_map_terrain_g*.tres` (alle 20 m groß, sonst greift das Kachel-Lookup in `terrain.gd` nicht); die alten `fine0–2.tres` werden nicht mehr benutzt. Ausstattung (Laufroste, Verschalung, Sandsäcke, Draht, Unterstände) über `TrenchProps` (`scripts/graphics/trench_props.gd`, `instances`: Typ → PackedFloat32Array mit 12 Floats je Exemplar). Navigation: Rampen nach hinten hinter jedem dritten Querwall und Ausgänge der zweiten Linie alle 70 m, sonst ist das Niemandsland eingeschlossen. Lange Pfade brauchen `path_search_max_polygons` 100000. Deckung: Knoten `TrenchCover` (265 Punkte; seit QA-Runde 6 alle HIGH-Punkte mit Wand davor, keine auf Rampen). `FlagCover` gibt es nicht mehr: die Sandsäcke an der Flagge bringen ihre Deckungspunkte selbst mit.
- Flaggen-Optik (Graphics, 20.12.): `scenes/objectives/flag.tscn` mit `scripts/graphics/flag_visual.gd` und `assets/shaders/flag_cloth.gdshader`. 6-m-Holzmast mit Sandsackring, Ursprung am Mastfuß, keine Kollision. Tuchhöhe 1,4–5,9 m nach dem Betrag von `control`, Farbe nach dem Vorzeichen (grau mit Balkenkreuz bzw. rot mit gelbem Stern), bei 0 nach dem Besitzer, neutral weiß.
- Krater: Knoten `Craters` mit CoverPoints (LOW, 0,5) am inneren Hang großer Krater, je einer nach Norden und Süden.
- `Decals` gibt es nicht mehr; Wege und Felder sind Farbmasken im Gelände-Shader.
- Gelände und Karte erzeugt seit 20.12.2026 `tools/map_builder/build_map.py maps_src/test_map` (Terrain-Builder, überschreibt `test_map.tscn` bis auf die übernommenen Knoten).

- Flagge und Gegner-KI (Gameplay, 20.12.2026): Signale in `GameEvents`: `flag_captured(faction, position)` (Halter gewechselt, −1 = neutralisiert), `flag_contested(contested, position)`, `match_ended(winner, reason)` mit `&"score"`, `&"elimination"` oder `&"draw"` (beide Seiten zugleich ausgelöscht, dann winner = −1; Typ von winner ist int). Flaggen-Optik (optional, Graphics): `res://scenes/objectives/flag.tscn`, Wurzel Node3D mit `set_owner_faction(faction: int)` (−1 neutral, 0 deutsch, 1 sowjetisch) und `set_progress(control: float)` (−1 sowjetisch … +1 deutsch), sonst Platzhalter-Mast. Marker: `SpawnPoints/Flag`; `EnemyPosition1/2` = Sammelpunkte der KI beim Rückzug, Gegner starten mit KI an `EnemySquad1/2`. Regeln: `docs/ARCHITEKTUR.md`.
- Schießen in Bewegung und Einzelsoldaten-Icons (Gameplay, 20.12.2026): Ob und wie genau in Bewegung geschossen wird, steht je Waffengattung in `Weapons.MOVING_FIRE` (walk_fire, run_fire, moving_reach; MG 0 = nur im Stand). Das Modell bekommt `set_aiming(true)` jetzt auch im Gehen und Rennen, wenn die Waffe das erlaubt. Eigenständige Soldaten haben ein `SoldierIcon` (optionale Grafik `res://assets/ui/icons/soldier_detached.png`, eingefärbt). Der F1-Hilfetext steht in `scripts/ui/help_panel.gd` (`HelpPanel.HELP_TEXT`), nicht mehr in der Karte: Kartengenerator muss nur `HUD/Help` (PanelContainer mit Skript) samt `Label` anlegen.
