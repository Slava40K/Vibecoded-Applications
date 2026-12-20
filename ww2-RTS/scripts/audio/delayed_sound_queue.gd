class_name DelayedSoundQueue
extends RefCounted
## Warteschlange für Klänge, die wegen der Schalllaufzeit später starten.
##
## Ersetzt einzelne [SceneTreeTimer]: Bei bis zu 30 Schüssen pro Sekunde
## (MG-Feuerstöße) wären das sehr viele kurzlebige Timer. Die Schlange ist
## nach Startzeit sortiert; [method pop_due] liefert jedes Bild nur die
## fälligen Einträge. Beim Beenden leert [method clear] alles, damit keine
## Klänge über das Spielende hinaus festgehalten werden.

## Ein wartender Klang.
class Entry:
	## Startzeit in Millisekunden seit Programmstart.
	var due_msec: int
	## Abzuspielender Cue.
	var cue: SoundCue
	## Position in der Welt.
	var position: Vector3
	## Zusatzlautstärke in Dezibel.
	var extra_db: float
	## Ersatz-Bus oder leer (siehe [method VoicePool.play_3d]).
	var bus_override: StringName

	## Legt einen Eintrag an.
	func _init(p_due: int, p_cue: SoundCue, p_position: Vector3, p_extra_db: float, p_bus: StringName) -> void:
		due_msec = p_due
		cue = p_cue
		position = p_position
		extra_db = p_extra_db
		bus_override = p_bus

## Wartende Einträge, aufsteigend nach [member Entry.due_msec].
var _entries: Array[Entry] = []


## Reiht [param cue] ein, das in [param delay] Sekunden an [param position] spielen soll.
## [param bus_override] wird an [method VoicePool.play_3d] weitergegeben.
func push(cue: SoundCue, position: Vector3, extra_db: float, delay: float, bus_override: StringName = &"") -> void:
	var entry := Entry.new(Time.get_ticks_msec() + int(delay * 1000.0), cue, position, extra_db, bus_override)
	var index := _entries.bsearch_custom(entry, func(a: Entry, b: Entry) -> bool: return a.due_msec < b.due_msec, false)
	_entries.insert(index, entry)


## Entnimmt alle Einträge, deren Startzeit erreicht ist, in zeitlicher Reihenfolge.
func pop_due() -> Array[Entry]:
	var now := Time.get_ticks_msec()
	var count := 0
	while count < _entries.size() and _entries[count].due_msec <= now:
		count += 1
	var due: Array[Entry] = _entries.slice(0, count)
	_entries = _entries.slice(count)
	return due


## Verwirft alle wartenden Einträge.
func clear() -> void:
	_entries.clear()


## Anzahl wartender Einträge.
func size() -> int:
	return _entries.size()
