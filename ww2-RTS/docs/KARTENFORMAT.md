# Karten: Skizze, Format und Generator

Stand: 20.12.2026. Zuständig: Agent „Terrain-Builder“.

## Ablauf

1. Der Nutzer zeichnet eine Skizze auf der Vorlage `maps_src/skizzenvorlage.png` (ausdrucken oder in Paint öffnen), nach der Legende unten. Foto oder Bild hochladen.
2. Der Terrain-Builder liest die Skizze und schreibt daraus `maps_src/<karte>/karte.json` (Beschreibung) und bei Bedarf `relief.png` (Höhenbild). Die Skizze selbst wird als `maps_src/<karte>/skizze.png` (bzw. `.jpg`) mit abgelegt.
3. `python3 tools/map_builder/build_map.py maps_src/<karte>` baut daraus Gelände und Szene und schreibt `vorschau.png` im Stil der Legende, damit Skizze und Ergebnis direkt vergleichbar sind.
4. Prüfen (Wegfindung, Deckungspunkte), dann startet der Nutzer die Karte in Godot.

Änderungen an einer Karte („Wald größer“, „Graben weiter nach Norden“) werden in `karte.json` gemacht und neu gebaut, nicht in der Szene. Jedes Merkmal hat seinen eigenen Zufallsgenerator: Ändert man einen Wald, bleiben alle anderen Bäume, Krater und Zäune, wo sie sind.

## Zeichenlegende

| Was | Wie zeichnen |
|---|---|
| Wald | Fläche grün ausmalen oder schraffieren |
| Baumreihe / Einzelbaum | grüne Punkte |
| Feld / Acker | gelbe Fläche (keine Bäume) |
| Straße / Feldweg | dicke braune Linie (6 m) / dünne braune Linie (3 m) |
| Haus | schwarzes Rechteck (6 × 8 m), lange Seite = Firstrichtung |
| Dorf | graue Fläche mit Zahl = Anzahl Häuser (der Terrain-Builder verteilt sie entlang der Straße) |
| Zaun / Hecke | dünne schwarze Linie |
| Sandsackstellung | brauner Bogen, Wölbung zeigt zum Feind |
| Schützengraben | rote Linie; Zinnen, Rampen, Laufroste, Verschalung und Deckungspunkte baut der Generator |
| Verbindungsgraben | dünne rote Linie nach hinten |
| MG-Nest | „MG“ an den Graben schreiben |
| Stacheldraht | rote Linie mit x x x |
| Hügel / Höhenzug | orange umranden, Zahl = Höhe in m (z. B. +8) |
| Senke / Mulde | hellblau umranden, Zahl = Tiefe (z. B. −4) |
| Kraterfeld | kleine graue Kreise, viele = dichtes Feld |
| Flagge | Kreis mit F |
| Start Spieler / Gegner | blauer Pfeil mit S / lila Pfeil mit G, Richtung zum Feind |
| Sammelpunkt KI (Rückzug) | lila Kreuz mit R |
| Bach / Teich | blau (Wasser gibt es noch nicht; wird vorerst eine Senke) |

Maßstab: Raster mit 100-m-Kästchen, Spalten A–J (West → Ost), Zeilen 1–10 (Nord → Süd), Standardkarte 1000 × 1000 m. Norden ist oben, der Spieler meist unten. Beschriftungen gehen immer vor („Kirche“, „steiler Hang“, „hier 2. Linie“). Farben und Symbole sind in `tools/map_builder/legend.py` definiert; Vorlage neu erzeugen: `python3 tools/map_builder/legend.py maps_src/skizzenvorlage.png [Größe_m]`.

## Ordner

```
maps_src/                 (.gdignore: Godot importiert hier nichts)
  skizzenvorlage.png      Vorlage zum Zeichnen
  <karte>/
    karte.json            Beschreibung (Quelle der Wahrheit)
    relief.png            Höhenbild (optional)
    skizze.*              Skizze des Nutzers (optional, nur zur Erinnerung)
    vorschau.png          vom Generator erzeugt (nur lokal, steht in .gitignore)
tools/map_builder/        Generator (Python 3.10+, numpy, Pillow)
```

Erzeugt werden `scenes/maps/<karte>.tscn` (Pfad in `szene`) und `assets/terrain/<gelaende_datei>.tres` (grobes 2-m-Raster) plus `<gelaende_datei>_g<i>.tres` (feine 0,5-m-Kacheln an den Gräben).

## Höhenbild `relief.png`

16-Bit-Graustufen-PNG, ein Pixel je Meter, also (Größe + 1)² Pixel (1001 × 1001 bei 1000 m). Zeile 0 = Norden (z = −Größe/2), Spalte 0 = Westen. Grauwert 0 = `min_m`, 65535 = `max_m` (beides in `karte.json`). Es enthält nur das natürliche Relief: Ebene Zonen (Dörfer, Straßen, Startzonen) ebnet der Generator ein (weicher Übergang `eben_uebergang_m`), zum Kartenrand läuft das Gelände aus (`rand_abflachung_m`), Krater und Gräben gräbt er selbst. Ohne Bild erzeugt der Generator ein Relief aus Rauschen und den beschriebenen Hügeln; `--relief-speichern` schreibt es als `relief.png`, das man dann in einem Bildprogramm mit 16 Bit (z. B. GIMP, Krita) weiter bearbeiten kann.

## Beschreibung `karte.json`

JSON, `//`-Kommentare erlaubt. Koordinaten in Metern, Ursprung in der Kartenmitte, x nach Osten, z nach Süden (Spieler im Süden = +z). Flächen sind entweder ein Rechteck `[x0, x1, z0, z1]` oder ein Vieleck `[[x, z], [x, z], ...]` (auch als `{"rechteck": ...}` / `{"vieleck": ...}`). Linien sind `"punkte": [[x, z], ...]`. Drehungen in Grad um die Hochachse; Richtungen auch als `"nord"`, `"sued"`, `"ost"`, `"west"`.

| Abschnitt | Inhalt |
|---|---|
| `format`, `name`, `groesse_m` (Vielfaches von 20), `seed` | Grunddaten; `seed` steuert alle Zufallsentscheidungen |
| `szene`, `vorlage`, `gelaende_datei`, `wurzel` | Ziel-Szene, Szene, aus der fremde Knoten übernommen werden, Dateiname der Gelände-Ressourcen, Name des Wurzelknotens |
| `relief` | `bild`, `min_m`, `max_m` oder `rauschen` `{amplitude_m, seed}`; `huegel`: `{x, z, hoehe_m, breite_m, laenge_m (0 = rund), winkel}`, negative Höhe = Senke; `eben_uebergang_m`, `rand_abflachung_m` |
| `eben` | zusätzliche ebene Flächen |
| `startzonen` | `{seite, bereich, freihalten_m}`: eben, ohne Bäume und Krater |
| `strassen` | `{name, punkte, breite_m, eben_m, baumfrei_m}` (halbe Breiten für eben/baumfrei) |
| `felder` | Flächen (Farbmaske, keine Bäume) |
| `doerfer` | `{name, eben, haeuser: [[x, z, Drehung], ...]}` |
| `zaeune` | `{punkte, luecken}` (Anteil fehlender Elemente, ein Element je 3 m) |
| `sandsaecke` | `[x, z, Drehung]`, Wölbung (lokale −Z) zum Feind; die Deckungspunkte bringt der Baustein selbst mit. Zäune halten 2 m Abstand |
| `graeben.stellungen` | ganze Stellung einer Seite: `seite` (`sued`/`nord`), `feuerlinie` `[[x0, x1, z], ...]` (Abschnitte von West nach Ost, Zinnenform mit 10-m-Buchten), `mg_buchten`, `ausfall_buchten` (Nummern der Buchten), `verbindungsgraeben_x`, `zweite_linie` `[x0, x1, z]` |
| `graeben.linien` | freie Gräben entlang beliebiger Punkte (z. B. schräg aus einer Skizze): `{punkte, art: feuerlinie/verbindung, feind: nord/sued/ost/west, breite_m, rampen: beide/anfang/ende/keine}` |
| `graeben.seed` | Zufall für Grabenausbau (Verschalung, Sandsäcke, Draht) |
| `krater` | `felder: [{bereich, anzahl, radius_m: [min, max]}]`, `deckung_ab_radius_m`, `deckung_schutz` |
| `waelder` | `{name, bereich, anzahl}` (Bäume je Wald) |
| `baumreihen` | `{punkte, abstand_m, streuung_m}` |
| `einzelbaeume` | `{bereich, anzahl}` |
| `rauch` | Rauchsäulen `{name, x, z, skala}` |
| `marker` | Pflicht: `PlayerSquad1`, `EnemySquad1` (Start je eines Schützentrupps) und mindestens eine Flagge `Flag1`, `Flag2`, … (Eroberungspunkte, jede mit Sandsackring); dazu `PlayerReinforcement<n>`/`EnemyReinforcement<n>` (Verstärkungen), `EnemyPosition1/2` (Sammelpunkte der KI) und seit 22.12.2026 optional `PlayerHQ`/`EnemyHQ` (Feldquartiere, `blick` = Richtung zum Feind; ohne sie baut das Spiel kein Feldquartier). Ein Feldquartier braucht eine ebene, baumfreie Fläche (eigene `startzonen`-Einträge von etwa 56 × 56 m); der Generator legt sie nicht von selbst an. Haus, Sandsackwälle (Viereck von 27 × 18 m), MG-Nester und Panzerabwehrkanone baut das Spiel selbst am Marker (`HQFortification`, Grundriss in `FieldHQLayout`); eigene Sandsack-Einträge und Marker für feste Waffen sind dort nicht nötig. Im Umkreis von 16 m um den Marker dürfen deshalb keine anderen Bausteine stehen. Form: `{x, z, blick}` oder `{graben: nord/sued, nahe_x}` (Feuerbucht der Stellung nahe x) |
| `kamera` | Startposition der Kamera `{x, z}` |

Platzierungsregeln: Hohe Grabendeckungen (HIGH) brauchen in Blickrichtung bis 4 m eine Wand, die 1,25 m über ihre Sohle reicht; sonst schiebt der Generator sie bis 3 m seitlich oder lässt sie weg (Bericht im Lauf). Auf den Rampen an den Enden der zweiten Linie gibt es keine Deckungspunkte. Bäume halten 3 m Abstand untereinander, 10 m zu Häusern, 6 m zu Gräben, stehen nicht auf Straßenbändern, Feldern, Startzonen und in Kratern, und nicht in den äußeren 10 m. Krater halten Abstand zu Gräben (Radius + 6 m), Häusern und Startzonen.

## Was der Generator in der Szene anfasst

Er schreibt die ganze Szene neu, übernimmt aber aus der Vorlage unverändert: `WorldEnvironment`, `Sun`, `Weather`, `Daytime`, `PostFX` (Graphics), den Knoten `Navigation` mit seinem NavigationMesh und Skript sowie `Units`, `HUD` (mit allen Kindern), `PlayerController`, `GameSetup`, `DebugTools` (Gameplay-Logic). Selbst erzeugt: `Navigation/Ground`, `Village`, `Fences`, `Fortifications`, `Trees`, `Atmosphere`, `OuterGround`, `Craters`, `TrenchProps`, `TrenchCover`, `SpawnPoints`, `RTSCamera`.

## Aufbau des Generators (`tools/map_builder/`)

| Datei | Aufgabe | Muster |
|---|---|---|
| `build_map.py` | Aufruf von der Kommandozeile | |
| `spec.py` | `MapSpec`: liest und prüft `karte.json`, ein Zufallsgenerator je Merkmal | |
| `geometry.py` | `Area` (`RectArea`, `PolygonArea`, `BandArea`), `Polyline` | Strategy, Decorator (`grown`), Factory Method |
| `relief.py` | `ReliefSource` (`ImageRelief`, `ProceduralRelief`), `HillsDecorator` | Strategy, Decorator, Factory Method |
| `layers.py` | ein `MapLayer` je Abschnitt mit den Phasen `plan`, `shape`, `place` | Template Method, Factory Method |
| `director.py` | `MapDirector`: alle Schritte in allen Phasen | Builder (Director) |
| `model.py` | `MapModel` (Produkt), `PlacementRules` | Builder (Produkt) |
| `exporters.py`, `preview.py` | `GodotSceneExporter`, `PreviewExporter` | Strategy |
| `tscn.py` | `SceneWriter` (Szene schreiben), `TscnDocument` (Vorlage lesen) | Builder |
| `terrain_gen.py`, `trenches.py` | Gelände-Raster, Krater, Grabensystem (von Graphics übernommen) | |
| `legend.py` | Legende und Skizzenvorlage | |

Neue Merkmale (Flüsse, Brücken, Bunker) kommen als neue `MapLayer`-Unterklasse in `default_layers` dazu. Das Format der Gelände-Ressourcen (`TerrainData`, Masken, gleich große 20-m-Grabenkacheln) und von `TrenchProps` (Typ → `PackedFloat32Array`, 12 Zahlen je Exemplar) ist mit Graphics vereinbart und wird nur nach Absprache geändert.
