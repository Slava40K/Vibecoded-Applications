@abstract
class_name TankTargetSelector
extends RefCounted
## Abstrakte Strategie: wählt das Ziel einer Waffenstation eines Panzers.
##
## Entwurfsmuster: [b]Strategy[/b] wie [TargetSelector] bei den Soldaten.
## Austauschbar, z. B. "nächste Bedrohung zuerst" ([NearestThreatTargetSelector]),
## später "befohlenes Ziel zuerst" oder "dichteste Gruppe für die Sprenggranate".


## Liefert das beste Ziel für [param station] ([Soldier] oder [Tank]) oder
## [code]null[/code].
@abstract func select(station: TankWeaponStation) -> Node3D
