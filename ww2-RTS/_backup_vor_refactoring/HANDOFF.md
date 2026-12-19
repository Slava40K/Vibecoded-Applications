# WW2-RTS – Übergabe an die Agenten „Graphics-Modelling“ und „Gameplay-Logic“

Stand: 19.12.2026. Der Plan-Thread „Plan für WW2-Echtzeitstrategiespiel“ bleibt die Stelle, an der der Nutzer neue Arbeitsschritte vorgibt.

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

## Code-Richtlinien (Vorgabe des Nutzers)
- Strikt objektorientiert (SOLID, Kapselung, Programmieren gegen Schnittstellen).
- GoF-Entwurfsmuster („Design Patterns: Elements of Reusable Object-Oriented Software“) wo immer sinnvoll einsetzen.
- Akribische Dokumentation: Doc-Kommentare (##) an jeder Klasse, Methode und Eigenschaft.
- Vor jeder Weiterentwicklung refaktoriert Gameplay-Logic den bisherigen Code nach diesen Regeln (Auftrag vom 19.12.2026).

## Zuständigkeiten
Graphics-Modelling besitzt:
- `scenes/environment/*` (Bausteine), Aussehen und Layout von `scenes/maps/*`, `WorldEnvironment`/Licht, Materialien, Shader, ein künftiger Ordner `assets/`.
- `scripts/units/soldier_model.gd` (Modell und Animation des Soldaten).
- `tools/scene_gen/` (Generator der Platzhalter; überschreibt Szenen beim Ausführen).

Gameplay-Logic besitzt:
- `scripts/core/*` (Tastenbelegung, GameSetup), `scripts/player/*`, `scripts/ui/*`, `scripts/data/*`, `scripts/debug/*`.
- `scripts/units/soldier.gd`, `scripts/units/squad.gd`.
- `scripts/world/cover_point.gd`, `scripts/world/destructible.gd`, `scripts/world/nav_region.gd`.
- Logik-Knoten in `test_map.tscn`: Navigation (Einstellungen des NavigationMesh), Units, HUD, PlayerController, GameSetup, DebugTools.

Gemeinsame Datei `scenes/maps/test_map.tscn`: Vor einer Änderung neu lesen und nur die eigenen Knoten anfassen. Graphics ändert Gelände/Objekte unter `Navigation/…`, `Decals`, Licht; Gameplay die Logik-Knoten.

## Verträge zwischen beiden
- Einheiten: 1 Einheit = 1 m. Modelle schauen nach −Z. Spieler im Süden (+Z), Gegner im Norden (−Z).
- Kollisionsebenen: 1 Welt (Boden, Gebäude, Gräben, Sandsäcke), 2 Soldaten, 3 (Wert 4) zerstörbare Objekte. Navigation wird aus statischen Kollisionen der Ebenen 1+3 unter dem Knoten `Navigation` berechnet (Agent-Radius 0,3 m, Höhe 1,75 m, Stufe 0,3 m). Durchgänge müssen mindestens ca. 1,6 m breit sein.
- Deckungspunkte: `Marker3D` mit Skript `CoverPoint` (Eigenschaften `cover_type` LOW/HIGH/WINDOW, `protection` 0–1), lokale −Z zeigt zum Feind. Graphics platziert sie in Bausteinen, Gameplay wertet sie aus.
- Zerstörbare Objekte: Wurzel `StaticBody3D` mit Skript `Destructible`, Ursprung am Fuß (dort kippt es), Methode `knock_down(direction)`.
- Soldatenmodell `SoldierModel` (Node3D): `build(faction: int, weapon_id: StringName)` und `update_pose(stance: int, speed: float, delta: float)`; stance 0 stehen, 1 hocken, 2 liegen; faction 0 deutsch, 1 sowjetisch. Neue Animationen (schießen, sterben, rennen) werden als zusätzliche Methoden vereinbart: Gameplay fragt an, Graphics baut sie.
- Waffen-IDs aus `scripts/data/weapons.gd`: kar98k, mp40, mg34 (deutsch); mosin, ppsh41, dp28 (sowjetisch). Rolle 0 Schütze, 1 Truppführer, 2 MG-Schütze.
- Braucht ein Agent etwas aus dem Bereich des anderen, schreibt er dem anderen Thread, statt die Datei selbst zu ändern.

## Ordnerübersicht
Siehe `README.md` im Projektordner.
