class_name VoicePool
extends Node
## Vorrat wiederverwendbarer Abspieler mit Stimmenbegrenzung.
##
## Ein Gefecht erzeugt Hunderte Klänge pro Minute. Statt für jeden Schuss
## einen neuen Knoten anzulegen, hält der Pool eine feste Anzahl Abspieler
## bereit (Objekt-Pool, ergänzt das [b]Flyweight[/b] der [SoundCue]s).
## Sind alle belegt, verdrängt ein Klang mit gleichem oder höherem
## [member SoundCue.priority] den ältesten Klang mit dem niedrigsten Vorrang;
## sonst wird er verworfen. So bleibt die Mischung klar und die CPU-Last fest.

## Höchstzahl gleichzeitiger Klänge in der Welt.
@export var max_3d_voices: int = 48
## Höchstzahl gleichzeitiger Klänge ohne Position.
@export var max_2d_voices: int = 8

## Abspieler in der Welt.
var _players_3d: Array[AudioStreamPlayer3D] = []
## Abspieler ohne Position.
var _players_2d: Array[AudioStreamPlayer] = []
## Abspieler → Vorrang des gerade gespielten Klangs.
var _priority: Dictionary[Node, int] = {}
## Abspieler → Startzeit in Millisekunden.
var _started: Dictionary[Node, int] = {}


## Legt alle Abspieler an.
func _ready() -> void:
	for i in max_3d_voices:
		var player := AudioStreamPlayer3D.new()
		player.name = "Voice3D_%02d" % i
		player.panning_strength = 1.0
		player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(player)
		_players_3d.append(player)
	for i in max_2d_voices:
		var player := AudioStreamPlayer.new()
		player.name = "Voice2D_%02d" % i
		add_child(player)
		_players_2d.append(player)


## Spielt [param cue] an [param position] mit [param extra_db] Zusatzlautstärke.
## [param bus_override] leitet den Klang auf einen anderen Bus um (z. B.
## [constant AudioBuses.MUFFLED] hinter Wänden); leer = Bus des Cues.
## Liefert [code]false[/code], wenn kein Abspieler frei war.
func play_3d(cue: SoundCue, position: Vector3, extra_db: float = 0.0, bus_override: StringName = &"") -> bool:
	var player := _acquire(_players_3d, cue.priority) as AudioStreamPlayer3D
	if player == null:
		return false
	cue.configure_3d(player, extra_db)
	if not bus_override.is_empty():
		player.bus = bus_override
	player.global_position = position
	_start(player, cue.priority)
	return true


## Spielt [param cue] ohne Position. Liefert [code]false[/code], wenn kein Abspieler frei war.
func play_2d(cue: SoundCue, extra_db: float = 0.0) -> bool:
	var player := _acquire(_players_2d, cue.priority) as AudioStreamPlayer
	if player == null:
		return false
	cue.configure_2d(player, extra_db)
	_start(player, cue.priority)
	return true


## Stoppt alle Klänge in der Welt; Klänge ohne Position laufen weiter.
func stop_all_3d() -> void:
	for player in _players_3d:
		player.stop()


## Stoppt alle Klänge und gibt die Streams frei (beim Beenden des Spiels).
func release_all() -> void:
	for player: Node in _players_3d + _players_2d:
		player.call(&"stop")
		player.set(&"stream", null)
	_priority.clear()
	_started.clear()


## Anzahl der gerade spielenden Abspieler in der Welt (für Fehlersuche).
func get_active_3d_count() -> int:
	return _players_3d.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size()


## Startet [param player] und merkt sich Vorrang und Startzeit.
func _start(player: Node, priority: int) -> void:
	_priority[player] = priority
	_started[player] = Time.get_ticks_msec()
	player.call(&"play")


## Liefert einen freien Abspieler aus [param players] oder verdrängt einen
## schwächeren. [code]null[/code], wenn alle wichtiger als [param priority] sind.
func _acquire(players: Array, priority: int) -> Node:
	var victim: Node = null
	for player: Node in players:
		if not player.get(&"playing"):
			return player
		if _priority[player] > priority:
			continue
		if victim == null or _is_better_victim(player, victim):
			victim = player
	if victim:
		victim.call(&"stop")
	return victim


## [code]true[/code], wenn [param candidate] eher verdrängt werden soll als [param current]:
## zuerst niedrigerer Vorrang, bei Gleichstand der ältere Klang.
func _is_better_victim(candidate: Node, current: Node) -> bool:
	if _priority[candidate] != _priority[current]:
		return _priority[candidate] < _priority[current]
	return _started[candidate] < _started[current]
