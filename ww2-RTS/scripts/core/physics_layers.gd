class_name PhysicsLayers
extends Object
## Zentrale Definition der Kollisionsebenen (Collision Layers) als Bitmasken.
##
## Alle Skripte verwenden ausschließlich diese Konstanten statt "magischer
## Zahlen". Die Belegung ist Teil des Vertrags mit "Graphics-Modelling"
## (siehe HANDOFF.md) und darf nur gemeinsam geändert werden.
##
## Die Klasse wird nie instanziiert; sie dient nur als Namensraum.

## Ebene 1: Welt (Boden, Gebäude, Gräben, Sandsäcke).
const WORLD: int = 1
## Ebene 2: Soldaten.
const UNITS: int = 2
## Ebene 3 (Bitwert 4): zerstörbare Objekte wie Bäume und Zäune.
const DESTRUCTIBLE: int = 4

## Maske für Mausklicks auf den Boden: Welt und zerstörbare Objekte.
const GROUND_PICK: int = WORLD | DESTRUCTIBLE
## Maske, mit der Soldaten physisch kollidieren. Soldaten laufen
## absichtlich durcheinander hindurch, deshalb fehlt UNITS hier.
const SOLDIER_COLLISION: int = WORLD | DESTRUCTIBLE
## Alle Ebenen, z. B. für Testwerkzeuge.
const ALL: int = 0xFFFFFFFF
