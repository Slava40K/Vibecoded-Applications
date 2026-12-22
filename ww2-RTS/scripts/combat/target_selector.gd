@abstract
class_name TargetSelector
extends RefCounted
## Abstrakte Strategie: wählt das Ziel eines Soldaten.
##
## Entwurfsmuster: [b]Strategy[/b]. Austauschbar, z. B. "nächster sichtbarer
## Gegner", später "gefährlichster Gegner" (MG zuerst) oder Ziele für Granaten.


## Liefert das beste Ziel für [param shooter] oder [code]null[/code].
## [param focus] ist der vom Spieler befohlene Zieltrupp (oder [code]null[/code]).
@abstract func select(shooter: Soldier, focus: Squad) -> Soldier


## Liefert den Panzer, den [param shooter] mit seiner Panzerabwehrwaffe
## bekämpfen soll, oder [code]null[/code]. [param focus] ist der vom Spieler
## befohlene Zielpanzer (oder [code]null[/code]). Nicht abstrakt: Strategien
## ohne Panzerziele liefern immer [code]null[/code].
func select_tank(_shooter: Soldier, _focus: Tank) -> Tank:
	return null
