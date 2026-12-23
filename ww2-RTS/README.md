# WW2-RTS (Prototyp)

Echtzeitstrategie im 2. Weltkrieg, Low-Poly-3D, Godot 4.8, GDScript.

## Starten
Projekt in Godot öffnen und F5 drücken (Hauptszene: `scenes/maps/test_map.tscn`).

## Spielziel
Das Feldquartier des Gegners einnehmen (ein befestigtes Haus mit Fahne auf dem Dach hinter seiner Startzone: Sandsackwälle und Stacheldraht rundum, zwei MG-Nester im Dach und vier am Wall, dazu zwei Panzerabwehrkanonen auf Drehständen, die zuerst Panzer und sonst Infanterie bekämpfen; besetzt von 24 Mann; Eingang hinten): Wer allein innerhalb des Stacheldrahts steht, nimmt es ein. Soldaten kommen nur durch den Eingang hinein oder durch Lücken, die Panzer, Granaten und Pioniere in den Draht reißen. Mit einem Soldaten dauert das 90 s, bis zu vier beschleunigen (51 s). Sind auch Verteidiger dort, steht die Einnahme still; sind nur Verteidiger da, geht sie doppelt so schnell zurück. Das eigene Feldquartier muss man ebenso schützen. Drei Flaggen (A im Südwesten, B an der Dorfkreuzung, C im Nordosten) gewinnen die Runde nicht mehr, bringen aber die Punkte für Verstärkung: Wer allein im Umkreis von 15 m steht, erobert eine Flagge (umkämpft, solange beide Seiten dort sind). Siegpunkte gibt es nicht mehr. Die Einnahme ist die einzige Siegbedingung: Wer alle Einheiten verliert, sammelt weiter Punkte und kann Verstärkung anfordern, solange sein Feldquartier steht. Über das Verstärkungsmenü lassen sich auch Panzer anfordern (deutsch Panzer III und IV, sowjetisch T-34, höchstens 3 je Seite), siehe `PANZER_VERSTAERKUNG.md`. Anzeige oben in der Mitte. Die Gegner steuert eine KI: Sie verteilt ihre Trupps auf die Flaggen, rückt von Deckung zu Deckung vor, gibt sich Feuerschutz, hält eingenommene Flaggen, zieht sich nach hohen Verlusten in ihren Graben zurück und kauft selbst Verstärkung. Wird ihr Feldquartier angegriffen, schickt sie zwei Trupps zurück; hält sie die Mehrheit der Flaggen und hat Trupps übrig, greift sie das Feldquartier des Spielers an. Sie kennt nur, was ihre Soldaten sehen.

## Trupps und Verstärkung
Beide Seiten beginnen mit einem Schützentrupp. Punkte gibt es laufend (0,5 je Sekunde) und für jede gehaltene Flagge (1 je Sekunde; wer seit Rundenbeginn mehr als 150 Punkte mehr verdient hat als der Gegner, bekommt für Flaggen schrittweise weniger, ab 400 Punkten Vorsprung nur noch die Hälfte). Im Menü oben rechts fordert man Trupps an; sie treffen nach 15 s am eigenen Kartenrand ein (höchstens 6 Trupps zugleich, Tooltip mit Rolle und Bewaffnung):

| Trupp | Mann | Kosten | Stärke |
|---|---|---|---|
| Schützentrupp | 10 | 100 | vielseitig, robust |
| Sturmtrupp | 6 | 120 | Maschinenpistolen, 3 Granaten je Soldat, Nahkampf |
| Aufklärungstrupp | 4 | 130 | sieht weiter, bleibt länger unentdeckt |
| MG-Trupp | 4 | 140 | Niederhalten aus der Stellung |
| Scharfschützentrupp | 2 | 150 | Zielfernrohr, gut getarnt, sehr verwundbar |
| Pioniertrupp | 6 | 160 | B: Feldstellung bauen, J: Schützengraben ausheben, N: Bäume, Zäune und Stacheldraht räumen |
| Panzerabwehrtrupp | 3 | 170 | Panzerfaust bzw. PTRD-41, gegen Infanterie nur bedingt |
| Fallschirmjäger- / Gardesturmtrupp | 8 | 220 | Elite: trifft besser, schwer niederzuhalten |

## Steuerung
- WASD / Pfeiltasten: Kamera verschieben (Shift = schneller), Maus an den Bildschirmrand ebenso
- Q / E oder mittlere Maustaste gedrückt halten: drehen und neigen
- Mausrad: zoomen
- Linksklick auf Soldat oder Rahmen ziehen: Trupp wählen (Shift = hinzufügen), 1 bis 6 wählt Trupp direkt
- Doppelklick oder Alt + Klick auf Soldat: nur diesen Soldaten wählen und einzeln befehligen (Shift = dazu/weg). Einzeln befehligte Soldaten werden eigenständig (hellblauer Ring) und folgen Truppbefehlen nicht mehr, bis sie mit R oder „Eingliedern“ zurückkehren. Über jedem eigenständigen Soldaten hängt ein kleines blass blaues Icon mit der Truppnummer; Klick darauf wählt ihn (Shift = dazu/weg). Mehrere einzeln gewählte Soldaten behalten beim Bewegen ihre Aufstellung zueinander (weit verstreute werden in einer Reihe aufgefächert)
- Trupp auf mehrere Häuser verteilt: Über jedem Haus, in dem Soldaten des Trupps stecken, hängt ein kleines Haus-Zeichen mit Truppnummer und Anzahl der Soldaten darin; Klick wählt genau diese Soldaten (Shift = dazu/weg). Die Befehlsleiste zeigt unter der Auswahl eine Zeile je Haus, z. B. „Haus Nordost bei B: 3“ (Richtung von der nächsten Flagge aus) und „Im Freien: 2“
- Rechtsklick: hingehen; freie Deckungspunkte in ca. 14 m Umkreis werden automatisch besetzt
- Doppel-Rechtsklick: hinrennen (aufrecht, schneller)
- Schießen in Bewegung: MGs schießen nur im Stand, MPs auch im Gehen und Rennen (deutlich ungenauer), Gewehre in Bewegung kaum noch und nur bis rund 100 m
- Befehlsleiste unten rechts: Bewegen, Rennen, Angreifen, Halt, Feuer halten, Stehen/Hocken/Liegen/Auto, Eingliedern, Ausrichten, Handgranate, Rauchgranate, Stellung, Graben und Räumen (Pioniere); Esc bricht einen wartenden Befehl ab
- Icons über Trupps und Panzern zeigen den Typ: eigene immer blass blau (Rechteck), entdeckte Feinde immer blass rot (Raute). Ausgewählte eigene Icons haben eine weiße Umrandung
- Rechte Maustaste ziehen: Blickrichtung festlegen; Alt + Rechtsklick: nur Formation, keine Deckung
- Strg + Rechtsklick oder T: auf der Stelle zum Punkt ausrichten, ohne zu gehen
- G, dann Linksklick: Handgranate auf den Punkt werfen (je Trupp der nächste Soldat mit Granate, einzeln gewählte Soldaten werfen selbst; ist das Ziel zu weit, läuft der Werfer heran; auch bei „Feuer halten“)
- F, dann Linksklick: Rauchgranate auf den Punkt werfen (Sanitätstrupp, zwei je Mann); der Rauch sperrt rund 40 s beiden Seiten die Sicht
- Sanitätstrupp: versorgt schwer Verwundete im Umkreis von 40 m von selbst; schwer Verwundete tragen ein rotes Zeichen mit weißem Kreuz
- V / C / X: stehen / hocken / liegen (gilt bis zum nächsten Deckungsbefehl)
- Soldaten schießen selbst auf entdeckte Gegner in Reichweite; Sichtsystem mit höchstens 120 m Sichtweite (Entdecken stehend ab 85 m, hockend 40 m, liegend 17 m), Gelände sperrt die Sicht, Bäume dämpfen sie; Nebel des Krieges blendet unentdeckte Gegner aus (Debug: F8)
- Handgranaten: Jeder Soldat hat eine, im Sturmtrupp drei, bei Pionieren und Elite zwei (Wehrmacht Stielhandgranate 24, Rote Armee F-1) und wirft sie selbst auf bekannte Gegner in 8 bis 35 m; wer eine Granate landen sieht, sucht Deckung; Explosionen töten, verwunden und halten nieder, aus unter 1 m Nähe reißen sie oft Körperteile ab
- Rechtsklick auf einen Gegner: Feuer auf diesen Trupp konzentrieren
- H: Feuer halten ein/aus (zum Anschleichen)
- Strg + Linksklick auf Baum oder Zaun: umwerfen (Testfunktion)
- Wetter: Jeder Kartenstart würfelt eine von sechs Wetterlagen (heiter, aufgelockert, bedeckt, trüb mit Bodennebel, leichter Regen, düster), jedes Mal etwas anders; im Lauf der Runde wechselt es langsam. Das Wetter ändert nur das Bild, nicht die Spielregeln (Debug: F6 wechselt zur nächsten Wetterlage)
- Tageszeit: Jeder Kartenstart würfelt dazu Morgen, Mittag, späten Nachmittag oder Abend. Danach richten sich der Stand und die Farbe der Sonne, die Länge der Schatten und die Farben des Himmels. Tageszeit und Wetter sind unabhängig, jede Tageszeit kommt mit jedem Wetter vor. Auch die Tageszeit ändert nur das Bild (Debug: F5 wechselt zur nächsten Tageszeit)
- F1: Hilfe ein-/ausblenden

## Ordner
- `scenes/maps/` Karten (erzeugt vom Kartengenerator, nicht von Hand ändern: Quellen in `maps_src/`, Generator `tools/map_builder/`, Format und Skizzen-Legende `docs/KARTENFORMAT.md`)
- `assets/` Grafik (Graphics-Modelling): `terrain/test_map_terrain.tres` (Geländehöhen und Farbmasken, erzeugt vom Kartengenerator `tools/map_builder`), `shaders/terrain.gdshader` (Gelände im Pixel-Look), `shaders/grime.gdshader` (Pixel-Look mit Schmutz für alle Modelle), `shaders/pixel_common.gdshaderinc` (Dithering, Rauschen), `shaders/post_grade.gdshader` (Farbkorrektur, Vignette, Filmkorn; Knoten `PostFX`), `shaders/cloud_shadow.gdshaderinc` (ziehende Wolkenschatten), `shaders/sky.gdshader` (gerechneter Himmel: Lufthülle, Haufenwolken mit Tiefe, Schleierwolken), `environment/world_environment.tres` (Umgebung, Dunst), `environment/cloud_noise.png` (Rauschwürfel der Wolken, erzeugt von `tools/sky_gen/make_cloud_noise.py`), `environment/moods/` (Himmelsstimmungen), `environment/weather/` (Wetterlagen und ihr Katalog), `shaders/rain_drop.gdshader` (Regentropfen), `shaders/wetness.gdshaderinc` (nasse Flächen bei Regen). Rauchsäulen: `scenes/environment/smoke_column.tscn`. Himmel aller Szenen: `scenes/environment/sky.tscn` mit `scripts/graphics/sky/` (`SkyDirector` blendet zwischen Stimmungen über und lässt die Wolken ziehen; Schnittstelle für das Wetter). Wetter der Karten: `scenes/environment/weather.tscn` mit `scripts/graphics/weather/` (`WeatherDirector` würfelt beim Start eine Wetterlage und lässt sie im Lauf der Runde wechseln; `RainEffect` und `GroundWetness` zeigen Regen und nassen Boden). Tageszeit der Karten: `scenes/environment/daytime.tscn` mit `scripts/graphics/daytime/` (`DaytimeDirector` würfelt beim Start Morgen, Mittag, späten Nachmittag oder Abend und stellt Sonne und Himmel danach ein; Tageszeiten und ihr Katalog in `environment/daytime/`). Sonne aller Szenen: `scenes/environment/sun.tscn` mit `scripts/graphics/sun_light.gd` (Schattenweite folgt dem Zoom)
- `scripts/graphics/` `Terrain` (baut Gelände-Mesh und Kollision, `height_at(x, z)`) und `TerrainData`
- `scenes/environment/` Bausteine: Haus, Baum, Zaun, Sandsäcke (Schützengräben entstehen im Gelände)
- `scenes/camera/` RTS-Kamera
- `scripts/core/` Grundtypen, Autoloads (`InputSetup`, `GameEvents`, `SquadRegistry`), `GameSetup`
- `scripts/commands/` Befehle (Command-Muster)
- `scripts/combat/` Kampf: Trefferchance, Zielwahl, Sichtlinie, Schüsse; Handgranaten (`grenades/`); Platzhalter-Effekte
- `scripts/units/` `Soldier` mit Zuständen, `Squad`, `SquadBuilder`, Strategien, Fabriken der Parteien, Pionierarbeit (`engineering/`), `SoldierModel` (Platzhalter-Modell)
- `scripts/player/` `PlayerController` (Auswahl und Befehle)
- `scripts/ui/` Auswahlrahmen, Trupp-Leiste, Hilfe, Anzeige der Flaggen und Feldquartiere, Meldungen, Verstärkungsmenü
- `scripts/objectives/` Flaggen (`CapturePoint`), Feldquartiere (`FieldHQ`, Grundriss `FieldHQLayout`, Befestigung `HQFortification`, Besatzung über `HQDefenseBuilder`), Spielregeln (`ConquestRules`), Verstärkung und Punkte (`ReinforcementManager`, `ScoreIncomeRule`)
- `scripts/emplacements/` feste Waffen: Panzerabwehrkanone (`AntiTankGun`, siehe `PANZERABWEHRKANONE.md`)
- `scripts/ai/` Gegner-KI (`EnemyCommander`, `SquadAI` mit Zuständen)
- `scripts/world/` `CoverPoint` (Deckungsplätze), `Destructible` (umwerfbare Objekte), `NavRegion` (Wegfindung)
- `scripts/data/` Waffen-, Granaten- und Trupptypdaten
- `scripts/debug/` Testwerkzeuge
- `docs/ARCHITEKTUR.md` Aufbau der Spiellogik und verwendete Entwurfsmuster

## Ebenen (Collision Layers)
- 1 Welt (Boden, Gebäude, Gräben), 2 Soldaten, 3 zerstörbare Objekte (Bäume, Zäune)

## Konventionen
- 1 Einheit = 1 Meter.
- Spielerseite im Süden (+Z), Gegner im Norden (-Z). Spielerfraktion im Knoten `GameSetup` umstellbar.
- Deckungspunkte: lokale -Z-Achse zeigt zum Feind.
- Platzhalter-Grafik aus einfachen Formen; echte Low-Poly-Modelle (CC0) folgen.
