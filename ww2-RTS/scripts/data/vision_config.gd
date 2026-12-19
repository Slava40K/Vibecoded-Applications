class_name VisionConfig
extends Object
## Zentrale Werte des Sichtsystems (Sehen, Entdecken, Nebel des Krieges).
##
## Alle Zahlen stehen absichtlich hier und nicht verstreut im Code, damit sie
## sich an einer Stelle abstimmen lassen (Balancing). Entfernungen in Metern,
## Zeiten in Sekunden, Faktoren 0–1.
##
## Prinzip in zwei Stufen:
## 1. Sichtlinie: Strahl vom Auge des Betrachters zum Auge des Ziels.
##    Gelände (Hügel, Grabenwände) und Gebäude sperren sie ganz. Bäume und
##    Zäune senken die Sicht nur anteilig, mehrere hintereinander
##    multiplizieren sich ([constant FOLIAGE_VISIBILITY],
##    [constant FENCE_VISIBILITY]; zwei Bäume = 0,5 · 0,5 = 25 %).
## 2. Entdecken: Pro Prüfung entdeckt der Betrachter ein Ziel in Sicht mit
##    einer Wahrscheinlichkeit, die mit der Entfernung sinkt. Die Reichweite
##    hängt von Haltung, Bewegung, Deckung und Bewuchs des Ziels ab.
##    Mündungsfeuer verrät den Schützen bis [constant FIRING_REVEAL_RANGE].
## Entdeckte Gegner kennt der ganze Trupp ([SquadKnowledge]).

## Harte Obergrenze der Sichtweite. Weiter sieht niemand.
const MAX_SIGHT_RANGE: float = 500.0
## Entdeckungsreichweite je Haltung des Ziels (offenes Gelände, unbewegt).
const DETECTION_RANGE: Dictionary = {
	Stance.Id.STAND: 400.0,
	Stance.Id.CROUCH: 200.0,
	Stance.Id.PRONE: 80.0,
}
## Faktor auf die Entdeckungsreichweite, wenn sich das Ziel bewegt.
const MOVING_FACTOR: float = 1.25
## Faktor auf die Entdeckungsreichweite, wenn das Ziel in Deckung ist.
const COVER_FACTOR: float = 0.6
## Restsicht hinter einem Baum (je Baum auf der Sichtlinie).
const FOLIAGE_VISIBILITY: float = 0.5
## Restsicht hinter einem Zaun (je Zaun auf der Sichtlinie).
const FENCE_VISIBILITY: float = 0.85
## Unter dieser Restsicht gilt die Sichtlinie als gesperrt.
const MIN_VISIBILITY: float = 0.1
## Höchstzahl Hindernisse, die ein Sichtstrahl durchläuft: dämpfende Bäume
## und Zäune sowie übersprungene eigene Deckung zusammengezählt. Genau so
## viele sind noch erlaubt (die Restsicht ist dann das Produkt der
## Dämpfungsfaktoren); liegt ein weiteres auf der Linie, ist sie gesperrt.
const MAX_OBSTACLES: int = 8

## Bis zu diesem Anteil der Entdeckungsreichweite wird ein Ziel bei der
## ersten Prüfung sicher entdeckt.
const SURE_DETECTION_FRACTION: float = 0.3
## Entdeckungschance je Prüfung genau an der Grenze der Entdeckungsreichweite.
const EDGE_DETECTION_CHANCE: float = 0.1
## Wie lange Mündungsfeuer den Schützen verrät.
const FIRING_REVEAL_TIME: float = 4.0
## Bis zu dieser Entfernung verrät Mündungsfeuer den Schützen sicher
## (Sichtlinie vorausgesetzt, Bewuchs dämpft auch hier).
const FIRING_REVEAL_RANGE: float = 500.0
## Ein bereits entdecktes Ziel wird bis zu dieser Vielfachen der
## Entdeckungsreichweite weiter verfolgt, solange die Sichtlinie besteht.
const TRACKING_FACTOR: float = 1.5

## Prüfungen je Soldat und Sekunde (gestaffelt über mehrere Frames).
const CHECK_RATE_HZ: float = 4.0
## So lange gilt ein Kontakt ohne neue Sichtung noch als aktuell.
const CONTACT_TIMEOUT: float = 1.0
## So lange bleibt die letzte bekannte Position eines verlorenen Kontakts gespeichert.
const MEMORY_TIME: float = 30.0
