# WW2-RTS (Prototyp)

Echtzeitstrategie im 2. Weltkrieg, Low-Poly-3D, Godot 4.8, GDScript.

## Starten
Projekt in Godot öffnen und F5 drücken (Hauptszene: `scenes/maps/test_map.tscn`).

## Steuerung
- WASD / Pfeiltasten: Kamera verschieben (Shift = schneller), Maus an den Bildschirmrand ebenso
- Q / E oder mittlere Maustaste gedrückt halten: drehen und neigen
- Mausrad: zoomen
- Linksklick auf Soldat oder Rahmen ziehen: Trupp wählen (Shift = hinzufügen), 1/2 wählt Trupp direkt
- Rechtsklick: hingehen; freie Deckungspunkte in ca. 14 m Umkreis werden automatisch besetzt
- Rechte Maustaste ziehen: Blickrichtung festlegen; Alt + Rechtsklick: nur Formation, keine Deckung
- V / C / X: stehen / hocken / liegen (gilt bis zum nächsten Deckungsbefehl)
- Strg + Linksklick auf Baum oder Zaun: umwerfen (Testfunktion)
- F1: Hilfe ein-/ausblenden

## Ordner
- `scenes/maps/` Karten
- `scenes/environment/` Bausteine: Haus, Baum, Zaun, Schützengraben, Sandsäcke
- `scenes/camera/` RTS-Kamera
- `scripts/core/` Tastenbelegung (Autoload `InputSetup`)
- `scripts/world/` `CoverPoint` (Deckungsplätze) und `Destructible` (umwerfbare Objekte)
- `scripts/units/` `Soldier`, `SoldierModel` (Platzhalter-Modell mit Code-Animation), `Squad`
- `scripts/player/` `PlayerController` (Auswahl und Befehle)
- `scripts/ui/` Auswahlrahmen, Trupp-Leiste
- `scripts/data/` Waffendaten
- `scripts/debug/` Testwerkzeuge

## Ebenen (Collision Layers)
- 1 Welt (Boden, Gebäude, Gräben), 2 Soldaten, 3 zerstörbare Objekte (Bäume, Zäune)

## Konventionen
- 1 Einheit = 1 Meter.
- Spielerseite im Süden (+Z), Gegner im Norden (-Z). Spielerfraktion im Knoten `GameSetup` umstellbar.
- Deckungspunkte: lokale -Z-Achse zeigt zum Feind.
- Platzhalter-Grafik aus einfachen Formen; echte Low-Poly-Modelle (CC0) folgen.
