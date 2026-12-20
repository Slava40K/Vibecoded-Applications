# WW2-RTS (Prototyp)

Echtzeitstrategie im 2. Weltkrieg, Low-Poly-3D, Godot 4.8, GDScript.

## Starten
Projekt in Godot öffnen und F5 drücken (Hauptszene: `scenes/maps/test_map.tscn`).

## Spielziel
Die Flagge an der Dorfkreuzung einnehmen und halten: Wer allein im Umkreis von 15 m steht, erobert sie (umkämpft, solange beide Seiten dort sind). Jede Sekunde Halten bringt 1 Punkt, 300 Punkte gewinnen; wer alle Soldaten verliert, verliert sofort. Anzeige oben in der Mitte. Die Gegner steuert eine KI: Sie rückt von Deckung zu Deckung vor, gibt sich mit zwei Trupps Feuerschutz, nimmt die Flagge ein, hält sie und zieht sich nach hohen Verlusten in ihren Graben zurück. Sie kennt nur, was ihre Soldaten sehen.

## Steuerung
- WASD / Pfeiltasten: Kamera verschieben (Shift = schneller), Maus an den Bildschirmrand ebenso
- Q / E oder mittlere Maustaste gedrückt halten: drehen und neigen
- Mausrad: zoomen
- Linksklick auf Soldat oder Rahmen ziehen: Trupp wählen (Shift = hinzufügen), 1/2 wählt Trupp direkt
- Doppelklick auf Soldat: nur diesen Soldaten wählen und einzeln befehligen (Shift = dazu/weg). Einzeln befehligte Soldaten werden eigenständig (hellblauer Ring) und folgen Truppbefehlen nicht mehr, bis sie mit R oder „Eingliedern“ zurückkehren. Über jedem eigenständigen Soldaten hängt ein kleines hellblaues Icon mit der Truppnummer; Klick darauf wählt ihn (Shift = dazu/weg)
- Rechtsklick: hingehen; freie Deckungspunkte in ca. 14 m Umkreis werden automatisch besetzt
- Doppel-Rechtsklick: hinrennen (aufrecht, schneller)
- Schießen in Bewegung: MGs schießen nur im Stand, MPs auch im Gehen und Rennen (deutlich ungenauer), Gewehre in Bewegung kaum noch und nur bis rund 100 m
- Befehlsleiste unten rechts: Bewegen, Rennen, Angreifen, Halt, Feuer halten, Stehen/Hocken/Liegen/Auto; Esc bricht einen wartenden Befehl ab
- Icons über den Trupps: grau, hervorgehoben bei Auswahl; Raute über entdeckten Feinden
- Rechte Maustaste ziehen: Blickrichtung festlegen; Alt + Rechtsklick: nur Formation, keine Deckung
- V / C / X: stehen / hocken / liegen (gilt bis zum nächsten Deckungsbefehl)
- Soldaten schießen selbst auf entdeckte Gegner in Reichweite; Sichtsystem mit höchstens 120 m Sichtweite (Entdecken stehend ab 85 m, hockend 40 m, liegend 17 m), Gelände sperrt die Sicht, Bäume dämpfen sie; Nebel des Krieges blendet unentdeckte Gegner aus (Debug: F8)
- Handgranaten: Jeder Soldat hat eine (Wehrmacht Stielhandgranate 24, Rote Armee F-1) und wirft sie selbst auf bekannte Gegner in 8 bis 35 m; wer eine Granate landen sieht, sucht Deckung; Explosionen töten, verwunden und halten nieder, aus unter 1 m Nähe reißen sie oft Körperteile ab
- Rechtsklick auf einen Gegner: Feuer auf diesen Trupp konzentrieren
- H: Feuer halten ein/aus (zum Anschleichen)
- Strg + Linksklick auf Baum oder Zaun: umwerfen (Testfunktion)
- F1: Hilfe ein-/ausblenden

## Ordner
- `scenes/maps/` Karten (erzeugt vom Kartengenerator, nicht von Hand ändern: Quellen in `maps_src/`, Generator `tools/map_builder/`, Format und Skizzen-Legende `docs/KARTENFORMAT.md`)
- `assets/` Grafik (Graphics-Modelling): `terrain/test_map_terrain.tres` (Geländehöhen und Farbmasken, erzeugt vom Kartengenerator `tools/map_builder`), `shaders/terrain.gdshader` (Gelände im Pixel-Look), `shaders/grime.gdshader` (Pixel-Look mit Schmutz für alle Modelle), `shaders/pixel_common.gdshaderinc` (Dithering, Rauschen), `shaders/post_grade.gdshader` (Farbkorrektur, Vignette, Filmkorn; Knoten `PostFX`), `environment/world_environment.tres` (Himmel, Dunst). Rauchsäulen: `scenes/environment/smoke_column.tscn`. Nicht mehr benutzt: `shaders/ground.gdshader`, `materials/ground_*.tres`
- `scripts/graphics/` `Terrain` (baut Gelände-Mesh und Kollision, `height_at(x, z)`) und `TerrainData`
- `scenes/environment/` Bausteine: Haus, Baum, Zaun, Schützengraben, Sandsäcke
- `scenes/camera/` RTS-Kamera
- `scripts/core/` Grundtypen, Autoloads (`InputSetup`, `GameEvents`, `SquadRegistry`), `GameSetup`
- `scripts/commands/` Befehle (Command-Muster)
- `scripts/combat/` Kampf: Trefferchance, Zielwahl, Sichtlinie, Schüsse; Handgranaten (`grenades/`); Platzhalter-Effekte
- `scripts/units/` `Soldier` mit Zuständen, `Squad`, `SquadBuilder`, Strategien, Fabriken der Parteien, `SoldierModel` (Platzhalter-Modell)
- `scripts/player/` `PlayerController` (Auswahl und Befehle)
- `scripts/ui/` Auswahlrahmen, Trupp-Leiste, Hilfe, Flaggen- und Punkteanzeige
- `scripts/objectives/` Flagge (`CapturePoint`) und Spielregeln (`ConquestRules`)
- `scripts/ai/` Gegner-KI (`EnemyCommander`, `SquadAI` mit Zuständen)
- `scripts/world/` `CoverPoint` (Deckungsplätze), `Destructible` (umwerfbare Objekte), `NavRegion` (Wegfindung)
- `scripts/data/` Waffendaten
- `scripts/debug/` Testwerkzeuge
- `docs/ARCHITEKTUR.md` Aufbau der Spiellogik und verwendete Entwurfsmuster
- `_backup_vor_refactoring/` Stand vor dem Refactoring (wird von Godot ignoriert, kann gelöscht werden, sobald alles läuft)

## Ebenen (Collision Layers)
- 1 Welt (Boden, Gebäude, Gräben), 2 Soldaten, 3 zerstörbare Objekte (Bäume, Zäune)

## Konventionen
- 1 Einheit = 1 Meter.
- Spielerseite im Süden (+Z), Gegner im Norden (-Z). Spielerfraktion im Knoten `GameSetup` umstellbar.
- Deckungspunkte: lokale -Z-Achse zeigt zum Feind.
- Platzhalter-Grafik aus einfachen Formen; echte Low-Poly-Modelle (CC0) folgen.
