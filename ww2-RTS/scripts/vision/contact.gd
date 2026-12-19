class_name Contact
extends RefCounted
## Was ein Trupp über einen einzelnen Gegner weiß: wann und wo er zuletzt
## gesehen wurde.
##
## Der Gegner wird als [Variant] gehalten, weil er inzwischen freigegeben sein
## kann; vor jeder Verwendung [method get_enemy] prüfen.

## Der gesehene Gegner (kann ungültig werden).
var _enemy: Variant
## Spielzeit der letzten Sichtung in Sekunden.
var _last_seen: float
## Position bei der letzten Sichtung.
var _last_position: Vector3


## Erzeugt den Kontakt für [param enemy], gesehen zur Spielzeit [param now].
func _init(enemy: Soldier, now: float) -> void:
	_enemy = enemy
	refresh(now)


## Vermerkt eine neue Sichtung zur Spielzeit [param now].
func refresh(now: float) -> void:
	_last_seen = now
	_last_position = (_enemy as Soldier).global_position


## Liefert den Gegner oder [code]null[/code], falls er nicht mehr existiert.
func get_enemy() -> Soldier:
	return _enemy as Soldier if is_instance_valid(_enemy) else null


## Liefert [code]true[/code], wenn der Gegner vor höchstens
## [constant VisionConfig.CONTACT_TIMEOUT] Sekunden gesehen wurde und lebt.
func is_current(now: float) -> bool:
	var enemy := get_enemy()
	return enemy != null and enemy.is_alive() and now - _last_seen <= VisionConfig.CONTACT_TIMEOUT


## Liefert [code]true[/code], solange die letzte Position noch gemerkt wird.
func is_remembered(now: float) -> bool:
	return now - _last_seen <= VisionConfig.MEMORY_TIME


## Liefert die Position bei der letzten Sichtung.
func get_last_position() -> Vector3:
	return _last_position
