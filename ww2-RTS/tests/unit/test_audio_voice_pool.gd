extends "res://tests/framework/test_case.gd"
## Unit-Tests für VoicePool (Begrenzung gleichzeitiger Stimmen, Verdrängung nach Vorrang).
##
## Spezifikation (Doc-Kommentar VoicePool): Feste Anzahl Abspieler. "Sind alle
## belegt, verdrängt ein Klang mit gleichem oder höherem SoundCue.priority den
## ältesten Klang mit dem niedrigsten Vorrang; sonst wird er verworfen."
##
## Headless gibt es kein Audiogerät; geprüft werden die Abspieler-Knoten
## (playing, stream, Bus, Position), nicht hörbarer Ton. Die Test-Klänge sind
## Endlosschleifen, damit kein Klang während eines Tests von selbst endet.

var pool: VoicePool


func before_each() -> void:
	pool = VoicePool.new()
	pool.max_3d_voices = 3
	pool.max_2d_voices = 2
	add_child(pool)


func after_each() -> void:
	if is_instance_valid(pool):
		pool.release_all()
		pool.free()


## Stiller Klang als Endlosschleife ([param looping]) oder mit fester Länge.
func _stream(looping: bool = true, seconds: float = 0.5) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(seconds * 8000.0) * 2)
	wav.data = data
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(seconds * 8000.0)
	return wav


func _cue(priority: int, bus: StringName = AudioBuses.WEAPONS, looping: bool = true) -> SoundCue:
	var cue := SoundCue.new()
	cue.stream = _stream(looping)
	cue.priority = priority
	cue.bus = bus
	return cue


func _players_3d() -> Array[AudioStreamPlayer3D]:
	var result: Array[AudioStreamPlayer3D] = []
	for child in pool.get_children():
		if child is AudioStreamPlayer3D:
			result.append(child)
	return result


func _players_2d() -> Array[AudioStreamPlayer]:
	var result: Array[AudioStreamPlayer] = []
	for child in pool.get_children():
		if child is AudioStreamPlayer:
			result.append(child)
	return result


## Liefert den Abspieler, der gerade [param cue] spielt, oder null.
func _player_of(cue: SoundCue) -> Node:
	for child in pool.get_children():
		if child.get(&"playing") and child.get(&"stream") == cue.stream:
			return child
	return null


## Wartet, bis die Uhr eine Millisekunde weiter ist, damit "ältester Klang" eindeutig ist.
func _tick() -> void:
	OS.delay_msec(3)


# ================================================================ Aufbau

func test_default_limits() -> void:
	var fresh := VoicePool.new()
	assert_eq(fresh.max_3d_voices, 48, "höchstens 48 Klänge in der Welt")
	assert_eq(fresh.max_2d_voices, 8, "höchstens 8 Klänge ohne Position")
	fresh.free()


func test_creates_fixed_number_of_players() -> void:
	assert_eq(_players_3d().size(), 3, "genau max_3d_voices Abspieler in der Welt")
	assert_eq(_players_2d().size(), 2, "genau max_2d_voices Abspieler ohne Position")
	assert_eq(pool.get_active_3d_count(), 0, "anfangs spielt nichts")
	for player in _players_3d():
		assert_false(player.playing, "%s ist frei" % player.name)
		assert_eq(player.doppler_tracking, AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED, "%s ohne Doppler" % player.name)


# ================================================================ Abspielen

func test_play_3d_configures_and_starts_a_player() -> void:
	var cue := _cue(5, AudioBuses.VOICES)
	cue.volume_db = -4.0
	cue.unit_size = 17.0
	var ok := pool.play_3d(cue, Vector3(12, 1.5, -30), -2.0)
	assert_true(ok, "freier Abspieler vorhanden")
	assert_eq(pool.get_active_3d_count(), 1, "ein Klang aktiv")
	var player := _player_of(cue) as AudioStreamPlayer3D
	assert_not_null(player, "ein 3D-Abspieler spielt den Cue")
	if player:
		assert_almost(player.global_position, Vector3(12, 1.5, -30), 0.001, "an der gewünschten Position")
		assert_eq(player.bus, AudioBuses.VOICES, "auf dem Bus des Cues")
		assert_almost(player.volume_db, -6.0, 0.0001, "Grundlautstärke + Zusatz")
		assert_almost(player.unit_size, 17.0, 0.0001, "Reichweite des Cues")


func test_play_2d_configures_and_starts_a_player() -> void:
	var cue := _cue(0, AudioBuses.UI)
	cue.volume_db = -3.0
	assert_true(pool.play_2d(cue, -1.0), "freier Abspieler vorhanden")
	var player := _player_of(cue) as AudioStreamPlayer
	assert_not_null(player, "ein 2D-Abspieler spielt den Cue")
	if player:
		assert_eq(player.bus, AudioBuses.UI, "auf dem Bus des Cues")
		assert_almost(player.volume_db, -4.0, 0.0001, "Grundlautstärke + Zusatz")
	assert_eq(pool.get_active_3d_count(), 0, "2D-Klang belegt keinen 3D-Abspieler")


func test_each_sound_gets_its_own_player() -> void:
	var cues: Array[SoundCue] = [_cue(1), _cue(1), _cue(1)]
	var used: Array[Node] = []
	for cue in cues:
		assert_true(pool.play_3d(cue, Vector3.ZERO), "Platz frei")
		var player := _player_of(cue)
		assert_not_null(player, "spielt")
		assert_not_has(used, player, "kein Abspieler doppelt vergeben")
		used.append(player)
	assert_eq(pool.get_active_3d_count(), 3, "drei gleichzeitig")


func test_same_cue_can_play_several_times_at_once() -> void:
	var cue := _cue(1)
	assert_true(pool.play_3d(cue, Vector3(1, 0, 0)), "erster")
	assert_true(pool.play_3d(cue, Vector3(2, 0, 0)), "zweiter")
	assert_eq(pool.get_active_3d_count(), 2, "derselbe Cue (Flyweight) zweimal gleichzeitig")
	var positions: Array[Vector3] = []
	for player in _players_3d():
		if player.playing:
			positions.append(player.global_position)
	assert_has(positions, Vector3(1, 0, 0), "erste Position")
	assert_has(positions, Vector3(2, 0, 0), "zweite Position")


# ================================================================ Begrenzung und Verdrängung

func test_never_more_than_max_voices() -> void:
	for i in 10:
		pool.play_3d(_cue(1), Vector3(i, 0, 0))
		_tick()
		assert_true(pool.get_active_3d_count() <= 3, "nie mehr als max_3d_voices aktiv (nach %d Klängen)" % (i + 1))
	assert_eq(pool.get_active_3d_count(), 3, "Pool voll ausgelastet")
	assert_eq(_players_3d().size(), 3, "keine zusätzlichen Abspieler angelegt")


func test_lower_priority_is_dropped_when_full() -> void:
	var playing: Array[SoundCue] = [_cue(5), _cue(5), _cue(5)]
	for cue in playing:
		pool.play_3d(cue, Vector3.ZERO)
	var weak := _cue(4)
	assert_false(pool.play_3d(weak, Vector3.ZERO), "schwächerer Klang wird verworfen")
	assert_null(_player_of(weak), "schwächerer Klang spielt nicht")
	for cue in playing:
		assert_not_null(_player_of(cue), "laufende wichtigere Klänge bleiben")


func test_equal_priority_replaces_oldest() -> void:
	var first := _cue(5)
	var second := _cue(5)
	var third := _cue(5)
	pool.play_3d(first, Vector3.ZERO)
	_tick()
	pool.play_3d(second, Vector3.ZERO)
	_tick()
	pool.play_3d(third, Vector3.ZERO)
	_tick()
	var newcomer := _cue(5)
	assert_true(pool.play_3d(newcomer, Vector3(7, 0, 7)), "gleicher Vorrang verdrängt")
	assert_null(_player_of(first), "der älteste Klang wurde verdrängt")
	assert_not_null(_player_of(second), "jüngerer Klang bleibt")
	assert_not_null(_player_of(third), "jüngster Klang bleibt")
	var player := _player_of(newcomer) as AudioStreamPlayer3D
	assert_not_null(player, "neuer Klang spielt")
	if player:
		assert_almost(player.global_position, Vector3(7, 0, 7), 0.001, "an seiner Position")
	assert_eq(pool.get_active_3d_count(), 3, "weiterhin drei aktiv")


func test_higher_priority_replaces_lowest_priority_first() -> void:
	var old_important := _cue(8)
	var weak := _cue(2)
	var medium := _cue(5)
	pool.play_3d(old_important, Vector3.ZERO)
	_tick()
	pool.play_3d(medium, Vector3.ZERO)
	_tick()
	pool.play_3d(weak, Vector3.ZERO)
	_tick()
	var shot := _cue(10)
	assert_true(pool.play_3d(shot, Vector3.ZERO), "höherer Vorrang verdrängt")
	assert_null(_player_of(weak), "der Klang mit dem niedrigsten Vorrang weicht, obwohl er der jüngste ist")
	assert_not_null(_player_of(old_important), "wichtiger alter Klang bleibt")
	assert_not_null(_player_of(medium), "mittlerer Klang bleibt")
	assert_not_null(_player_of(shot), "neuer Klang spielt")


func test_among_lowest_priority_the_oldest_goes() -> void:
	var weak_old := _cue(2)
	var strong := _cue(9)
	var weak_new := _cue(2)
	pool.play_3d(weak_old, Vector3.ZERO)
	_tick()
	pool.play_3d(strong, Vector3.ZERO)
	_tick()
	pool.play_3d(weak_new, Vector3.ZERO)
	_tick()
	var newcomer := _cue(6)
	assert_true(pool.play_3d(newcomer, Vector3.ZERO), "verdrängt")
	assert_null(_player_of(weak_old), "bei gleichem niedrigstem Vorrang weicht der ältere")
	assert_not_null(_player_of(weak_new), "der jüngere schwache Klang bleibt")
	assert_not_null(_player_of(strong), "der starke Klang bleibt")


func test_medium_priority_only_displaces_weaker_or_equal() -> void:
	var strong_a := _cue(9)
	var strong_b := _cue(9)
	var weak := _cue(1)
	pool.play_3d(strong_a, Vector3.ZERO)
	_tick()
	pool.play_3d(weak, Vector3.ZERO)
	_tick()
	pool.play_3d(strong_b, Vector3.ZERO)
	_tick()
	var medium := _cue(5)
	assert_true(pool.play_3d(medium, Vector3.ZERO), "mittlerer Klang findet den schwachen")
	assert_null(_player_of(weak), "schwacher Klang verdrängt")
	var another := _cue(5)
	_tick()
	assert_true(pool.play_3d(another, Vector3.ZERO), "gleicher Vorrang verdrängt den mittleren")
	assert_null(_player_of(medium), "mittlerer Klang verdrängt")
	assert_not_null(_player_of(strong_a), "starker Klang A unberührt")
	assert_not_null(_player_of(strong_b), "starker Klang B unberührt")


func test_2d_pool_has_its_own_limit() -> void:
	var a := _cue(3, AudioBuses.UI)
	var b := _cue(3, AudioBuses.UI)
	assert_true(pool.play_2d(a), "erster 2D-Klang")
	_tick()
	assert_true(pool.play_2d(b), "zweiter 2D-Klang")
	_tick()
	assert_false(pool.play_2d(_cue(1, AudioBuses.UI)), "schwächerer 2D-Klang verworfen, wenn beide Abspieler belegt sind")
	var c := _cue(3, AudioBuses.UI)
	assert_true(pool.play_2d(c), "gleich starker 2D-Klang verdrängt")
	assert_null(_player_of(a), "ältester 2D-Klang verdrängt")
	assert_not_null(_player_of(b), "jüngerer 2D-Klang bleibt")
	assert_true(pool.play_3d(_cue(0), Vector3.ZERO), "voller 2D-Pool blockiert die 3D-Abspieler nicht")


func test_full_3d_pool_does_not_block_2d() -> void:
	for i in 3:
		pool.play_3d(_cue(10), Vector3.ZERO)
	assert_true(pool.play_2d(_cue(0, AudioBuses.UI)), "Oberflächenklang spielt trotz voller 3D-Stimmen")


# ================================================================ Freigabe

func test_finished_sound_frees_its_voice() -> void:
	for i in 3:
		var short := _cue(10, AudioBuses.WEAPONS, false)
		short.stream = _stream(false, 0.05)
		pool.play_3d(short, Vector3.ZERO)
	assert_eq(pool.get_active_3d_count(), 3, "voll")
	var deadline := Time.get_ticks_msec() + 5000
	while pool.get_active_3d_count() > 0 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)   # echte Zeit: der Ton läuft im Audio-Thread, Bilder vergehen headless schneller
		await get_tree().process_frame
	assert_eq(pool.get_active_3d_count(), 0, "zu Ende gespielte Klänge geben ihre Abspieler frei")
	var weak := _cue(0)
	assert_true(pool.play_3d(weak, Vector3.ZERO), "danach findet auch der schwächste Klang einen freien Abspieler")


func test_release_all_stops_and_releases_streams() -> void:
	for i in 3:
		pool.play_3d(_cue(5), Vector3.ZERO)
	for i in 2:
		pool.play_2d(_cue(5, AudioBuses.UI))
	pool.release_all()
	assert_eq(pool.get_active_3d_count(), 0, "kein 3D-Klang mehr aktiv")
	for player in _players_3d():
		assert_false(player.playing, "%s gestoppt" % player.name)
		assert_null(player.stream, "%s hält keinen Stream mehr" % player.name)
	for player in _players_2d():
		assert_false(player.playing, "%s gestoppt" % player.name)
		assert_null(player.stream, "%s hält keinen Stream mehr" % player.name)
	assert_true(pool.play_3d(_cue(0), Vector3.ZERO), "nach release_all ist der Pool wieder benutzbar")
