@abstract
class_name AtGunTargetSelector
extends RefCounted
## Abstrakte Strategie: welches Ziel eine Panzerabwehrkanone bekämpft.
##
## Entwurfsmuster: [b]Strategy[/b] (wie [TankTargetSelector] bei den Panzern).
## Das [AntiTankGun] kennt nur diese Schnittstelle. Die Vorgabe ist
## [ArmorFirstTargetSelector]; andere Regeln (z. B. nur Panzer, Feuer erst auf
## kurze Entfernung) sind weitere Unterklassen und werden über
## [method AntiTankGun.set_target_selector] eingesetzt.

## Liefert das Ziel für [param gun] ([Tank] oder [Soldier]) oder
## [code]null[/code], wenn es gerade nichts zu bekämpfen gibt.
@abstract func select(gun: AntiTankGun) -> Node3D
