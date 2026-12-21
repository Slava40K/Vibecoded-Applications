# Panzermodelle (20.12.2026)

Diese Notiz ist für den anderen Rechner und für die anderen Agenten gedacht. Sie beschreibt die Modelle für T-34, Panzer III und Panzer IV, die Graphics-Modelling im Stil der Grafik-Überarbeitung (`GRAFIK_UPDATE.md`) gebaut hat.

**Nachtrag 21.12.2026:** Inzwischen gibt es die Panzer-Einheit mit Kanone und MGs, siehe `PANZER_KAMPF.md`. `TankVisual` hat dafür Marken für beide MGs und ein Mündungsfeuer bekommen. Der folgende Absatz beschreibt den Stand vom 20.12.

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
      └─ Muzzle (Marker3D)      Mündung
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
| `play_fire()` | Rohrrücklauf abspielen (ohne Ton und Mündungsfeuer) |
| `get_muzzle_position()`, `get_muzzle_direction()` | Mündung und Schussrichtung in Weltkoordinaten |
| `get_blueprint()` | Maße für Kollision und Logik: `hull_bounds()`, `turret_pivot`, `elevation_min/max`, `faction`, `caliber` |

Die Partei steht als Zahl im Bauplan (`FACTION_GERMAN = 0`, `FACTION_SOVIET = 1`), passend zu `Faction.Id`.

## Vorschauszene

`scenes/vehicles/tank_preview.tscn` öffnen und F6 drücken. Die Szene zeigt alle drei Panzer und zwei Wracks auf einem Stück Gelände mit Schlammweg, Kratern, Bäumen, Zaun, Sandsäcken und Häusern, mit dem Licht und der Nachbearbeitung der Testkarte. Die Kamera kreist, Türme schwenken, der T-34 fährt vor und zurück, alle paar Sekunden feuert ein Panzer.

Tasten: 1/2/3 = Panzer aus der Nähe, 4 = Übersicht, Leertaste = alle feuern, Pfeiltasten = Kamera drehen und zoomen, P = Bewegung anhalten.

Die Szene gehört nicht zum Spiel und wird von keiner Karte benutzt.

## Tests

- Neu: `tests/unit/test_tank_models.gd` (14 Tests: Baupläne, Materialien, Flächenrichtung, Kettenverlauf, Vollständigkeit und Größe der Modelle, geteilte Meshes) und `tests/integration/test_tank_visuals.gd` (11 Tests: Knotenbaum, Turm, Rohr, Zielen, Ketten, Rücklauf, Wrack, Typwechsel, Vorschauszene ohne Fehler).
- Gesamtlauf vor der Arbeit (Stand der Grafik-Überarbeitung): 803 Tests, 802 grün, 1 übersprungen.
- Gesamtlauf mit den Panzern: 828 Tests, 826 grün, 1 übersprungen, 1 rot. Rot war `integration/test_nav_tiles.gd::test_nav_ready_means_every_tile_is_queryable`, der schon in `GRAFIK_UPDATE.md` als reihenfolge- oder zeitabhängig beschrieben ist. Allein ausgeführt (`--filter=test_nav_tiles`) lief er direkt danach mit 7 von 7 grün. Die 25 neuen Tests sind grün.

## Offene Punkte

- **Keine Kollision und keine Spiellogik.** Bekommt die Einheit später einen Körper, sollte er die Metadaten `surface = metal` tragen, damit Einschläge Funken zeigen (siehe `GRAFIK_UPDATE.md`, Punkt 4).
- **Laufrollen, Treib- und Leiträder drehen sich nicht**, nur die Kettenglieder laufen. Aus der RTS-Kamera fällt das kaum auf.
- **Kein Mündungsfeuer, kein Rauch, kein Ton.** `play_fire` bewegt nur das Rohr. Ein Wrack raucht nicht von selbst.
- **Leistung ist nicht auf echter Grafik-Hardware gemessen.** Die Bilder entstanden mit Software-Vulkan in der Cloud. Ein Panzer besteht aus sechs Zeichenobjekten mit geteilten Meshes und Materialien.
- **Keine Tarnanstriche oder taktischen Nummern.** Die deutschen Panzer sind panzergrau, der T-34 ist olivgrün (4BO).
- Das ponytail-Plugin aus den Projektanweisungen war auf diesem Konto auch bei der erneuten Prüfung nicht verfügbar und wurde deshalb nicht benutzt.
