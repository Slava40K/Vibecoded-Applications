class_name AudioTestBench
extends Node
## Hörprobe für die Entwicklung (nur in Debug-Builds aktiv).
##
## [b]F9[/b]: nächster Probeschuss. Reihenfolge: jede Waffe in 15 m, 120 m
## und 350 m Entfernung rechts vom Ohr. So hört man Knall, Fernklang und
## die Verzögerung durch die Schallgeschwindigkeit.
## [br][b]F10[/b]: nächster übriger Klang (Einschläge, Stimmen, Welt …)
## in 12 m Entfernung.
## [br]Jede Probe wird im Ausgabe-Fenster von Godot genannt.
##
## Die Tasten werden direkt abgefragt und nicht über [code]InputSetup[/code]
## eingetragen, weil die Prüfbank nicht zum Spiel gehört.

## Waffen-IDs aus [code]scripts/data/weapons.gd[/code].
const WEAPONS: PackedStringArray = ["kar98k", "mosin", "mp40", "ppsh41", "mg34", "dp28"]
## Entfernungen der Probeschüsse in Metern.
const DISTANCES: PackedFloat32Array = [15.0, 120.0, 350.0]
## Entfernung der übrigen Proben in Metern.
const OTHER_DISTANCE: float = 12.0

## Fassade zum Abspielen.
var _service: AudioFacade
## Laufende Nummer des nächsten Probeschusses.
var _shot_index: int = 0
## Laufende Nummer der nächsten übrigen Probe.
var _other_index: int = 0


## Setzt die Fassade, über die gespielt wird.
func setup(service: AudioFacade) -> void:
	_service = service


## Reagiert auf F9 und F10.
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F9:
			_play_next_shot()
		KEY_F10:
			_play_next_other()


## Spielt den nächsten Probeschuss.
func _play_next_shot() -> void:
	@warning_ignore("integer_division")
	var weapon := WEAPONS[(_shot_index / DISTANCES.size()) % WEAPONS.size()]
	var distance := DISTANCES[_shot_index % DISTANCES.size()]
	_shot_index += 1
	print("AudioTestBench: Schuss %s in %d m" % [weapon, int(distance)])
	_service.play_layered(StringName("weapons/%s/near" % weapon), StringName("weapons/%s/far" % weapon), _point_at(distance))


## Spielt den nächsten übrigen Klang (alles außer Waffen und Umgebungsteppich).
func _play_next_other() -> void:
	var ids := _service.get_sound_ids().filter(func(sound_id: StringName) -> bool:
		return not String(sound_id).begins_with("weapons/") and not String(sound_id).begins_with("ambience/"))
	if ids.is_empty():
		print("AudioTestBench: keine Sounds gefunden")
		return
	var id: StringName = ids[_other_index % ids.size()]
	_other_index += 1
	print("AudioTestBench: %s" % id)
	_service.play_at(id, _point_at(OTHER_DISTANCE))


## Liefert einen Punkt [param distance] Meter rechts vom Ohr, auf Bodenhöhe.
func _point_at(distance: float) -> Vector3:
	var ear := _service.get_listener_position()
	var camera := get_viewport().get_camera_3d()
	var right := camera.global_basis.x if camera else Vector3.RIGHT
	right.y = 0.0
	return Vector3(ear.x, 0.0, ear.z) + right.normalized() * distance
