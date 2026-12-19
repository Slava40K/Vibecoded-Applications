extends "res://tests/framework/test_case.gd"
## Integrationstests für den Autoload AudioService (Klasse AudioFacade) mit seinen
## echten Bausteinen: SoundLibrary, VoicePool, ListenerRig, DelayedSoundQueue,
## GameEventSoundMapper, AmbiencePlayer, AudioTestBench.
##
## Spezifikation: HANDOFF.md, "Audio-Dienst" (play_at / play_ui, Kennung =
## Ordnerpfad, Testtasten F9/F10) und die Doc-Kommentare in scripts/audio/*.
##
## Headless läuft der Dummy-Treiber: Geprüft wird, welche Abspieler-Knoten mit
## welchem Klang, Bus, Ort und welcher Lautstärke starten, nicht hörbarer Ton.

## Attrappe der Fassade für die Prüfbank: zeichnet auf, statt zu spielen.
class SpyService extends AudioFacade:
	var calls: Array[Dictionary] = []
	var ear: Vector3 = Vector3.ZERO
	var ids: Array[StringName] = []

	func play_at(id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append({"kind": "at", "id": id, "position": position})

	func play_layered(near_id: StringName, far_id: StringName, position: Vector3) -> void:
		calls.append({"kind": "layered", "id": near_id, "far": far_id, "position": position})

	func get_sound_ids() -> Array[StringName]:
		return ids

	func get_listener_position() -> Vector3:
		return ear


## Akustische Ausbreitung ohne Laufzeit (Schall unendlich schnell), um die
## Schichten ohne Warten zu prüfen.
class NoDelayAcoustic extends AcousticPropagation:
	func get_delay(_distance: float) -> float:
		return 0.0


var service: AudioFacade
var pool: VoicePool
var rig: ListenerRig
var _saved_propagation: SoundPropagation
var _saved_bus_db: Dictionary = {}
var _nodes: Array[Node] = []


func before_each() -> void:
	seed(20261219)
	service = AudioService
	pool = service.get_node("VoicePool") as VoicePool
	rig = service.get_node("ListenerRig") as ListenerRig
	_saved_propagation = service._propagation
	_reset()
	assert_null(get_viewport().get_camera_3d(), "Vorbedingung: keine Kamera aus anderen Tests übrig (das Ohr bliebe sonst nicht am Ursprung)")
	rig.global_position = Vector3.ZERO
	for i in AudioServer.bus_count:
		_saved_bus_db[i] = AudioServer.get_bus_volume_db(i)
	_nodes.clear()


func after_each() -> void:
	service.set_propagation(_saved_propagation)
	_reset()
	for i: int in _saved_bus_db:
		AudioServer.set_bus_volume_db(i, _saved_bus_db[i])
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	randomize()


## Stoppt alles und vergisst Mindestabstände und wartende Klänge.
func _reset() -> void:
	pool.release_all()
	service._delayed.clear()
	service._last_played.clear()


func _cue(id: StringName) -> SoundCue:
	return service._library.get_cue(id)


## Alle gerade spielenden 3D-Abspieler mit dem Klang [param id].
func _playing_3d(id: StringName) -> Array[AudioStreamPlayer3D]:
	var result: Array[AudioStreamPlayer3D] = []
	var cue := _cue(id)
	for child in pool.get_children():
		var player := child as AudioStreamPlayer3D
		if player and player.playing and cue and player.stream == cue.stream:
			result.append(player)
	return result


## Alle gerade spielenden 2D-Abspieler mit dem Klang [param id].
func _playing_2d(id: StringName) -> Array[AudioStreamPlayer]:
	var result: Array[AudioStreamPlayer] = []
	var cue := _cue(id)
	for child in pool.get_children():
		var player := child as AudioStreamPlayer
		if player and player.playing and cue and player.stream == cue.stream:
			result.append(player)
	return result


func _active_total() -> int:
	var count := 0
	for child in pool.get_children():
		if child.get(&"playing"):
			count += 1
	return count


## Wartet echte Zeit (der Ton und die Schalllaufzeit hängen an der Uhr, nicht an Bildern).
func _wait_real(msec: int) -> void:
	var deadline := Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await get_tree().process_frame
	await get_tree().process_frame


# ================================================================ Aufbau des Dienstes

func test_autoload_is_audio_facade() -> void:
	assert_not_null(get_node_or_null("/root/AudioService"), "Autoload AudioService vorhanden")
	assert_true(get_node("/root/AudioService") is AudioFacade, "Autoload ist eine AudioFacade")
	assert_eq(String(ProjectSettings.get_setting("autoload/AudioService", "")), "*res://scripts/audio/audio_service.gd", "Autoload zeigt auf scripts/audio/audio_service.gd")
	assert_eq(service.process_mode, Node.PROCESS_MODE_ALWAYS, "Klänge laufen auch bei pausiertem Spiel")


func test_building_blocks_exist() -> void:
	assert_true(service.get_node_or_null("VoicePool") is VoicePool, "VoicePool")
	assert_true(service.get_node_or_null("ListenerRig") is ListenerRig, "ListenerRig")
	assert_true(service.get_node_or_null("FootstepMonitor") is FootstepMonitor, "FootstepMonitor")
	assert_true(service.get_node_or_null("Ambience") is AmbiencePlayer, "AmbiencePlayer")
	assert_eq(service.get_node_or_null("AudioTestBench") != null, OS.is_debug_build(), "Prüfbank nur im Debug-Build")
	var listener := rig.get_node_or_null("Listener") as AudioListener3D
	assert_not_null(listener, "das Ohr ist ein AudioListener3D")
	if listener:
		assert_true(listener.is_current(), "das Ohr ist der aktive Hörer")


func test_pool_limits_of_the_service() -> void:
	var count_3d := 0
	var count_2d := 0
	for child in pool.get_children():
		if child is AudioStreamPlayer3D:
			count_3d += 1
		elif child is AudioStreamPlayer:
			count_2d += 1
	assert_eq(count_3d, 48, "48 Stimmen in der Welt")
	assert_eq(count_2d, 8, "8 Stimmen ohne Position")


func test_sound_ids_are_folder_paths() -> void:
	var ids := service.get_sound_ids()
	assert_true(ids.size() >= 40, "Klänge geladen (%d)" % ids.size())
	assert_has(ids, &"weapons/kar98k/near", "Beispiel aus HANDOFF")
	assert_has(ids, &"voices/de/move", "Beispiel aus HANDOFF")
	assert_has(ids, &"ui/click", "Beispiel aus HANDOFF")
	var sorted := ids.duplicate()
	sorted.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(ids, sorted, "alphabetisch sortiert")
	for id in ids:
		assert_true(service.has_sound(id), "has_sound('%s')" % id)
		assert_true(DirAccess.dir_exists_absolute("res://assets/audio".path_join(String(id))), "'%s' ist ein Ordner unter assets/audio" % id)
	assert_false(service.has_sound(&"weapons/kar98k"), "Zwischenordner ohne Dateien ist kein Klang")
	assert_false(service.has_sound(&"gibt/es/nicht"), "unbekannte Kennung")


func test_no_ambience_bed_at_start() -> void:
	# AMBIENCE_ID ist leer: "Wind am 19.12.2026 auf Wunsch des Nutzers entfernt".
	assert_eq(AudioFacade.AMBIENCE_ID, &"", "kein Umgebungsteppich eingestellt")
	var ambience := service.get_node("Ambience") as AmbiencePlayer
	assert_false(ambience.playing, "Umgebungsteppich spielt nicht")
	for id in service.get_sound_ids():
		assert_false(String(id).begins_with("ambience/wind"), "kein Wind-Klang mehr im Projekt ('%s')" % id)


# ================================================================ play_at

func test_play_at_starts_a_3d_voice_at_the_position() -> void:
	var position := Vector3(6, 0.5, -8)
	service.play_at(&"impacts/wood", position)
	var players := _playing_3d(&"impacts/wood")
	assert_eq(players.size(), 1, "genau ein Abspieler spielt den Klang")
	assert_eq(_active_total(), 1, "sonst spielt nichts")
	if players.size() == 1:
		var cue := _cue(&"impacts/wood")
		assert_almost(players[0].global_position, position, 0.001, "an der gewünschten Position")
		assert_eq(players[0].bus, AudioBuses.WEAPONS, "Einschlag auf dem Waffen-Bus")
		assert_almost(players[0].volume_db, cue.volume_db, 0.0001, "Grundlautstärke des Cues")
		assert_almost(players[0].unit_size, cue.unit_size, 0.0001, "Reichweite des Cues")
		assert_true(players[0].stream is AudioStreamRandomizer, "spielt eine zufällige Variante")


func test_play_at_extra_db_is_added() -> void:
	service.play_at(&"world/tree_fall", Vector3(3, 0, 3), -5.0)
	var players := _playing_3d(&"world/tree_fall")
	assert_eq(players.size(), 1, "spielt")
	if players.size() == 1:
		assert_almost(players[0].volume_db, _cue(&"world/tree_fall").volume_db - 5.0, 0.0001, "extra_db zur Lautstärke addiert")
		assert_eq(players[0].bus, AudioBuses.AMBIENCE, "umfallender Baum auf dem Umgebungs-Bus")


func test_play_at_unknown_id_is_ignored() -> void:
	for id: StringName in [&"gibt/es/nicht", &"", &"weapons", &"weapons/kar98k", &"WEAPONS/KAR98K/NEAR", &"../audio/flyby"]:
		service.play_at(id, Vector3(1, 0, 1))
		service.play_ui(id)
		service.play_layered(id, id, Vector3(1, 0, 1))
	assert_eq(_active_total(), 0, "unbekannte Kennungen spielen nichts und stürzen nicht ab")
	assert_eq(service._delayed.size(), 0, "nichts eingereiht")


func test_play_at_extreme_positions_do_not_crash() -> void:
	service.set_propagation(InstantPropagation.new())
	service.play_at(&"impacts/stone", Vector3(1e6, -1e6, 1e6))
	service.play_at(&"impacts/earth", Vector3.ZERO)
	assert_eq(_playing_3d(&"impacts/stone").size(), 1, "sehr weit entfernter Klang wird angenommen")
	assert_eq(_playing_3d(&"impacts/earth").size(), 1, "Klang genau am Ohr")


func test_play_at_with_non_positional_cue_plays_2d() -> void:
	service.play_at(&"ui/click", Vector3(500, 0, 500))
	assert_eq(_playing_2d(&"ui/click").size(), 1, "Oberflächenklang spielt ohne Position")
	assert_eq(pool.get_active_3d_count(), 0, "kein 3D-Abspieler belegt")
	assert_eq(service._delayed.size(), 0, "ohne Schalllaufzeit")


# ================================================================ play_ui

func test_play_ui_plays_on_ui_bus_without_position() -> void:
	service.play_ui(&"ui/click")
	var players := _playing_2d(&"ui/click")
	assert_eq(players.size(), 1, "ein 2D-Abspieler spielt den Klick")
	if players.size() == 1:
		assert_eq(players[0].bus, AudioBuses.UI, "auf dem Bus Oberflaeche")
		assert_almost(players[0].volume_db, _cue(&"ui/click").volume_db, 0.0001, "Grundlautstärke")
	assert_eq(pool.get_active_3d_count(), 0, "kein 3D-Abspieler belegt")


# ================================================================ Schalllaufzeit

func test_near_sound_plays_immediately() -> void:
	service.play_at(&"impacts/ground", Vector3(0, 0, -20))
	assert_eq(_playing_3d(&"impacts/ground").size(), 1, "20 m: unter der Schwelle von 25 m, sofort")
	assert_eq(service._delayed.size(), 0, "nichts eingereiht")


func test_distant_sound_is_delayed_by_speed_of_sound() -> void:
	var position := Vector3(0, 0, -240)
	service.play_at(&"world/tree_fall", position)
	assert_eq(_playing_3d(&"world/tree_fall").size(), 0, "240 m: noch nicht zu hören")
	assert_eq(service._delayed.size(), 1, "wartet auf die Schalllaufzeit")
	if service._delayed.size() == 1:
		var entry: DelayedSoundQueue.Entry = service._delayed._entries[0]
		var wait := entry.due_msec - Time.get_ticks_msec()
		assert_between(float(wait), 600.0, 701.0, "240 m / 343 m/s = 700 ms Laufzeit")
	await _wait_real(150)
	assert_eq(_playing_3d(&"world/tree_fall").size(), 0, "nach 150 ms immer noch nicht zu hören")
	await _wait_real(650)
	var players := _playing_3d(&"world/tree_fall")
	assert_eq(players.size(), 1, "nach 800 ms ist der Schall angekommen")
	assert_eq(service._delayed.size(), 0, "Schlange geleert")
	if players.size() == 1:
		assert_almost(players[0].global_position, position, 0.001, "am Entstehungsort")


func test_delay_depends_on_distance_to_the_ear() -> void:
	rig.global_position = Vector3(0, 0, -100)
	service.play_at(&"world/tree_fall", Vector3(0, 0, -120))
	assert_eq(_playing_3d(&"world/tree_fall").size(), 1, "Ohr 20 m neben der Quelle: sofort")
	_reset()
	rig.global_position = Vector3(0, 0, 300)
	service.play_at(&"world/tree_fall", Vector3(0, 0, -120))
	assert_eq(_playing_3d(&"world/tree_fall").size(), 0, "Ohr 420 m entfernt: verzögert")
	assert_eq(service._delayed.size(), 1, "eingereiht")
	assert_almost(service.get_listener_position(), Vector3(0, 0, 300), 0.001, "get_listener_position liefert das Ohr")


func test_instant_propagation_removes_delay() -> void:
	service.set_propagation(InstantPropagation.new())
	service.play_at(&"world/tree_fall", Vector3(0, 0, -400))
	assert_eq(_playing_3d(&"world/tree_fall").size(), 1, "ohne Laufzeit sofort zu hören")
	assert_eq(service._delayed.size(), 0, "nichts eingereiht")


func test_set_propagation_null_keeps_current() -> void:
	var instant := InstantPropagation.new()
	service.set_propagation(instant)
	service.set_propagation(null)
	assert_eq(service._propagation, instant, "null wird ignoriert")


func test_default_propagation_is_acoustic() -> void:
	assert_true(_saved_propagation is AcousticPropagation, "Standard: realistische Schallausbreitung")


# ================================================================ play_layered (near/far)

func test_layered_close_shot_plays_only_near_layer() -> void:
	service.play_layered(&"weapons/kar98k/near", &"weapons/kar98k/far", Vector3(0, 1, -15))
	var near := _playing_3d(&"weapons/kar98k/near")
	assert_eq(near.size(), 1, "15 m: nahe Schicht")
	assert_eq(_playing_3d(&"weapons/kar98k/far").size(), 0, "15 m: keine ferne Schicht")
	if near.size() == 1:
		assert_almost(near[0].volume_db, _cue(&"weapons/kar98k/near").volume_db, 0.001, "nahe Schicht in voller Lautstärke")
		assert_eq(near[0].bus, AudioBuses.WEAPONS, "Waffen-Bus")
		assert_almost(near[0].global_position, Vector3(0, 1, -15), 0.001, "an der Mündung")


func test_layered_distant_shot_plays_only_far_layer() -> void:
	service.set_propagation(NoDelayAcoustic.new())
	service.play_layered(&"weapons/mg34/near", &"weapons/mg34/far", Vector3(0, 1, -350))
	var far := _playing_3d(&"weapons/mg34/far")
	assert_eq(far.size(), 1, "350 m: ferne Schicht")
	assert_eq(_playing_3d(&"weapons/mg34/near").size(), 0, "350 m: keine nahe Schicht")
	if far.size() == 1:
		assert_almost(far[0].volume_db, _cue(&"weapons/mg34/far").volume_db, 0.001, "ferne Schicht in voller Lautstärke")
		assert_eq(far[0].bus, AudioBuses.WEAPONS, "Waffen-Bus")


func test_layered_medium_distance_blends_both_layers() -> void:
	var propagation := NoDelayAcoustic.new()
	service.set_propagation(propagation)
	service.play_layered(&"weapons/mosin/near", &"weapons/mosin/far", Vector3(0, 0, -130))
	var near := _playing_3d(&"weapons/mosin/near")
	var far := _playing_3d(&"weapons/mosin/far")
	assert_eq(near.size(), 1, "130 m: nahe Schicht")
	assert_eq(far.size(), 1, "130 m: ferne Schicht")
	if near.size() == 1 and far.size() == 1:
		assert_almost(near[0].volume_db, _cue(&"weapons/mosin/near").volume_db + propagation.get_near_gain_db(130.0), 0.001, "nahe Schicht um den Überblend-Anteil leiser")
		assert_almost(far[0].volume_db, _cue(&"weapons/mosin/far").volume_db + propagation.get_far_gain_db(130.0), 0.001, "ferne Schicht um den Überblend-Anteil leiser")
		assert_almost(near[0].global_position, far[0].global_position, 0.001, "beide Schichten am selben Ort")


func test_layered_distant_shot_arrives_late() -> void:
	service.play_layered(&"weapons/kar98k/near", &"weapons/kar98k/far", Vector3(0, 0, -343))
	assert_eq(_active_total(), 0, "343 m: nach 0 s noch nichts zu hören")
	assert_eq(service._delayed.size(), 1, "nur die ferne Schicht ist eingereiht")
	if service._delayed.size() == 1:
		var entry: DelayedSoundQueue.Entry = service._delayed._entries[0]
		assert_eq(entry.cue, _cue(&"weapons/kar98k/far"), "ferne Schicht wartet")
		assert_between(float(entry.due_msec - Time.get_ticks_msec()), 850.0, 1001.0, "343 m = 1 s Laufzeit")


func test_layered_with_missing_far_layer_still_plays_near() -> void:
	service.set_propagation(NoDelayAcoustic.new())
	service.play_layered(&"weapons/mp40/near", &"weapons/gibt_es_nicht/far", Vector3(0, 0, -130))
	assert_eq(_playing_3d(&"weapons/mp40/near").size(), 1, "nahe Schicht spielt, auch wenn die ferne fehlt")
	assert_eq(_active_total(), 1, "sonst nichts")


func test_layered_instant_propagation_never_plays_far_layer() -> void:
	service.set_propagation(InstantPropagation.new())
	service.play_layered(&"weapons/dp28/near", &"weapons/dp28/far", Vector3(0, 0, -600))
	assert_eq(_playing_3d(&"weapons/dp28/near").size(), 1, "nahe Schicht immer")
	assert_eq(_playing_3d(&"weapons/dp28/far").size(), 0, "ferne Schicht nie")


# ================================================================ Mindestabstand und Stimmenbegrenzung

func test_min_interval_suppresses_rapid_repeats() -> void:
	var cue := _cue(&"voices/de/move")
	assert_true(cue.min_interval >= 0.5, "Stimmen haben einen Mindestabstand (%.2f s)" % cue.min_interval)
	service.play_at(&"voices/de/move", Vector3(2, 0, 2))
	service.play_at(&"voices/de/move", Vector3(3, 0, 3))
	service.play_at(&"voices/de/move", Vector3(4, 0, 4))
	var players := _playing_3d(&"voices/de/move")
	assert_eq(players.size(), 1, "derselbe Ruf spielt innerhalb des Mindestabstands nur einmal")
	if players.size() == 1:
		assert_almost(players[0].global_position, Vector3(2, 0, 2), 0.001, "der erste Ruf gewinnt")
		assert_eq(players[0].bus, AudioBuses.VOICES, "Stimmen-Bus")


func test_min_interval_is_per_sound_id() -> void:
	service.play_at(&"voices/de/move", Vector3(2, 0, 2))
	service.play_at(&"voices/ru/move", Vector3(2, 0, 2))
	service.play_at(&"voices/de/attack", Vector3(2, 0, 2))
	assert_eq(_playing_3d(&"voices/de/move").size(), 1, "deutscher Ruf")
	assert_eq(_playing_3d(&"voices/ru/move").size(), 1, "sowjetischer Ruf wird nicht vom deutschen gesperrt")
	assert_eq(_playing_3d(&"voices/de/attack").size(), 1, "anderer Ruf wird nicht gesperrt")


func test_min_interval_expires() -> void:
	var cue := _cue(&"voices/de/stance")
	service.play_at(&"voices/de/stance", Vector3(2, 0, 2))
	await _wait_real(int(cue.min_interval * 1000.0) + 60)
	pool.release_all()
	service.play_at(&"voices/de/stance", Vector3(5, 0, 5))
	var players := _playing_3d(&"voices/de/stance")
	assert_eq(players.size(), 1, "nach Ablauf des Mindestabstands spielt der Ruf wieder")
	if players.size() == 1:
		assert_almost(players[0].global_position, Vector3(5, 0, 5), 0.001, "der neue Ruf")


func test_shots_have_no_min_interval() -> void:
	for i in 5:
		service.play_layered(&"weapons/mg34/near", &"weapons/mg34/far", Vector3(i, 0, -10))
	assert_eq(_playing_3d(&"weapons/mg34/near").size(), 5, "ein MG-Feuerstoß: jeder Schuss ist zu hören")


func test_never_more_than_48_voices() -> void:
	for i in 80:
		service.play_layered(&"weapons/ppsh41/near", &"weapons/ppsh41/far", Vector3(i % 10, 0, -10))
	assert_eq(pool.get_active_3d_count(), 48, "höchstens 48 gleichzeitige Klänge in der Welt")
	service.play_at(&"foley/footstep", Vector3(1, 0, 1))
	assert_eq(_playing_3d(&"foley/footstep").size(), 0, "Schritt verdrängt keinen Schuss")
	assert_eq(pool.get_active_3d_count(), 48, "weiterhin 48")
	service.play_ui(&"ui/click")
	assert_eq(_playing_2d(&"ui/click").size(), 1, "Oberfläche bleibt trotz voller Welt-Stimmen hörbar")


func test_shot_displaces_footsteps_when_pool_is_full() -> void:
	var step := _cue(&"foley/footstep")
	for i in 48:
		pool.play_3d(step, Vector3(i, 0, 0))
	assert_eq(pool.get_active_3d_count(), 48, "Pool voller Schritte")
	service.play_layered(&"weapons/kar98k/near", &"weapons/kar98k/far", Vector3(0, 0, -5))
	assert_eq(_playing_3d(&"weapons/kar98k/near").size(), 1, "der Schuss verdrängt einen Schritt")
	assert_eq(pool.get_active_3d_count(), 48, "Grenze bleibt")


# ================================================================ Lautstärke

func test_set_bus_volume() -> void:
	service.set_bus_volume(AudioBuses.MUSIC, 0.5)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.MUSIC), 0.5, 0.0001, "Bus-Lautstärke über die Fassade gesetzt")
	service.set_bus_volume(&"GibtEsNicht", 0.5)   # nur Warnung
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.MUSIC), 0.5, 0.0001, "unbekannter Bus ändert nichts")


# ================================================================ Ende zu Ende: GameEvents → Abspieler

func test_game_event_shot_fired_reaches_the_pool() -> void:
	GameEvents.shot_fired.emit(&"kar98k", Vector3(4, 1.4, -6), Vector3.FORWARD, Faction.Id.GERMAN)
	var players := _playing_3d(&"weapons/kar98k/near")
	assert_eq(players.size(), 1, "Schuss-Signal startet den nahen Schussklang")
	if players.size() == 1:
		assert_almost(players[0].global_position, Vector3(4, 1.4, -6), 0.001, "an der Mündung")
		assert_eq(players[0].bus, AudioBuses.WEAPONS, "Waffen-Bus")


func test_game_event_impact_reaches_the_pool() -> void:
	GameEvents.bullet_impact.emit(Vector3(-3, 0, 4), &"stone")
	assert_eq(_playing_3d(&"impacts/stone").size(), 1, "Einschlag-Signal startet den Einschlagklang")
	_reset()
	GameEvents.bullet_impact.emit(Vector3(-3, 0, 4), &"unbekannt")
	assert_eq(_playing_3d(&"impacts/ground").size(), 1, "unbekannte Oberfläche: Erdboden")


func test_game_event_order_reaches_the_pool_per_faction() -> void:
	GameEvents.order_issued.emit(&"attack", Faction.Id.GERMAN, Vector3(2, 0, 2))
	GameEvents.order_issued.emit(&"attack", Faction.Id.SOVIET, Vector3(-2, 0, 2))
	var german := _playing_3d(&"voices/de/attack")
	var soviet := _playing_3d(&"voices/ru/attack")
	assert_eq(german.size(), 1, "deutsche Bestätigung")
	assert_eq(soviet.size(), 1, "sowjetische Bestätigung")
	if german.size() == 1 and soviet.size() == 1:
		assert_eq(german[0].bus, AudioBuses.VOICES, "Stimmen-Bus")
		assert_ne(german[0].stream, soviet[0].stream, "verschiedene Aufnahmen je Partei")


func test_game_event_with_unknown_sound_does_not_crash() -> void:
	GameEvents.shot_fired.emit(&"stg44", Vector3(1, 1, 1), Vector3.FORWARD, Faction.Id.GERMAN)
	GameEvents.order_issued.emit(&"unbekannter_befehl", Faction.Id.SOVIET, Vector3.ZERO)
	assert_eq(_active_total(), 0, "unbekannte Waffe und unbekannter Befehl bleiben stumm, ohne Fehler")


func test_flyby_uses_real_listener_position() -> void:
	rig.global_position = Vector3(50, 1, 50)
	GameEvents.bullet_path.emit(Vector3(50, 1, -200), Vector3(53, 1, 200), &"kar98k", false)
	var players := _playing_3d(&"flyby")
	assert_eq(players.size(), 1, "Kugel fliegt am Ohr vorbei: Zischen")
	if players.size() == 1:
		assert_true(players[0].global_position.distance_to(Vector3(50, 1, 50)) < 3.0, "nahe am Ohr")
	_reset()
	rig.global_position = Vector3(-150, 1, 50)
	GameEvents.bullet_path.emit(Vector3(50, 1, -200), Vector3(53, 1, 200), &"kar98k", false)
	assert_eq(_playing_3d(&"flyby").size(), 0, "Ohr 200 m neben der Flugbahn: kein Zischen")


# ================================================================ ListenerRig

## Baut ein eigenes Ohr mit Kamera in einem getrennten Viewport.
func _rig_with_camera(camera_position: Vector3, look_target: Vector3) -> ListenerRig:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	add_child(viewport)
	_nodes.append(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.global_position = camera_position
	if not camera_position.is_equal_approx(look_target):
		camera.look_at(look_target, Vector3.UP if absf((look_target - camera_position).normalized().y) < 0.99 else Vector3.FORWARD)
	camera.make_current()
	var own := ListenerRig.new()
	viewport.add_child(own)
	return own


func test_listener_sits_between_camera_and_ground_point() -> void:
	var own := _rig_with_camera(Vector3(0, 60, 60), Vector3.ZERO)
	own._process(0.016)
	assert_almost(own.ground_weight, 0.8, 0.0001, "Standard: 80 % des Wegs zum Boden")
	assert_almost(own.get_hearing_position(), Vector3(0, 12, 12), 0.01, "80 % des Wegs von der Kamera zum Blickpunkt am Boden")
	assert_true(own.get_hearing_position().y < 60.0 * 0.5, "deutlich näher am Boden als die Kamera")


func test_listener_weight_limits() -> void:
	var own := _rig_with_camera(Vector3(10, 40, 30), Vector3(10, 0, 0))
	own.ground_weight = 0.0
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(10, 40, 30), 0.01, "Gewicht 0: an der Kamera")
	own.ground_weight = 1.0
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(10, 0, 0), 0.01, "Gewicht 1: am Blickpunkt auf dem Boden")


func test_listener_ground_height() -> void:
	var own := _rig_with_camera(Vector3(0, 50, 50), Vector3.ZERO)
	own.ground_height = 10.0
	own.ground_weight = 1.0
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(0, 10, 10), 0.01, "Blickstrahl trifft die Ebene y = 10")


func test_listener_faces_camera_direction_horizontally() -> void:
	var own := _rig_with_camera(Vector3(40, 30, 0), Vector3.ZERO)
	own._process(0.016)
	var forward := -own.global_basis.z
	assert_almost(forward, Vector3(-1, 0, 0), 0.01, "Ohr blickt waagerecht in Kamerarichtung (links/rechts stimmt)")
	assert_almost(own.global_basis.y, Vector3.UP, 0.01, "Ohr steht aufrecht")


func test_listener_with_horizontal_camera_stays_at_camera() -> void:
	var own := _rig_with_camera(Vector3(5, 2, 5), Vector3(5, 2, -100))
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(5, 2, 5), 0.01, "waagerechter Blick trifft den Boden nicht: Ohr an der Kamera")
	assert_finite(own.get_hearing_position(), "Ohr-Position endlich")


func test_listener_with_camera_looking_up_stays_at_camera() -> void:
	var own := _rig_with_camera(Vector3(0, 5, 0), Vector3(0, 50, -20))
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(0, 5, 0), 0.01, "Blick nach oben: Ohr an der Kamera, nicht hinter ihr")


func test_listener_without_camera_keeps_position() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	add_child(viewport)
	_nodes.append(viewport)
	var own := ListenerRig.new()
	viewport.add_child(own)
	own.global_position = Vector3(7, 8, 9)
	own._process(0.016)
	assert_almost(own.get_hearing_position(), Vector3(7, 8, 9), 0.001, "ohne Kamera bleibt das Ohr, wo es ist (kein Fehler)")


# ================================================================ AmbiencePlayer

func test_ambience_player_starts_and_stops() -> void:
	var ambience := AmbiencePlayer.new()
	add_child(ambience)
	_nodes.append(ambience)
	var cue := SoundCue.new()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(16000)
	wav.data = data
	cue.stream = wav
	cue.bus = AudioBuses.AMBIENCE
	cue.volume_db = SoundCuePresets.AMBIENCE_VOLUME_DB
	cue.positional = false
	ambience.start(cue, 0.5)
	assert_true(ambience.playing, "Teppich spielt")
	assert_eq(ambience.stream, wav, "Klang des Cues")
	assert_eq(ambience.bus, AudioBuses.AMBIENCE, "Umgebungs-Bus")
	assert_true(ambience.volume_db <= -59.0, "beginnt praktisch stumm (Einblendung)")
	assert_true(ambience.finished.is_connected(ambience.play), "startet nach jedem Durchlauf neu (Endlos-Teppich)")
	ambience.start(null)
	assert_false(ambience.playing, "null stoppt den Teppich")


# ================================================================ AudioTestBench (F9 / F10)

func _bench(spy: SpyService) -> AudioTestBench:
	var bench := AudioTestBench.new()
	bench.setup(spy)
	add_child(bench)
	_nodes.append(bench)
	_nodes.append(spy)
	return bench


func _key(keycode: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	event.echo = echo
	return event


func test_bench_f9_cycles_weapons_and_distances() -> void:
	var spy := SpyService.new()
	spy.ear = Vector3(10, 3, 20)
	var bench := _bench(spy)
	for i in 19:
		bench._unhandled_input(_key(KEY_F9))
	assert_eq(spy.calls.size(), 19, "ein Probeschuss je Tastendruck")
	var weapons: Array[String] = ["kar98k", "mosin", "mp40", "ppsh41", "mg34", "dp28"]
	var distances: Array[float] = [15.0, 120.0, 350.0]
	for i in mini(spy.calls.size(), 18):
		var c := spy.calls[i]
		@warning_ignore("integer_division")
		var weapon := weapons[i / 3]
		assert_eq(c["kind"], "layered", "Schuss %d mit naher und ferner Schicht" % i)
		assert_eq(c["id"], StringName("weapons/%s/near" % weapon), "Schuss %d: %s" % [i, weapon])
		assert_eq(c["far"], StringName("weapons/%s/far" % weapon), "Schuss %d: ferne Schicht" % i)
		var position: Vector3 = c["position"]
		assert_almost(Vector2(position.x - 10.0, position.z - 20.0).length(), distances[i % 3], 0.01, "Schuss %d in %d m Entfernung vom Ohr" % [i, int(distances[i % 3])])
		assert_almost(position.y, 0.0, 0.001, "Schuss %d auf Bodenhöhe" % i)
		assert_true(AudioService.has_sound(c["id"]) and AudioService.has_sound(c["far"]), "Schuss %d: Klänge existieren" % i)
	if spy.calls.size() == 19:
		assert_eq(spy.calls[18]["id"], &"weapons/kar98k/near", "nach allen Waffen beginnt die Reihe von vorn")
	for weapon in weapons:
		assert_true(Weapons.has_weapon(StringName(weapon)), "Prüfbank-Waffe '%s' gibt es im Spiel" % weapon)


func test_bench_f10_cycles_other_sounds() -> void:
	var spy := SpyService.new()
	spy.ids = [&"ambience/wind", &"flyby", &"impacts/wood", &"voices/de/move", &"weapons/kar98k/far", &"weapons/kar98k/near"]
	var bench := _bench(spy)
	for i in 4:
		bench._unhandled_input(_key(KEY_F10))
	var played: Array[StringName] = []
	for c in spy.calls:
		played.append(c["id"])
		assert_eq(c["kind"], "at", "übrige Klänge über play_at")
		assert_almost((c["position"] as Vector3).length(), AudioTestBench.OTHER_DISTANCE, 0.01, "in 12 m Entfernung")
	assert_eq(played, [&"flyby", &"impacts/wood", &"voices/de/move", &"flyby"] as Array[StringName], "alles außer Waffen und Umgebungsteppich, reihum")


func test_bench_ignores_other_keys_releases_and_echo() -> void:
	var spy := SpyService.new()
	spy.ids = [&"flyby"]
	var bench := _bench(spy)
	bench._unhandled_input(_key(KEY_F8))
	bench._unhandled_input(_key(KEY_F9, false))
	bench._unhandled_input(_key(KEY_F10, true, true))
	var motion := InputEventMouseMotion.new()
	bench._unhandled_input(motion)
	assert_eq(spy.calls.size(), 0, "nur ein neuer Druck auf F9 oder F10 löst etwas aus")


func test_bench_without_sounds_does_not_crash() -> void:
	var spy := SpyService.new()
	var bench := _bench(spy)
	bench._unhandled_input(_key(KEY_F10))
	assert_eq(spy.calls.size(), 0, "ohne Klänge passiert nichts")


func test_bench_keys_are_not_bound_to_game_actions() -> void:
	# HANDOFF: "F9/F10 gehören Audio" (nicht anderweitig belegen).
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			var key := event as InputEventKey
			if key:
				assert_false(key.physical_keycode in [KEY_F9, KEY_F10] or key.keycode in [KEY_F9, KEY_F10], "Aktion '%s' belegt weder F9 noch F10" % action)
