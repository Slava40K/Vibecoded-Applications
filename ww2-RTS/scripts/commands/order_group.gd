class_name OrderGroup
extends OrderReceiver
## Gruppe von Befehlsempfängern, die wie ein einziger behandelt wird.
##
## Entwurfsmuster: [b]Composite[/b] (Rolle "Composite"). Bewegungsbefehle
## werden quer zur Blickrichtung aufgefächert, damit mehrere Trupps nicht
## auf denselben Punkt laufen. Gruppen können verschachtelt werden.

## Größter Abstand (m) eines Mitglieds von der Gruppenmitte, bis zu dem
## [member keep_shape] die Aufstellung erhält; weiter verstreute Gruppen
## werden aufgefächert.
const MAX_SHAPE_RADIUS: float = 15.0

## Seitlicher Abstand zwischen den Mitgliedern in Metern.
var lateral_spacing: float = 18.0
## [code]true[/code] = bei Bewegungen behält jedes Mitglied seinen Versatz zur
## Gruppenmitte (die Aufstellung wandert als Ganzes zum Ziel), solange die
## Gruppe nicht weiter als [constant MAX_SHAPE_RADIUS] verstreut ist.
var keep_shape: bool = false

## Mitglieder der Gruppe (Blätter oder weitere Gruppen).
var _members: Array[OrderReceiver] = []


## Erzeugt eine Gruppe mit dem seitlichen Abstand [param spacing] in Metern.
func _init(spacing: float = 18.0) -> void:
	lateral_spacing = spacing


## Fügt [param member] hinzu.
func add(member: OrderReceiver) -> void:
	_members.append(member)


## Entfernt [param member].
func remove(member: OrderReceiver) -> void:
	_members.erase(member)


## Liefert die Anzahl der Mitglieder.
func size() -> int:
	return _members.size()


## Fächert den Befehl auf: Mitglied i erhält ein seitlich versetztes Ziel.
## Leere Mitglieder (z. B. aufgeriebene Trupps) zählen nicht mit. Ohne
## Blickrichtung gilt die Standardrichtung der Gruppe.
func receive_move(target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> void:
	var active := _active_members()
	if keep_shape and _move_keeping_shape(active, target, facing, use_cover, run):
		return
	var flat := Vector3(facing.x, 0.0, facing.z)
	if flat.length_squared() < 0.001:
		flat = get_default_facing()
	flat = flat.normalized()
	var right := Vector3(-flat.z, 0.0, flat.x)
	var count := active.size()
	for i in count:
		var offset := right * (i - (count - 1) / 2.0) * lateral_spacing
		active[i].receive_move(target + offset, facing, use_cover, run)


## Bewegt [param active] mit erhaltener Aufstellung: Ziel plus Versatz
## jedes Mitglieds zur Gruppenmitte. Liefert [code]false[/code] (und bewegt
## niemanden), wenn die Gruppe zu verstreut ist oder nur ein Mitglied hat.
func _move_keeping_shape(active: Array[OrderReceiver], target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> bool:
	if active.size() < 2:
		return false
	var center := Vector3.ZERO
	for member in active:
		center += member.get_center()
	center /= active.size()
	var offsets: Array[Vector3] = []
	for member in active:
		var offset := member.get_center() - center
		offset.y = 0.0
		if offset.length() > MAX_SHAPE_RADIUS:
			return false
		offsets.append(offset)
	for i in active.size():
		active[i].receive_move(target + offsets[i], facing, use_cover, run)
	return true


## Alle Mitglieder drehen sich zum Punkt [param point].
func receive_face(point: Vector3) -> void:
	for member in _members:
		member.receive_face(point)


## Alle Mitglieder werfen eine Handgranate auf [param point] (wer kann).
func receive_grenade(point: Vector3) -> void:
	for member in _members:
		member.receive_grenade(point)


## Alle Mitglieder werfen eine Rauchgranate auf [param point] (wer kann).
func receive_smoke(point: Vector3) -> void:
	for member in _members:
		member.receive_smoke(point)


## Alle Mitglieder gliedern eigenständige Soldaten wieder ein.
func receive_rejoin() -> void:
	for member in _members:
		member.receive_rejoin()


## Alle Mitglieder leisten Pionierarbeit (wer es kann).
func receive_engineering(task: StringName) -> void:
	for member in _members:
		member.receive_engineering(task)


## Alle Mitglieder bleiben stehen.
func receive_stop() -> void:
	for member in _members:
		member.receive_stop()


## Gibt allen Mitgliedern dieselbe Haltung vor.
func receive_stance(stance: int) -> void:
	for member in _members:
		member.receive_stance(stance)


## Alle Mitglieder konzentrieren ihr Feuer auf [param target].
func receive_attack(target: Squad) -> void:
	for member in _members:
		member.receive_attack(target)


## Alle Mitglieder bekämpfen den Panzer [param target].
func receive_attack_tank(target: Tank) -> void:
	for member in _members:
		member.receive_attack_tank(target)


## Schaltet "Feuer halten" für alle Mitglieder.
func receive_fire_mode(hold: bool) -> void:
	for member in _members:
		member.receive_fire_mode(hold)


## Liefert [code]true[/code], wenn alle Mitglieder "Feuer halten" haben.
func is_holding_fire() -> bool:
	for member in _members:
		if not member.is_holding_fire():
			return false
	return not _members.is_empty()


## Liefert die Partei des ersten Mitglieds.
func get_faction() -> Faction.Id:
	return _members[0].get_faction() if not _members.is_empty() else Faction.Id.GERMAN


## Liefert den Mittelpunkt aller nicht leeren Mitglieder (sind alle leer: aller).
func get_center() -> Vector3:
	var active := _active_members()
	if active.is_empty():
		active = _members
	if active.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for member in active:
		sum += member.get_center()
	return sum / active.size()


## Liefert die Standard-Blickrichtung des ersten nicht leeren Mitglieds.
func get_default_facing() -> Vector3:
	var active := _active_members()
	if active.is_empty():
		active = _members
	return active[0].get_default_facing() if not active.is_empty() else Vector3.FORWARD


## Liefert alle Mitglieder, die noch ansprechbare Einheiten haben.
func _active_members() -> Array[OrderReceiver]:
	var result: Array[OrderReceiver] = []
	for member in _members:
		if not member.is_empty():
			result.append(member)
	return result


## Leer, wenn alle Mitglieder leer sind.
func is_empty() -> bool:
	for member in _members:
		if not member.is_empty():
			return false
	return true
