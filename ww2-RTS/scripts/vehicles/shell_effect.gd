@abstract
class_name ShellEffect
extends RefCounted
## Abstrakte Strategie: was eine Granate am Ende ihres Flugs bewirkt.
##
## Entwurfsmuster: [b]Strategy[/b]. Die [TankShell] kennt nur diese
## Schnittstelle; ob sie als Sprenggranate explodiert ([ShellBlastEffect]),
## als Panzergranate auf Panzerung trifft ([ShellPenetratorEffect]) oder nur
## einschlägt ([ShellImpactEffect]), entscheidet die Kanone beim Abschuss.
## Neue Munition (Nebel, Hohlladung) ist eine weitere Unterklasse.


## Wendet die Wirkung am Punkt [param point] an. [param direction] ist die
## Flugrichtung der Granate, [param world] ein Knoten der Spielwelt (für
## Physikraum und Szenenbaum).
@abstract func apply(point: Vector3, direction: Vector3, world: Node3D) -> void
