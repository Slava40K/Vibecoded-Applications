class_name EngineSoundProfile
extends RefCounted
## Klangbild eines Panzermotors: welche Schleifen spielen und wie weit sich
## ihre Tonhöhe mit der Drehzahl ändert.
##
## Zuständig: Agent "Audio-Design". Entwurfsmuster: [b]Flyweight[/b]. Jeder
## Panzertyp teilt ein Profil ([method for_kind]); der veränderliche Zustand
## (Drehzahl, Abspieler) steckt in [EngineSoundModel] und [TankEngineVoice].
##
## Die Schleifen liegen unter [code]assets/audio/vehicles/[/code] (erzeugt mit
## [code]tools/audio_gen/make_engine_placeholders.py[/code]):
## [br]- Maybach HL 120 (V12-Ottomotor, Panzer III und IV): Leerlauf mit
##   800/min aufgenommen, Fahrt mit 2200/min.
## [br]- V-2 (V12-Diesel, T-34): Leerlauf mit 600/min, Fahrt mit 1500/min.
## [br]- Ketten: gemeinsames Rasseln, aufgenommen bei etwa 4 m/s.
## Die Tonhöhe (Abspielgeschwindigkeit) bildet daraus die übrigen Drehzahlen.

## Kennung der Leerlaufschleife.
var idle_id: StringName
## Kennung der Fahrschleife.
var drive_id: StringName
## Kennung des Kettenrasselns.
var tracks_id: StringName = &"vehicles/tracks"
## Tonhöhe der Leerlaufschleife bei Drehzahl 0 (x) und 1 (y).
var idle_pitch: Vector2 = Vector2(1.0, 1.45)
## Tonhöhe der Fahrschleife bei Drehzahl 0 (x) und 1 (y).
var drive_pitch: Vector2 = Vector2(0.6, 1.2)
## Tonhöhe des Kettenrasselns im Stand (x) und bei Höchsttempo (y). Das
## Rasseln wird mit dem Tempo schneller, weil mehr Glieder je Sekunde aufschlagen.
var tracks_pitch: Vector2 = Vector2(0.55, 1.3)
## Zuschlag in Dezibel auf alle Motorschichten (der Diesel ist lauter).
var engine_db: float = 0.0
## Zuschlag in Dezibel auf das Kettenrasseln.
var tracks_db: float = 0.0

## Bereits erzeugte Profile je Panzertyp.
static var _cache: Dictionary = {}


## Liefert das geteilte Profil des Panzertyps [param tank_kind].
static func for_kind(tank_kind: TankBlueprint.Kind) -> EngineSoundProfile:
	if not _cache.has(tank_kind):
		_cache[tank_kind] = _build(tank_kind)
	return _cache[tank_kind]


## Baut das Profil des Panzertyps [param tank_kind].
static func _build(tank_kind: TankBlueprint.Kind) -> EngineSoundProfile:
	var profile := EngineSoundProfile.new()
	match tank_kind:
		TankBlueprint.Kind.T34:
			profile.idle_id = &"vehicles/engine/v2/idle"
			profile.drive_id = &"vehicles/engine/v2/drive"
			profile.idle_pitch = Vector2(1.0, 1.5)
			profile.tracks_pitch = Vector2(0.55, 1.5)  # schnellster Panzer (7 m/s)
			profile.engine_db = 1.0
		TankBlueprint.Kind.PANZER_3:
			profile.idle_id = &"vehicles/engine/maybach/idle"
			profile.drive_id = &"vehicles/engine/maybach/drive"
			profile.tracks_pitch = Vector2(0.55, 1.35)
		_:
			profile.idle_id = &"vehicles/engine/maybach/idle"
			profile.drive_id = &"vehicles/engine/maybach/drive"
			profile.drive_pitch = Vector2(0.58, 1.15)  # schwerer, etwas träger
			profile.tracks_pitch = Vector2(0.5, 1.25)
			profile.tracks_db = 1.0
	return profile


## Liefert alle Kennungen, die das Profil braucht.
func get_cue_ids() -> Array[StringName]:
	return [idle_id, drive_id, tracks_id]
