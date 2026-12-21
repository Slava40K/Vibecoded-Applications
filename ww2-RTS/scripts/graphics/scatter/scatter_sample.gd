class_name ScatterSample
extends RefCounted
## Was das Gelände an einer Stelle über sich weiß (Graphics-Modelling).
## [GroundScatter] füllt je Kandidat eine Probe, die Streu-Regeln
## ([ScatterLayer]) lesen sie nur.

## Weltposition (x, z).
var x: float = 0.0
var z: float = 0.0
## Anteil Weg/Schlamm 0..1 (Geländemaske).
var road: float = 0.0
## Anteil Feld 0..1.
var field: float = 0.0
## Anteil Krater 0..1 (1 = Kratermitte).
var crater: float = 0.0
## Anteil Grabenwand 0..1.
var wall: float = 0.0
## Baumdichte 0..1 (0 = offene Flur, 1 = dichter Wald).
var trees: float = 0.0
## Rauschen 0..1 mit Flecken von wenigen Metern (Büschel und Lücken).
var clump: float = 0.0
## Rauschen 0..1 mit Flecken von einigen zehn Metern (Bestände).
var patch: float = 0.0


## Liefert [code]true[/code], wenn hier nichts wachsen darf: Weg, Krater, Grabenwand.
func is_bare() -> bool:
	return road > 0.25 or crater > 0.2 or wall > 0.05
