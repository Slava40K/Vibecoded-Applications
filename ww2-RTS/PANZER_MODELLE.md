# Panzermodelle (20.12.2026)

Diese Notiz ist für den anderen Rechner und für die anderen Agenten gedacht. Sie beschreibt die Modelle für T-34, Panzer III und Panzer IV, die Graphics-Modelling im Stil der Grafik-Überarbeitung (`GRAFIK_UPDATE.md`) gebaut hat.

**Nachtrag 21.12.2026:** Inzwischen gibt es die Panzer-Einheit mit Kanone und MGs, siehe `PANZER_KAMPF.md`. `TankVisual` hat dafür Marken für beide MGs und ein Mündungsfeuer bekommen. Am selben Tag kamen das Mündungsfeuer im Pixel-Look und der Brand zerstörter Panzer dazu, siehe Abschnitt „Effekte“. Der folgende Absatz beschreibt den Stand vom 20.12.

**Umfang:** Es sind nur Modelle. Es gibt keine Panzer-Einheit, keine Kollision, keine Wegfindung und keine Kampflogik. Soldaten, Waffen, Karte und alle vorhandenen Dateien bleiben unverändert, der Arbeitsschritt fügt nur neue Dateien hinzu (plus diese Notiz und je einen Verweis in `HANDOFF.md` und `GRAFIK_UPDATE.md`).

**Grundlage:** Der Stand baut auf der Grafik-Überarbeitung auf (`PropMeshBuilder`, `PropMaterials`, `pixel_surface.gdshaderinc`). Ohne sie laufen die Panzer nicht.

## Was es gibt

| Panzer | Vorbild | Szene | Dreiecke |
|---|---|---|---|
| T-34 | T-34/76 Modell 1942, Sechskant-Turm, 76-mm-Kanone F-34 | `scenes/vehicles/tank_t34.tscn` | 6.080 bis 6.350 |
| Panzer III | Ausf. L, lange 5-cm-Kanone | `scenes/vehicles/tank_panzer3.tscn` | 7.392 bis 7.464 |
| Panzer IV | Ausf. G, lange 7,5-cm-Kanone mit Mündungsbremse | `scenes/vehicles/tank_panzer4.tscn` | 8.840 bis 8.912 |

- **Maßstab und Lage:** 1 Einheit = 1 m, Maße nach dem Original (T-34 etwa 6,1 × 3,1 m, Panzer III 5,6 × 2,9 m, Panzer IV 6,0 × 2,9 m, jeweils ohne Rohr). Der Panzer schaut nach −Z, der Ursprung liegt am Boden unter der Wannenmitte.
- **Details:** schräge Panzerplatten, Fahrer- und Turmluken, Sehschlitze, Bug-MG, Kommandantenkuppel (deutsche Panzer), Lüfter, Motorgitter, Auspuff, Kettenabdeckungen, Laufrollen mit Gummibandagen, Treib- und Leiträder mit Speichen, Stützrollen, Schwingarme und Federpakete, einzelne Kettenglieder, Ersatzkettenglieder, Abschleppseil, Werkzeug, Kanister, Zusatztanks (T-34), Gepäckkasten am Turm, Antenne, roter Stern beziehungsweise Balkenkreuz.
- **Drei Varianten je Typ** (0 bis 2) unterscheiden sich in Gepäck, Beschädigung der Kettenabdeckungen und Kennzeichen. Steht `variant` auf −1, entscheidet die Position, damit nebeneinander stehende Panzer nicht gleich aussehen und der Aufbau trotzdem reproduzierbar bleibt.
- **Wrack:** `wrecked = true` zeigt denselben Panzer ausgebrannt: Lack verrußt und verrostet, Luken offen, Turm verdreht und leicht gekippt, Rohr gesenkt, linke Kette abgeworfen, Zusatztanks und Gepäck fehlen.
- **Schmutz und Verschleiß:** Schlamm am Laufwerk und an der Unterwanne, Rost und Abplatzer im Lack, dunkle Laufspuren. Turm und Rohr bleiben ohne Schlamm.

## Wie es gebaut ist

Alles entsteht wie die Bausteine der Umgebung zur Laufzeit aus Code, es gibt keine Modell- oder Texturdateien. Die Panzer benutzen denselben Pixel-Shader (`pixel_surface.gdshaderinc`) und dieselbe Texeldichte wie Häuser und Sandsäcke, deshalb passen Pixelraster, Lichtstufen und Farbstimmung zusammen.

| Datei (`scripts/graphics/vehicles/`) | Aufgabe | Muster |
|---|---|---|
| `tank_blueprint.gd` | Maße eines Typs: Wanne, Drehpunkte von Turm und Rohr, Richtbereich, Laufwerk | Fabrikmethode `for_kind` |
| `tank_materials.gd` | Lacke, Kette, Gummi, Stahl, Kennzeichen, verbrannte Fassungen | Fliegengewicht |
| `armor_kit.gd` | Panzerplatten, Körper aus Querschnitten, Griffe, Stern, Balkenkreuz. Flächen werden selbst nach außen gedreht | Hilfsklasse |
| `track_layout.gd` | Verlauf der Kette um alle Räder, Kettenglieder für eine Laufphase | |
| `tank_mesh_builder.gd` | Ablauf des Aufbaus und gemeinsames Laufwerk | Erbauer, Schablonenmethode |
| `t34_mesh_builder.gd` | Form des T-34 | Unterklasse |
| `panzer_shape.gd`, `panzer_mesh_builder.gd` | Form von Panzer III und IV (ein Erbauer, zwei Maßsätze) | Unterklasse |
| `tank_parts.gd` | Ergebnis: Wanne, Turm, Blende, Rohr, Kettenphasen | Datenobjekt |
| `tank_mesh_library.gd` | Baut jede Kombination aus Typ, Variante und Zustand einmal und teilt sie | Fliegengewicht, Fabrikmethode |
| `tank_visual.gd` | Der Knoten in der Szene: setzt die Teile zusammen, dreht Turm und Rohr, lässt Ketten laufen | |
| `tank_preview.gd` | Vorschauszene | |

Ein neuer Panzertyp braucht einen Eintrag in `TankBlueprint.Kind`, einen Bauplan und einen Erbauer (oder einen weiteren Maßsatz in `panzer_shape.gd`). `TankVisual` und die Bibliothek bleiben unverändert.

**Ketten:** Für jede Kette gibt es vier vorgebaute Meshes, in denen die Glieder jeweils um ein Viertel der Gliedlänge versetzt sind. `set_track_travel` wählt daraus nach dem gefahrenen Weg. Das kostet zur Laufzeit nichts und sieht aus der RTS-Kamera wie eine laufende Kette aus. Die Laufrollen drehen sich nicht mit.

## Knotenbaum

Die Szenen enthalten nur die Wurzel mit `tank_visual.gd`. Die Kinder entstehen beim Start und werden nicht gespeichert:

```
TankT34 (Node3D, TankVisual)
├─ Hull (MeshInstance3D)        Wanne, Laufwerk, Anbauteile
├─ TrackLeft, TrackRight        Ketten
└─ Turret (Node3D)              dreht um y
   ├─ TurretMesh
   └─ Gun (Node3D)              schwenkt um x
      ├─ Mantlet, Barrel        Blende und Rohr
      ├─ Muzzle (Marker3D)      Mündung, beim Schuss mit Kind MuzzleBlast
      └─ CoaxMuzzle (Marker3D)  achsparalleles MG, beim Schuss mit Kind MgFlash
├─ BowMg (Marker3D)             Bug-MG, beim Schuss mit Kind MgFlash
└─ Fire (TankFire)              nur wenn der Panzer brennt oder gebrannt hat
   ├─ Flame0 … Flame3           Flammenzungen der Brandherde
   └─ Light                     flackernder Feuerschein
```

## Schnittstelle für Gameplay-Logic (Vorschlag)

`TankVisual` ist wie `SoldierModel` reine Optik. Eine künftige Panzer-Einheit hängt die Szene als Kind unter ihren eigenen Körper und ruft:

| Aufruf | Wirkung |
|---|---|
| `build(kind, variant = -1, wrecked = false)` | Typ, Variante und Zustand wechseln (zum Beispiel nach der Zerstörung auf Wrack) |
| `set_turret_yaw(radians)` / `get_turret_yaw()` | Turm drehen, positiv = nach links |
| `set_gun_elevation(radians)` / `get_gun_elevation()` | Rohr heben oder senken, wird auf den Richtbereich des Typs begrenzt |
| `aim_at(target) -> bool` | Turm und Rohr sofort auf einen Punkt richten, `false` wenn das Ziel außerhalb des Richtbereichs liegt |
| `set_track_travel(left, right)` | Ketten nach gefahrenem Weg in Metern stellen, beim Wenden gegenläufig |
| `play_fire()` | Rohrrücklauf und Mündungsfeuer der Kanone abspielen (ohne Ton) |
| `play_mg_fire(coaxial)` | Kleines Mündungsfeuer am achsparallelen MG (`true`) oder am Bug-MG (`false`) |
| `ignite(burn_time = -1, smolder_time = -1) -> TankFire` | Panzer in Brand setzen, negative Zeiten nehmen die Vorgaben (50 s Brand, 150 s Schwelen) |
| `extinguish()`, `is_burning()`, `get_fire()` | Brand löschen und abfragen |
| `burning` (Export) | Das Modell brennt von Anfang an, gedacht für Wracks als Kulisse |
| `get_muzzle_position()`, `get_muzzle_direction()` | Mündung und Schussrichtung in Weltkoordinaten |
| `get_blueprint()` | Maße für Kollision und Logik: `hull_bounds()`, `turret_pivot`, `elevation_min/max`, `faction`, `caliber` |

Die Partei steht als Zahl im Bauplan (`FACTION_GERMAN = 0`, `FACTION_SOVIET = 1`), passend zu `Faction.Id`.

## Effekte: Mündungsfeuer und Brand (21.12.2026)

Beide Effekte sind im Pixel-Look der Grafik-Überarbeitung gezeichnet: undurchsichtige Pixel in festen Rastern, harte Farbstufen statt weicher Verläufe, Animation in Einzelbildern statt fließend. Das frühere Mündungsfeuer aus zwei durchscheinenden, weich überblendeten Flächen ist ersetzt.

**Mündungsfeuer der Kanone** (`scripts/graphics/vehicles/tank_muzzle_blast.gd`, Shader `assets/shaders/pixel_muzzle_flash.gdshader`):

- Eine Stichflamme nach vorn, die sich um die Rohrachse zur Kamera dreht, und ein Stern quer zur Mündung. Beide laufen in 7 Einzelbildern über 0,21 s vom weißen Kern über Gelb und Orange zu dunklem Rot und zerfallen am Ende in einzelne Rauchpixel.
- Die Länge folgt dem Kaliber (38 Kaliberlängen: T-34 etwa 2,9 m, Panzer III 1,9 m, Panzer IV 2,85 m).
- Der Panzer IV hat laut Bauplan eine Mündungsbremse (`TankBlueprint.muzzle_brake`) und zeigt zusätzlich zwei Flammen schräg zur Seite samt seitlichem Qualm.
- Dazu Funken, Feuerballen, Pulverqualm, der nach vorn zieht und aufsteigt, ein Staubring am Boden unter der Mündung und ein kurzer Lichtblitz. Die Teilchen kommen aus `PixelFX.burst`.
- Der Knoten hängt als `MuzzleBlast` an der Mündungsmarke und entfernt sich nach 4,8 s selbst.

**Mündungsfeuer der MGs:** dieselbe Klasse in klein (`TankMuzzleBlast.for_machine_gun()`, 0,55 m lang, 0,06 s, ohne Licht und Teilchen). Die MG-Stationen rufen bei jedem Schuss `TankVisual.play_mg_fire` auf.

**Brennender Panzer** (`scripts/graphics/vehicles/tank_fire.gd`, Shader `assets/shaders/pixel_flame.gdshader`):

- Vier Brandherde: der Hauptbrand über der Motorabdeckung, zwei kleinere daneben und eine Flamme aus der Turmluke. Die Stellen stehen im Bauplan (`engine_deck`, `turret_hatch`).
- Jede Flamme ist eine aufrechte Fläche, die sich zur Kamera dreht und sich ihr entgegenneigt, damit sie auch aus der steilen RTS-Kamera Höhe zeigt. Sie flackert mit 11 Bildern je Sekunde.
- Dazu Feuerballen und Funken an jedem Brandherd, eine dunkle Rauchsäule, die mit dem Wind abzieht, ein flackernder Feuerschein und ein Brandfleck am Boden, der liegen bleibt.
- Ablauf: Auflodern (1,4 s), Vollbrand (`burn_time`, Vorgabe 50 s), Ausgehen (12 s, die Flammen werden kleiner), Schwelen (`smolder_time`, Vorgabe 150 s, nur noch dünner grauer Rauch), aus. Das Signal `phase_changed` meldet jeden Wechsel.
- `Tank.destroy()` zündet das Wrack an. Wracks als Kulisse brennen mit dem Export `burning` oder mit `ignite()`.
- Der Brand trägt die Gruppe `smoke_columns` absichtlich nicht, damit Häuser neben einem Wrack nicht zur Brandruine werden.

Alle Flammen einer Sorte teilen sich Mesh und Material, Zufall und Fortschritt kommen je Flamme als Instanzwert in den Shader.

## Vorschauszene

`scenes/vehicles/tank_preview.tscn` öffnen und F6 drücken. Die Szene zeigt alle drei Panzer und zwei Wracks auf einem Stück Gelände mit Schlammweg, Kratern, Bäumen, Zaun, Sandsäcken und Häusern, mit dem Licht und der Nachbearbeitung der Testkarte. Die Kamera kreist, Türme schwenken, der T-34 fährt vor und zurück, alle paar Sekunden feuert ein Panzer. Das Wrack des Panzer IV brennt von Anfang an.

Tasten: 1/2/3 = Panzer aus der Nähe, 4 = Übersicht, 5 = brennendes Wrack, Leertaste = alle feuern, M = alle MGs feuern, B = Wracks anzünden oder löschen, Pfeiltasten = Kamera drehen und zoomen, P = Bewegung anhalten.

Die Szene gehört nicht zum Spiel und wird von keiner Karte benutzt.

## Tests

- Neu: `tests/unit/test_tank_models.gd` (14 Tests: Baupläne, Materialien, Flächenrichtung, Kettenverlauf, Vollständigkeit und Größe der Modelle, geteilte Meshes) und `tests/integration/test_tank_visuals.gd` (11 Tests: Knotenbaum, Turm, Rohr, Zielen, Ketten, Rücklauf, Wrack, Typwechsel, Vorschauszene ohne Fehler).
- Gesamtlauf vor der Arbeit (Stand der Grafik-Überarbeitung): 803 Tests, 802 grün, 1 übersprungen.
- Gesamtlauf mit den Panzern: 828 Tests, 826 grün, 1 übersprungen, 1 rot. Rot war `integration/test_nav_tiles.gd::test_nav_ready_means_every_tile_is_queryable`, der schon in `GRAFIK_UPDATE.md` als reihenfolge- oder zeitabhängig beschrieben ist. Allein ausgeführt (`--filter=test_nav_tiles`) lief er direkt danach mit 7 von 7 grün. Die 25 neuen Tests sind grün.

- Nachtrag 21.12.2026 (Effekte): neu `tests/integration/test_tank_effects.gd` (15 Tests: Aufbau und Ablauf des Mündungsfeuers, Mündungsbremse, geteilte Materialien, MG-Mündungsfeuer am Modell und im Gefecht, Brandherde, Phasen des Brands, Löschen, Umbau, brennendes Wrack nach `Tank.destroy()`, Tasten der Vorschau). Gesamtlauf danach: 913 Tests, 912 grün, 1 übersprungen, keiner rot.

## Offene Punkte

- **Keine Kollision und keine Spiellogik.** Bekommt die Einheit später einen Körper, sollte er die Metadaten `surface = metal` tragen, damit Einschläge Funken zeigen (siehe `GRAFIK_UPDATE.md`, Punkt 4).
- **Laufrollen, Treib- und Leiträder drehen sich nicht**, nur die Kettenglieder laufen. Aus der RTS-Kamera fällt das kaum auf.
- **Kein Ton aus der Optik.** `play_fire` zeigt Rücklauf und Mündungsfeuer, den Knall spielt die Spiellogik über `GameEvents`. Der Brand hat noch kein Geräusch.
- **Der Brand ist nur Optik.** Er richtet keinen Schaden an, zündet nichts an und verdeckt keine Sicht. Ein Wrack brennt immer, es gibt keine Zerstörung ohne Feuer.
- **Feuer und Mündungsfeuer sind nur mit Software-Vulkan in der Cloud geprüft.** Größe, Helligkeit und Dauer sollten am Spielrechner aus der RTS-Kamera noch einmal angesehen werden.
- **Leistung ist nicht auf echter Grafik-Hardware gemessen.** Die Bilder entstanden mit Software-Vulkan in der Cloud. Ein Panzer besteht aus sechs Zeichenobjekten mit geteilten Meshes und Materialien.
- **Keine Tarnanstriche oder taktischen Nummern.** Die deutschen Panzer sind panzergrau, der T-34 ist olivgrün (4BO).
- Das ponytail-Plugin aus den Projektanweisungen war auf diesem Konto auch bei der erneuten Prüfung nicht verfügbar und wurde deshalb nicht benutzt.
