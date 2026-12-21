class_name FocusTargetSelector
extends TankTargetSelector
## Zielwahl mit befohlenem Ziel: bevorzugt den Trupp oder Panzer, den der
## Spieler angreifen lässt, und überlässt alles andere einer inneren Strategie.
##
## Entwurfsmuster: [b]Decorator[/b]. Die Klasse umhüllt eine beliebige
## [TankTargetSelector]-Strategie (z. B. [NearestThreatTargetSelector]) und
## erweitert sie um das befohlene Ziel, ohne sie zu ändern. Kann eine Waffe
## das befohlene Ziel gerade nicht bekämpfen (außer Reichweite, keine
## Schussbahn, nicht aufgeklärt), entscheidet die innere Strategie; der Panzer
## bleibt also auch während eines Angriffsbefehls wehrhaft.

## Höchstzahl teurer Prüfungen der Schussbahn je Auswahl (die nächsten zuerst).
const MAX_CHECKS: int = 6

## Die umhüllte Strategie.
var _inner: TankTargetSelector
## Aufklärung des Panzers (welche Soldaten des Zieltrupps bekannt sind).
var _observer: TankObserver
## Befohlenes Ziel ([Squad] oder [Tank]), schwach gehalten; [code]null[/code] = keins.
var _focus: WeakRef = null


## Erzeugt die Zielwahl um die Strategie [param inner] mit der Aufklärung [param observer].
func _init(inner: TankTargetSelector, observer: TankObserver) -> void:
	_inner = inner
	_observer = observer


## Gibt das Ziel [param target] vor ([Squad] oder [Tank]); [code]null[/code]
## hebt die Vorgabe auf.
func set_focus(target: Node3D) -> void:
	_focus = weakref(target) if target else null


## Liefert das befohlene Ziel ([Squad] oder [Tank]) oder [code]null[/code],
## wenn keins vorgegeben ist oder es nicht mehr besteht.
func get_focus() -> Node3D:
	if _focus == null:
		return null
	var target: Variant = _focus.get_ref()
	if target is Tank and (target as Tank).is_alive():
		return target as Tank
	if target is Squad and (target as Squad).get_alive_strength() > 0:
		return target as Squad
	return null


## Liefert alle Einzelziele des befohlenen Ziels, die der Panzer kennt: den
## Panzer selbst bzw. die aufgeklärten lebenden Soldaten des Trupps.
func focus_candidates() -> Array[Node3D]:
	var result: Array[Node3D] = []
	var focus := get_focus()
	if focus is Tank:
		result.append(focus)
	elif focus is Squad:
		for soldier in _observer.known_soldiers():
			if soldier.get_squad() == focus:
				result.append(soldier)
	return result


## Wählt das befohlene Ziel, wenn [param station] es bekämpfen kann, sonst
## entscheidet die innere Strategie.
func select(station: TankWeaponStation) -> Node3D:
	var origin := station.get_muzzle_position()
	var candidates := focus_candidates()
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	for candidate in candidates.slice(0, MAX_CHECKS):
		if candidate is Tank and not station.engages_vehicles():
			continue
		if station.can_engage(candidate):
			return candidate
	return _inner.select(station)
