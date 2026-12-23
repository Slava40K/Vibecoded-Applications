class_name WeatherCatalog
extends Resource
## Wetterlagen einer Karte (Graphics-Modelling) und die Regeln, nach denen
## daraus gewürfelt wird.
##
## Beim Start der Karte zählt nur die Häufigkeit ([member WeatherType.weight]).
## Im Lauf der Runde folgt auf eine Wetterlage nur eine ihrer Nachfolgerinnen
## ([member WeatherType.follow_ups]), wieder nach Häufigkeit gewichtet. Der
## Zufall kommt immer von außen, damit ein fester Startwert dasselbe Wetter
## ergibt (Tests, Messläufe).[br][br]
## Der Katalog des Spiels ist
## [code]res://assets/environment/weather/katalog.tres[/code]. Eine Karte mit
## eigenem Klima bekommt einen eigenen Katalog an ihrem [WeatherDirector].

## Alle Wetterlagen, die auf der Karte vorkommen können.
@export var types: Array[WeatherType] = []


## Liefert die Wetterlage mit der Kennung [param id] oder [code]null[/code].
func find(id: StringName) -> WeatherType:
	for type in types:
		if type != null and type.id == id:
			return type
	return null


## Liefert die Kennungen aller Wetterlagen in der Reihenfolge des Katalogs.
func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for type in types:
		if type != null:
			result.append(type.id)
	return result


## Würfelt mit [param rng] die Wetterlage für den Start der Karte. Liefert
## [code]null[/code], wenn der Katalog keine Wetterlage mit Häufigkeit über 0
## enthält.
func pick_start(rng: RandomNumberGenerator) -> WeatherType:
	return _pick_weighted(_valid(types), rng)


## Würfelt mit [param rng] die Wetterlage, die auf [param current] folgt. In
## Frage kommen die Nachfolgerinnen von [param current]; nennt sie keine (oder
## keine, die es im Katalog gibt), kommt jede andere Wetterlage in Frage. Gibt
## es gar keine andere, bleibt es bei [param current].
func pick_next(current: WeatherType, rng: RandomNumberGenerator) -> WeatherType:
	if current == null:
		return pick_start(rng)
	var candidates := successors_of(current)
	var next := _pick_weighted(candidates, rng)
	return next if next != null else current


## Liefert die Wetterlagen, die auf [param current] folgen dürfen (ohne
## [param current] selbst und ohne solche mit Häufigkeit 0).
func successors_of(current: WeatherType) -> Array[WeatherType]:
	var named: Array[WeatherType] = []
	for id in current.follow_ups:
		var type := find(id)
		if type != null and type != current:
			named.append(type)
	named = _valid(named)
	if not named.is_empty():
		return named
	var others: Array[WeatherType] = []
	for type in _valid(types):
		if type != current:
			others.append(type)
	return others


## Liefert aus [param candidates] nur die Wetterlagen, die gewürfelt werden
## können: vorhanden, mit Stimmung und mit Häufigkeit über 0.
func _valid(candidates: Array[WeatherType]) -> Array[WeatherType]:
	var result: Array[WeatherType] = []
	for type in candidates:
		if type != null and type.mood != null and type.weight > 0.0:
			result.append(type)
	return result


## Würfelt mit [param rng] eine Wetterlage aus [param candidates], jede mit
## der Wahrscheinlichkeit ihres Anteils an der Summe der Häufigkeiten.
func _pick_weighted(candidates: Array[WeatherType], rng: RandomNumberGenerator) -> WeatherType:
	if candidates.is_empty():
		return null
	var total := 0.0
	for type in candidates:
		total += type.weight
	var roll := rng.randf() * total
	for type in candidates:
		roll -= type.weight
		if roll < 0.0:
			return type
	return candidates[candidates.size() - 1]
