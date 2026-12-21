# Grafik-Überarbeitung (20.12.2026)

Hinweis an den anderen Rechner: Diese Arbeit wurde auf dem zweiten Konto gemacht, weil das Nutzungslimit des ersten aufgebraucht war. Sie liegt auf dem Zweig `claude/project-thread-wab791` und kommt per Pull Request nach `main`. Ausgangspunkt war `main` (Stand `dbf7e6d`). Der offene Zweig `gameplay/trupps-verstaerkung` wurde nicht angefasst.

Auftrag des Nutzers: Stil bleibt „dark & gritty“ und Low-Poly mit Pixel-Shading, aber mit drastisch mehr Polygonen, deutlich mehr Pixeln und viel mehr Details (Büsche, Gräser, zerbombte Häuser, weggesprengte Bäume, mehr Haus-Varianten). Kugeleinschläge sollen Erd-, Stein- oder Blutteilchen und eine pixelige Staub- oder Blutwolke zeigen. Soldaten und Waffen bleiben unverändert.

## Was sich geändert hat

**Pixel-Shader.** Ein gemeinsamer Baustein `assets/shaders/pixel_surface.gdshaderinc` (genutzt von `pixel_surface.gdshader` und `pixel_foliage.gdshader`) rastet die Farbe im Weltraum auf ein Pixelraster ein, zeichnet Muster (Ziegel, Bretter, Putz, Schindeln, Stroh, Rinde, Laub, Sandsack-Gewebe, verkohltes Holz), Schmutz am Sockel und Laufspuren und stuft das Licht in fünf Stufen ab. Der Gelände-Shader `terrain.gdshader` ist dreimal so fein (12 statt 4 Pixel je Meter) und zeigt Kiesel, Furchen auf Feldern und Pfützen in Kratern. Die Namen der Uniforms sind gleich geblieben. `grime.gdshader` (Soldaten) und `pixel_particle.gdshader` sind unverändert.

**Bäume.** Sechs Arten mit je mehreren Varianten: Fichte, Kiefer, Birke, toter Baum, abgebrochener Stamm, verbrannter Stamm. 190 bis 1580 Dreiecke je Baum (vorher rund 40). Nahe an Kratern stehen überwiegend zersplitterte und verbrannte Stämme.

**Bodenbewuchs.** Gras, hohes dürres Gras, Stoppeln auf Feldern, Farn, Büsche, Feldsteine, Baumstümpfe, liegende Stämme und Auswurf an Kratern. Der Bewuchs steht nicht in der Kartenszene, sondern wird zur Laufzeit rund um die Kamera in Kacheln als MultiMesh gestreut (`GroundScatter`, Kind von `Terrain`). Was wo wächst, entscheiden die Schichten in `scatter_layer.gd` anhand der Gelände-Masken (Wiese, Feld, Weg, Krater, Wald).

**Häuser.** Sieben Bauweisen (weißer Putz, ockerfarbener Putz, Backstein, Blockhaus, Scheune, grauer Putz, Backstein mit Strohdach) in vier Zuständen: intakt, verwittert, zerschossen, ausgebrannt. Rund 2500 bis 2740 Dreiecke je Haus (vorher rund 250). Mit Fensterrahmen, Läden, Türen, Schornstein, Dachsparren, Löchern im Dach, Schutt und eingestürzten Wänden.

**Zäune und Sandsäcke.** Koppelzaun, Lattenzaun und zerbrochener Zaun in je drei Varianten (198 bis 332 Dreiecke, vorher 48). Sandsäcke als 14 einzeln geformte Säcke in drei Varianten (1456 Dreiecke, vorher 168).

**Einschläge.** Die graubraune beziehungsweise dunkelrote Kugel ist ersetzt. Jeder Treffer wirft jetzt Teilchen aus, die unter Schwerkraft fallen, und hinterlässt eine pixelige Wolke: Erde und Staub bei Boden, Splitter bei Holz, Steinbrocken und heller Staub bei Stein, Funken bei Metall, Spritzer bei Wasser, Blutstropfen und Blutnebel bei Soldaten. Die Teilchen sprühen nach oben und zurück in Richtung des Schützen (Richtung aus dem letzten `shot_fired`).

## Wie es gebaut ist

- **Aussehen entsteht zur Laufzeit.** Jeder Baustein in `scenes/environment/` hat einen Knoten `Visual` (MeshInstance3D) mit einem Skript, das von `PropVisual` erbt (Schablonenmethode). Es wählt aus der Weltposition eine Variante (`PropRandom`, fester Startwert je Position, also bei jedem Start gleich) und holt das Mesh aus einer Bibliothek (`TreeMeshLibrary`, `FenceMeshLibrary`, `SandbagMeshLibrary`, `HouseMeshBuilder`). Die Meshes werden je Variante einmal gebaut und geteilt (Fliegengewicht).
- **Die Kartenszene `test_map.tscn` wurde nicht verändert.** Sie instanziert weiter dieselben Bausteine und bekommt das neue Aussehen automatisch.
- **Welches Haus eine Ruine wird,** entscheidet `HouseVisual.damage_at`: ausgebrannt im Umkreis von 12 m um eine Rauchsäule (Gruppe `smoke_columns`), zerschossen nahe an Kratern, sonst zu 45 % intakt, 35 % verwittert und der Rest zerschossen.
- **Einschläge:** `ImpactProfile` (Fliegengewicht je Oberfläche) beschreibt die Schichten, `ImpactEffects` hält je Oberfläche einen Prototyp und dupliziert ihn pro Treffer. Höchstens 48 Effekte gleichzeitig, weit entfernte Treffer bekommen nur die Wolke.

## Geänderte und neue Dateien

Neu:
- `assets/shaders/pixel_surface.gdshaderinc`, `pixel_surface.gdshader`, `pixel_foliage.gdshader`
- `scripts/graphics/props/*` (14 Skripte: Mesh-Baukasten, Materialien, Zufall, Bibliotheken und `*_visual.gd`)
- `scripts/graphics/scatter/*` (`ground_scatter.gd`, `scatter_layer.gd`, `scatter_sample.gd`)
- `scripts/graphics/effects/impact_effects.gd`, `impact_profile.gd`
- `tests/unit/test_prop_models.gd` (29 Tests), `tests/integration/test_environment_visuals.gd` (16 Tests)

Geändert:
- `assets/shaders/terrain.gdshader`
- `scenes/environment/tree.tscn`, `house.tscn`, `fence.tscn`, `sandbags.tscn` (neu erzeugt), `smoke_column.tscn` (nur Gruppe `smoke_columns` am Wurzelknoten)
- `scripts/graphics/terrain.gd` (Gruppe `terrain`, `mask_at`, `has_fine_patch_at`, `crater_amount_near`, `find_for`, startet den Bodenbewuchs), `scripts/graphics/terrain_data.gd` (`mask_at`)
- `scripts/combat/effects/placeholder_combat_effects.gd` (nur der Einschlags-Teil: `_on_bullet_impact` ruft `ImpactEffects.spawn`, die alten Kugel-Prototypen sind entfernt)
- `tools/scene_gen/prefabs.py`, `tools/scene_gen/scene.py` (erzeugen die Bausteine jetzt mit `Visual`-Knoten)
- `HANDOFF.md` (eine Zeile, die auf diese Datei verweist)
- Zwölf `.wav.import`-Dateien unter `assets/audio/voices/{de,ru}/{rejoin,run,stop}/`. Godot erzeugt sie beim Import für die schon vorhandenen Sprachaufnahmen, in `main` fehlten sie. Sie sind Byte für Byte gleich mit den Dateien, die `gameplay/trupps-verstaerkung` hinzufügt, und führen deshalb zu keinem Konflikt. An den Aufnahmen selbst wurde nichts geändert.

## Beim Zusammenführen mit `gameplay/trupps-verstaerkung` beachten

Bewusst **nicht** angefasst wurden die Dateien, die der Gameplay-Zweig ändert: `scenes/maps/test_map.tscn`, `assets/terrain/test_map_terrain.tres`, `project.godot`, `README.md`, `docs/*`, `maps_src/*`, `tools/map_builder/*`, `scripts/graphics/soldier_meshes.gd`, `scripts/units/*`, `scripts/combat/shot_resolver.gd`, `scripts/core/game_events.gd`, Audio-Aufnahmen und Icons. Eine Probe-Zusammenführung mit dem Stand `413a71e` des Gameplay-Zweigs lief ohne Konflikt durch (`HANDOFF.md` führt Git automatisch zusammen). Im zusammengeführten Stand lud das Projekt ohne Skriptfehler, und die Tests für Kampfeffekte (6), Bausteine in der Szene (16) und Modelle (29) liefen grün. Der Gesamtlauf aller Tests wurde im zusammengeführten Stand nicht wiederholt.

Worauf es ankommt:
1. **Drei Flaggen und neue Kartenobjekte** bekommen das neue Aussehen ohne weitere Arbeit, solange die Karte die Bausteine aus `scenes/environment/` instanziert. Der Bodenbewuchs liest die Gelände-Masken zur Laufzeit und passt sich einer neu erzeugten Karte an.
2. **Kollision, Deckungspunkte, Gruppen und Skripte der Bausteine sind unverändert.** Ruinen sind nur optisch eingestürzt. Die Kollision eines Hauses bleibt der volle Kasten mit 3 m hohen Wänden, damit Navigation, Deckung und Schusslinien gleich bleiben. Soll eine Ruine begehbar oder durchschießbar werden, ist das eine eigene Aufgabe für Gameplay und Terrain-Builder.
3. **`tools/scene_gen/prefabs.py` überschreibt die Bausteine.** Die Maße dort (Haus 6 × 8 m, Wandhöhe 3 m) müssen zu den Konstanten in `house_mesh_builder.gd` passen.
4. **Einschläge brauchen das Signal `bullet_impact` mit Oberflächennamen** (`ground`, `earth`, `wood`, `stone`, `metal`, `water`, `flesh`). Unbekannte Namen fallen auf `ground` zurück. Ändert der Gameplay-Zweig die Signatur von `shot_fired` oder `bullet_impact` in `game_events.gd`, muss `placeholder_combat_effects.gd` angepasst werden.
5. **Ausgebrannte Häuser hängen an der Gruppe `smoke_columns`.** Wer Rauchsäulen auf der Karte versetzt, versetzt damit auch die Brandruinen.
6. **Neue Truppentypen:** Der Blut-Einschlag ist an die Oberfläche `flesh` gebunden und nicht an eine Soldatenklasse, er gilt also für alle Typen.

## Leistung

- Bodenbewuchs wird in Kacheln mit festem Zeitbudget je Bild aufgebaut (1,5 ms im Normalfall, 6 ms beim Aufholen) und blendet mit der Entfernung aus. Dichte und Sichtweiten stehen in `scatter_layer.gd`.
- Alle Bausteine teilen sich je Variante ein Mesh und je Art ein Material, deshalb bleibt die Zahl der Zeichenaufrufe trotz höherer Polygonzahl im Rahmen.
- Auf echter Grafik-Hardware wurde nicht gemessen. Die Bilder entstanden mit Software-Vulkan (lavapipe) in der Cloud, das sagt nichts über die Bildrate aus. Falls es ruckelt, zuerst die Dichte der Gras-Schicht in `scatter_layer.gd` senken.

## Tests

- Stand vorher (`main`): 758 Tests, 756 grün, 1 übersprungen, 1 rot.
- Stand jetzt: 803 Tests, 801 grün, 1 übersprungen, 1 rot (45 neue Tests).
- Der eine rote Test ist in beiden Ständen derselbe: `integration/test_nav_tiles.gd::test_nav_ready_means_every_tile_is_queryable`. Er schlägt nur im Gesamtlauf fehl und ist allein ausgeführt (`--filter=test_nav_tiles`) zweimal mit 7 von 7 grün durchgelaufen. Er hängt also von Reihenfolge oder Zeitverhalten ab und hat mit der Grafik nichts zu tun. Das sollte sich Testing-QA ansehen.
- Nach dem letzten Gesamtlauf wurde nur noch ein Farbwert des Grases geändert.

## Bekannte Grenzen und offene Punkte

- Der Kompatibilitäts-Renderer (OpenGL) liest die Zusatzdaten eines MultiMesh nur richtig, wenn auch Farben eingeschaltet sind. `GroundScatter` schreibt deshalb immer Farbe und Zusatzdaten. Außerdem erscheinen Teilchen dort dunkler als in Forward+. Das Spiel nutzt Forward+, dort stimmen die Farben.
- Schützengräben (`trench.tscn`) sind unverändert.
- Einschusslöcher, die auf Wänden oder am Boden zurückbleiben, gibt es noch nicht.
- Das ponytail-Plugin aus den Projektanweisungen war auf diesem Konto nicht verfügbar und wurde deshalb nicht benutzt.

## Nachtrag: Panzermodelle (20.12.2026)

Auf diesem Stand bauen die Modelle für T-34, Panzer III und Panzer IV auf (`scripts/graphics/vehicles/*`, `scenes/vehicles/*`). Sie benutzen `PropMeshBuilder`, `PropMaterials` und den Pixel-Shader dieser Überarbeitung, ändern daran aber nichts. Aufbau, Schnittstelle für Gameplay, Vorschauszene und offene Punkte stehen in `PANZER_MODELLE.md`.
