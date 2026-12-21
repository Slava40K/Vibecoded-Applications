class_name NearestThreatTargetSelector
extends TankTargetSelector
## Wählt die nächste Bedrohung: zuerst gegnerische Panzer (nur für Waffen, die
## ihnen schaden können), sonst den nächsten bekannten Soldaten.
##
## In Frage kommt nur, was die Station tatsächlich bekämpfen kann
## ([method TankWeaponStation.can_engage]: Reichweite, Schwenkbereich, freie
## Schussbahn). Welche Soldaten bekannt sind, sagt der [TankObserver].

## Höchstzahl teurer Prüfungen der Schussbahn je Auswahl (die nächsten zuerst).
const MAX_CHECKS: int = 6

## Aufklärung des Panzers.
var _observer: TankObserver


## Erzeugt die Strategie mit der Aufklärung [param observer].
func _init(observer: TankObserver) -> void:
	_observer = observer


## Wählt das Ziel (siehe Klassenbeschreibung).
func select(station: TankWeaponStation) -> Node3D:
	if station.engages_vehicles():
		var tank := _nearest(station, _observer.enemy_tanks())
		if tank:
			return tank
	return _nearest(station, _observer.known_soldiers())


## Liefert das nächste Ziel aus [param candidates], das [param station]
## bekämpfen kann.
func _nearest(station: TankWeaponStation, candidates: Array) -> Node3D:
	var origin := station.get_muzzle_position()
	var reach := station.get_reach()
	var in_range: Array[Node3D] = []
	for candidate: Node3D in candidates:
		if CombatTarget.is_alive(candidate) and origin.distance_to(candidate.global_position) <= reach:
			in_range.append(candidate)
	in_range.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	for candidate: Node3D in in_range.slice(0, MAX_CHECKS):
		if station.can_engage(candidate):
			return candidate
	return null
