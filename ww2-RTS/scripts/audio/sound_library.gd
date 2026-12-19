class_name SoundLibrary
extends RefCounted
## Verzeichnis aller [SoundCue]s, adressiert über eine Kennung.
##
## Die Kennung ist der Ordnerpfad unter [code]res://assets/audio/[/code], z. B.
## [code]&"weapons/kar98k/near"[/code] oder [code]&"voices/de/move"[/code].
## Aufgebaut wird die Bibliothek vom [SoundLibraryBuilder].

## Kennung → Cue.
var _cues: Dictionary[StringName, SoundCue] = {}


## Trägt [param cue] unter [param id] ein; ein vorhandener Eintrag wird ersetzt.
func register(id: StringName, cue: SoundCue) -> void:
	_cues[id] = cue


## Liefert den Cue zu [param id] oder [code]null[/code], wenn es ihn nicht gibt.
func get_cue(id: StringName) -> SoundCue:
	return _cues.get(id, null)


## Liefert [code]true[/code], wenn es einen Cue zu [param id] gibt.
func has_cue(id: StringName) -> bool:
	return _cues.has(id)


## Liefert alle Kennungen, alphabetisch sortiert (für Fehlersuche und Tests).
func get_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in _cues:
		ids.append(id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


## Anzahl der Cues.
func size() -> int:
	return _cues.size()
