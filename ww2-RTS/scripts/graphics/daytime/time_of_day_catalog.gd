class_name TimeOfDayCatalog
extends Resource
## Tageszeiten einer Karte (Graphics-Modelling) in der Reihenfolge des Tages
## und die Regel, nach der daraus gewürfelt wird.
##
## Beim Start der Karte zählt nur die Häufigkeit ([member TimeOfDay.weight]).
## Der Zufall kommt immer von außen, damit ein fester Startwert dieselbe
## Tageszeit ergibt (Tests, Messläufe).[br][br]
## Der Katalog des Spiels ist
## [code]res://assets/environment/daytime/katalog.tres[/code]. Eine Karte, auf
## der nur bestimmte Tageszeiten vorkommen sollen (ein Angriff im
## Morgengrauen), bekommt einen eigenen Katalog an ihrem [DaytimeDirector].

## Alle Tageszeiten, die auf der Karte vorkommen können, vom Morgen zum Abend.
@export var times: Array[TimeOfDay] = []


## Liefert die Tageszeit mit der Kennung [param id] oder [code]null[/code].
func find(id: StringName) -> TimeOfDay:
	for time in times:
		if time != null and time.id == id:
			return time
	return null


## Liefert die Kennungen aller Tageszeiten in der Reihenfolge des Katalogs.
func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for time in times:
		if time != null:
			result.append(time.id)
	return result


## Würfelt mit [param rng] die Tageszeit für den Start der Karte, jede mit
## der Wahrscheinlichkeit ihres Anteils an der Summe der Häufigkeiten. Liefert
## [code]null[/code], wenn der Katalog keine Tageszeit mit Licht und
## Häufigkeit über 0 enthält.
func pick_start(rng: RandomNumberGenerator) -> TimeOfDay:
	var candidates := _pickable()
	if candidates.is_empty():
		return null
	var total := 0.0
	for time in candidates:
		total += time.weight
	var roll := rng.randf() * total
	for time in candidates:
		roll -= time.weight
		if roll < 0.0:
			return time
	return candidates[candidates.size() - 1]


## Liefert die Tageszeit, die im Lauf des Tages auf [param current] folgt;
## nach der letzten kommt wieder die erste. Tageszeiten ohne Licht werden
## übersprungen, die Häufigkeit spielt hier keine Rolle. Gibt es keine andere,
## bleibt es bei [param current].
func next_after(current: TimeOfDay) -> TimeOfDay:
	var lit: Array[TimeOfDay] = []
	for time in times:
		if time != null and time.light != null:
			lit.append(time)
	if lit.is_empty():
		return current
	return lit[(lit.find(current) + 1) % lit.size()]


## Liefert die Tageszeiten, die gewürfelt werden können.
func _pickable() -> Array[TimeOfDay]:
	var result: Array[TimeOfDay] = []
	for time in times:
		if time != null and time.is_pickable():
			result.append(time)
	return result
