extends "res://tests/framework/integration_case.gd"
## Block F: Audio-Logik mit echten Soldaten (Schritte, Stimmen) und Verträge
## (Klang-Kennungen, Lizenzliste, Testwerkzeug nur im Debug-Build).

## Fassade, die Aufrufe mitschreibt statt zu spielen.
class FakeService extends AudioFacade:
	var calls: Array = []
	var ear: Vector3 = Vector3.ZERO

	func play_at(id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append([id, position])

	func play_layered(near_id: StringName, _far_id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append([near_id, position])

	func play_ui(id: StringName) -> void:
		calls.append([id, null])

	func stop_combat_sounds() -> void:
		calls.append([&"<stop>", null])

	func has_sound(_id: StringName) -> bool:
		return true

	func get_sound_ids() -> Array[StringName]:
		return [&"flyby", &"weapons/kar98k/near", &"world/tree_fall"]

	func get_listener_position() -> Vector3:
		return ear


const AUDIO_ROOT: String = "res://assets/audio"

var _service: FakeService
var _monitor: FootstepMonitor


func before_each() -> void:
	await super.before_each()
	_service = FakeService.new()
	_monitor = FootstepMonitor.new()
	_monitor.setup(_service)


func after_each() -> void:
	_monitor.free()
	_service.free()
	await super.after_each()


func _ids() -> Array:
	return _service.calls.map(func(c: Array) -> StringName: return c[0])


## Alle Audiodateien unter [param folder], relativ zu assets/audio.
func _audio_files(folder: String, rel: String = "") -> PackedStringArray:
	var result := PackedStringArray()
	for entry in ResourceLoader.list_directory(folder):
		if entry.ends_with("/"):
			var sub := entry.trim_suffix("/")
			result.append_array(_audio_files(folder.path_join(sub), sub if rel.is_empty() else rel.path_join(sub)))
		elif entry.get_extension().to_lower() in SoundLibraryBuilder.AUDIO_EXTENSIONS:
			result.append(entry if rel.is_empty() else rel.path_join(entry))
	return result


## Wandelt ein Muster der Lizenzliste (mit * und **) in einen regulären Ausdruck.
func _glob_to_regex(pattern: String) -> RegEx:
	var out := ""
	var i := 0
	while i < pattern.length():
		var c := pattern[i]
		if c == "*":
			if i + 1 < pattern.length() and pattern[i + 1] == "*":
				out += ".*"
				i += 1
				if i + 1 < pattern.length() and pattern[i + 1] == "/":
					i += 1
			else:
				out += "[^/]*"
		elif c in ".()[]{}+?^$|\\":
			out += "\\" + c
		else:
			out += c
		i += 1
	var regex := RegEx.new()
	regex.compile("^" + out + "$")
	return regex


# --- FootstepMonitor -----------------------------------------------------------

func test_footstep_defaults() -> void:
	assert_almost(_monitor.hearing_range, 60.0, 0.001, "Hörweite 60 m")
	assert_almost(_monitor.min_speed, 0.3, 0.001, "Mindesttempo 0,3 m/s")
	assert_eq(FootstepMonitor.STEP_ID, &"foley/footstep", "Kennung Schritt")
	assert_eq(FootstepMonitor.CRAWL_ID, &"foley/crawl", "Kennung Kriechen")


func test_walking_soldier_makes_footsteps() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 20)
	s.move_to(Vector3(40, 0, 30), Vector3.FORWARD)
	await wait_seconds(0.8)
	for i in 4:
		_monitor._process(0.5)
	assert_true(_service.calls.size() >= 3, "gehender Soldat in Hörweite macht Schritte (%d)" % _service.calls.size())
	assert_eq(_ids().count(FootstepMonitor.STEP_ID), _service.calls.size(), "nur Schritt-Klänge")
	assert_almost((_service.calls[0][1] as Vector3).distance_to(s.global_position), 0.0, 0.01, "am Ort des Soldaten")


func test_step_rhythm_follows_stride() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 20)
	s.move_to(Vector3(60, 0, 30), Vector3.FORWARD)
	await wait_seconds(0.8)
	_monitor._process(0.0)  # Startwert (zufälliger Restweg) festlegen
	_service.calls.clear()
	var frames := 180
	for i in frames:
		await wait_frames(1)
		_monitor._process(1.0 / 60.0)
	var expected := 3.0 * (frames / 60.0) / FootstepMonitor.STRIDE[Stance.Id.STAND]
	assert_between(float(_service.calls.size()), expected - 2.0, expected + 2.0, "3 m/s bei 0,75 m Schrittlänge ≈ 4 Schritte je Sekunde")


func test_standing_soldier_is_silent() -> void:
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 20)
	await wait_frames(5)
	for i in 10:
		_monitor._process(0.5)
	assert_eq(_service.calls.size(), 0, "unter dem Mindesttempo kein Schritt")


func test_soldier_out_of_hearing_range_is_silent() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 150)
	s.move_to(Vector3(40, 0, 30), Vector3.FORWARD)
	await wait_seconds(0.8)
	for i in 6:
		_monitor._process(0.5)
	assert_eq(_service.calls.size(), 0, "außerhalb der Hörweite (60 m) kein Schritt")
	_service.ear = s.global_position + Vector3(0, 0, 59)
	for i in 3:
		_monitor._process(0.5)
	assert_true(_service.calls.size() > 0, "knapp innerhalb der Hörweite hörbar")


func test_prone_soldier_crawls() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 20)
	await set_stance(s, Stance.Id.PRONE)
	s.move_to(Vector3(40, 0, 30), Vector3.FORWARD)
	await wait_seconds(1.0)
	assert_eq(s.get_stance(), Stance.Id.PRONE, "Vorbedingung: kriecht")
	for i in 6:
		_monitor._process(1.0)
	assert_true(_service.calls.size() > 0, "Kriechen ist hörbar")
	assert_eq(_ids().count(FootstepMonitor.CRAWL_ID), _service.calls.size(), "im Liegen Kriechen statt Schritt")


func test_fallen_soldier_is_forgotten() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	_service.ear = Vector3(0, 0, 20)
	_monitor._process(0.1)
	assert_true(_monitor._walked.has(s.get_instance_id()), "Vorbedingung: Soldat wird verfolgt")
	kill(s)
	_monitor._process(0.1)
	assert_false(_monitor._walked.has(s.get_instance_id()), "Gefallene werden vergessen")
	assert_eq(_service.calls.size(), 0, "kein Klang")


func test_monitor_without_service_is_safe() -> void:
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	var monitor := FootstepMonitor.new()
	monitor._process(0.5)
	monitor.free()
	assert_true(true, "ohne Fassade kein Fehler")


# --- Stimmen ---------------------------------------------------------------------

func test_hit_and_suppressed_voices_use_faction_language() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	var german := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	var soviet := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -30))
	mapper._on_soldier_hit(german, german.global_position)
	mapper._on_soldier_hit(soviet, soviet.global_position)
	mapper._on_soldier_suppressed(german, german.global_position)
	mapper._on_soldier_suppressed(soviet, soviet.global_position)
	assert_eq(_ids(), [&"voices/de/hit", &"voices/ru/hit", &"voices/de/suppressed", &"voices/ru/suppressed"], "Sprache je Partei")


func test_order_voices() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	mapper._on_order_issued(&"move", Faction.Id.GERMAN, Vector3(1, 0, 1))
	mapper._on_order_issued(&"attack", Faction.Id.SOVIET, Vector3(2, 0, 2))
	assert_eq(_service.calls, [[&"voices/de/move", Vector3(1, 0, 1)], [&"voices/ru/attack", Vector3(2, 0, 2)]], "Befehlsart wird zur Stimme")


func test_death_cry_chance_with_fixed_seed() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 30))
	assert_almost(GameEventSoundMapper.DEATH_CRY_CHANCE, 0.6, 0.001, "Todesschrei-Chance 60 %")
	seed(20261219)
	var expected := 0
	for i in 500:
		if randf() < GameEventSoundMapper.DEATH_CRY_CHANCE:
			expected += 1
	seed(20261219)
	for i in 500:
		mapper._on_soldier_died(s, s.global_position)
	randomize()
	assert_eq(_service.calls.size(), expected, "gleicher Seed, gleiche Zahl an Schreien")
	assert_between(_service.calls.size() / 500.0, 0.53, 0.67, "rund 60 %")
	assert_eq(_ids().count(&"voices/ru/death"), _service.calls.size(), "Todesschrei in der Sprache der Partei")


func test_tree_and_fence_sounds() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	var tree := sandbox.add_destructible(&"trees", Vector3(5, 0, 5))
	var fence := sandbox.add_destructible(&"fences", Vector3(8, 0, 5), Vector3(2, 1, 0.2))
	fence.scene_file_path = "res://scenes/environment/Fence_01.tscn"
	mapper._on_tree_or_fence_fallen(tree)
	mapper._on_tree_or_fence_fallen(fence)
	assert_eq(_ids(), [&"world/tree_fall", &"world/fence_break"], "Baum fällt, Zaun bricht")
	fence.scene_file_path = ""


func test_real_events_reach_the_mapper() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 8)
	await wait_frames(2)
	var invoker := CommandInvoker.new()
	invoker.execute(MoveCommand.new(Vector3(0, 0, 40), Vector3.FORWARD, false, true), squad.as_order_receiver())
	invoker.execute(StopCommand.new(), squad.as_order_receiver())
	invoker.execute(RejoinCommand.new(), squad.as_order_receiver())
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		GameEvents.disconnect(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name]))
	assert_eq(_ids(), [&"voices/de/run", &"voices/de/stop", &"voices/de/rejoin"], "Rennen, Halt und Eingliedern erreichen den Ton")


# --- Verträge ----------------------------------------------------------------------

func test_contract_weapon_sounds_exist() -> void:
	for weapon in AudioTestBench.WEAPONS:
		for layer in ["near", "far"]:
			var id := StringName("weapons/%s/%s" % [weapon, layer])
			assert_true(AudioService.has_sound(id), "Klang vorhanden: %s" % id)
			assert_true(DirAccess.dir_exists_absolute(AUDIO_ROOT.path_join(id)), "Ordner vorhanden: %s" % id)
	assert_eq(AudioTestBench.WEAPONS.size(), 6, "sechs Waffen")


func test_contract_impact_sounds_exist() -> void:
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.METAL, Surface.WATER, Surface.FLESH]:
		assert_true(AudioService.has_sound(StringName("impacts/%s" % surface)), "Einschlag vorhanden: %s" % surface)
	assert_true(AudioService.has_sound(StringName("impacts/%s" % GameEventSoundMapper.FALLBACK_SURFACE)), "Ersatz-Oberfläche vorhanden")


func test_contract_misc_sounds_exist() -> void:
	for id: StringName in [GameEventSoundMapper.FLYBY_ID, FootstepMonitor.STEP_ID, FootstepMonitor.CRAWL_ID,
			&"world/tree_fall", &"world/fence_break"]:
		assert_true(AudioService.has_sound(id), "Klang vorhanden: %s" % id)


func test_contract_voice_sounds_exist_for_events() -> void:
	for lang in ["de", "ru"]:
		for kind in ["hit", "death", "suppressed"]:
			assert_true(AudioService.has_sound(StringName("voices/%s/%s" % [lang, kind])), "Stimme vorhanden: voices/%s/%s" % [lang, kind])


func test_contract_voice_sounds_exist_for_every_order_kind() -> void:
	var commands: Array[UnitCommand] = [
		MoveCommand.new(Vector3.ZERO), MoveCommand.new(Vector3.ZERO, Vector3.ZERO, true, true),
		AttackCommand.new(null), StanceCommand.new(Stance.Id.PRONE), FireModeCommand.new(true),
		FireModeCommand.new(false), StopCommand.new(), RejoinCommand.new(),
	]
	for command in commands:
		for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
			var id := StringName("voices/%s/%s" % [GameEventSoundMapper.language_of(faction), command.get_order_kind()])
			assert_true(AudioService.has_sound(id), "Stimme für Befehlsart vorhanden: %s" % id)


func test_contract_every_audio_file_is_licensed() -> void:
	var text := FileAccess.get_file_as_string(AUDIO_ROOT.path_join("LIZENZEN.md"))
	assert_false(text.is_empty(), "LIZENZEN.md ist lesbar")
	var patterns: Array[RegEx] = []
	var tick := RegEx.new()
	tick.compile("`([^`]+)`")
	for line in text.split("\n"):
		if not line.begins_with("|") or line.begins_with("|---") or line.begins_with("| Ordner"):
			continue
		var first_cell := line.split("|")[1]
		for m in tick.search_all(first_cell):
			patterns.append(_glob_to_regex(m.get_string(1)))
	assert_true(patterns.size() > 0, "die Lizenzliste hat Einträge")
	var files := _audio_files(AUDIO_ROOT)
	assert_true(files.size() > 0, "es gibt Audiodateien")
	var missing := PackedStringArray()
	for file in files:
		var covered := false
		for pattern in patterns:
			if pattern.search(file):
				covered = true
				break
		if not covered:
			missing.append(file)
	assert_eq(missing.size(), 0, "ohne Lizenzeintrag: %s" % ", ".join(missing.slice(0, 10)))


func test_contract_every_sound_folder_is_used_or_known() -> void:
	# Umgekehrte Richtung: geladene Kennungen folgen dem bekannten Schema.
	# Runde 5: "explosions/" (Handgranaten, 20.12.) ergänzt; 21.12.: "radio/" (Funk zur Verstärkung).
	var prefixes := ["weapons/", "impacts/", "explosions/", "voices/de/", "voices/ru/", "radio/de/", "radio/ru/", "foley/", "world/", "ui/", "flyby", "ambience", "music"]
	for id in AudioService.get_sound_ids():
		var ok := false
		for prefix: String in prefixes:
			if String(id).begins_with(prefix):
				ok = true
		assert_true(ok, "Kennung folgt dem Schema: %s" % id)


func test_audio_test_bench_only_in_debug_build() -> void:
	assert_eq(AudioService.has_node(^"AudioTestBench"), OS.is_debug_build(), "F9/F10-Werkzeug nur im Debug-Build")
	assert_true(AudioService.has_node(^"VoicePool"), "Stimmenvorrat vorhanden")
	assert_true(AudioService.has_node(^"FootstepMonitor"), "Schrittüberwachung vorhanden")


func test_audio_test_bench_keys() -> void:
	var bench := AudioTestBench.new()
	sandbox.add_child(bench)
	bench.setup(_service)
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_F9
	bench._unhandled_input(key)
	assert_eq(_service.calls.size(), 1, "F9 spielt einen Probeschuss")
	assert_true(String(_service.calls[0][0]).begins_with("weapons/"), "Probeschuss ist ein Waffenklang")
	key.physical_keycode = KEY_F10
	bench._unhandled_input(key)
	assert_eq(_service.calls.size(), 2, "F10 spielt einen übrigen Klang")
	key.physical_keycode = KEY_F11
	bench._unhandled_input(key)
	key.physical_keycode = KEY_F9
	key.echo = true
	bench._unhandled_input(key)
	key.echo = false
	key.pressed = false
	bench._unhandled_input(key)
	assert_eq(_service.calls.size(), 2, "andere Tasten, Wiederholung und Loslassen spielen nichts")
	bench.free()


# --- Runde 6: Flagge und Rundenende ------------------------------------------------------

func test_contract_flag_and_match_sounds_exist() -> void:
	for id: StringName in [&"ui/flag_gained", &"ui/flag_lost", &"ui/flag_neutral", &"ui/flag_contested",
			&"music/victory", &"music/defeat"]:
		assert_true(AudioService.has_sound(id), "Klang vorhanden: %s" % id)


func test_flag_and_match_events_from_the_player_view() -> void:
	sandbox.spawn_squad("Spieler", Faction.Id.SOVIET, Vector3(0, 0, 60), Vector3.FORWARD, 8, true)
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	GameEvents.flag_captured.emit(Faction.Id.SOVIET, Vector3.ZERO)
	GameEvents.flag_captured.emit(Faction.Id.GERMAN, Vector3.ZERO)
	GameEvents.flag_captured.emit(CapturePoint.NEUTRAL, Vector3.ZERO)
	GameEvents.flag_contested.emit(true, Vector3.ZERO)
	GameEvents.flag_contested.emit(false, Vector3.ZERO)
	GameEvents.match_ended.emit(Faction.Id.SOVIET, &"score")
	GameEvents.match_ended.emit(Faction.Id.GERMAN, &"elimination")
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		GameEvents.disconnect(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name]))
	assert_eq(_ids(), [&"ui/flag_gained", &"ui/flag_lost", &"ui/flag_neutral", &"ui/flag_contested",
		&"<stop>", &"music/victory", &"<stop>", &"music/defeat"],
		"gewonnen/verloren aus Spielersicht, Trommel nur beim Beginn, Fanfare nach Stille")


func test_real_capture_point_reaches_the_sound() -> void:
	sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8, true)
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	var point := CapturePoint.new()
	sandbox.add_child(point)
	point.set_physics_process(false)
	point.set_present(1, 0)
	point.advance(point.capture_time)
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		GameEvents.disconnect(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name]))
	point.free()
	assert_eq(_ids(), [&"ui/flag_gained"], "eingenommene Flagge klingt")


func test_draw_plays_neither_victory_nor_defeat() -> void:
	sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 8, true)
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	GameEvents.match_ended.emit(ConquestRules.NO_WINNER, &"draw")
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		GameEvents.disconnect(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name]))
	assert_has(_ids(), &"<stop>", "Gefechtsklänge enden")
	assert_not_has(_ids(), &"music/victory", "Unentschieden ist kein Sieg")
	assert_not_has(_ids(), &"music/defeat", "Unentschieden ist keine Niederlage")


# --- Verstärkung und neue Waffen (seit 21.12.2026) ------------------------------------------

## Fassade, die nur die Klänge kennt, die man ihr gibt (für die Ersatztabelle der Waffen).
class KnownSoundsService extends FakeService:
	var known: Array[StringName] = []

	func has_sound(id: StringName) -> bool:
		return known.has(id)


func test_contract_reinforcement_sounds_exist() -> void:
	for id: StringName in [&"radio/de/request", &"radio/ru/request", &"voices/de/reinforce_arrived",
			&"voices/ru/reinforce_arrived", &"ui/denied"]:
		assert_true(AudioService.has_sound(id), "Klang vorhanden: %s" % id)


func test_reinforcement_sounds_from_the_player_view() -> void:
	sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 8, true)
	var arriving := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -60), Vector3.BACK, 8)
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	GameEvents.reinforcement_requested.emit(&"assault", Faction.Id.GERMAN)
	GameEvents.reinforcement_requested.emit(&"assault", Faction.Id.SOVIET)
	GameEvents.reinforcement_denied.emit(&"elite", Faction.Id.GERMAN)
	GameEvents.reinforcement_denied.emit(&"elite", Faction.Id.SOVIET)
	GameEvents.reinforcement_arrived.emit(arriving, Vector3(1, 0, -60))
	mapper.unbind(GameEvents)
	assert_eq(_service.calls, [[&"radio/de/request", null], [&"ui/denied", null], [&"voices/ru/reinforce_arrived", Vector3(1, 0, -60)]],
		"Funk und Fehlerton nur für den Spieler, Ankunftsruf in der Sprache des Trupps am Ankunftsort")


func test_unbind_disconnects_everything() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	mapper.bind(GameEvents)
	mapper.unbind(GameEvents)
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		if GameEvents.has_signal(signal_name):
			assert_false(GameEvents.is_connected(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name])), "getrennt: %s" % signal_name)
	mapper.unbind(GameEvents)  # zweimal ist kein Fehler


func test_new_weapons_fall_back_to_similar_sounds() -> void:
	var service := KnownSoundsService.new()
	service.known = [&"weapons/kar98k/near", &"weapons/mp40/near", &"weapons/mg34/near", &"weapons/stg44/near"]
	var mapper := GameEventSoundMapper.new(service)
	assert_eq(mapper.resolve_weapon(&"stg44"), &"stg44", "eigene Klänge haben Vorrang")
	assert_eq(mapper.resolve_weapon(&"mg42"), &"mg34", "MG 42 klingt wie MG 34")
	assert_eq(mapper.resolve_weapon(&"fg42"), &"mp40", "FG 42 klingt wie MP 40")
	assert_eq(mapper.resolve_weapon(&"laser"), GameEventSoundMapper.DEFAULT_WEAPON, "unbekannt: Standardwaffe")
	mapper._on_shot_fired(&"mg42", Vector3(3, 0, 3), Vector3.FORWARD, Faction.Id.GERMAN)
	assert_eq(service.calls[-1][0], &"weapons/mg34/near", "Schuss spielt den Ersatzklang")
	service.known = []
	assert_eq(mapper.resolve_weapon(&"laser"), &"laser", "ohne Standardklang bleibt die Kennung (stumm wie früher)")
	service.free()


func test_contract_every_weapon_has_a_sound() -> void:
	var mapper := GameEventSoundMapper.new(AudioService)
	for id: StringName in Weapons._DATA:
		var sound := mapper.resolve_weapon(id)
		assert_true(AudioService.has_sound(StringName("weapons/%s/near" % sound)), "Schussklang für %s (über %s)" % [id, sound])
		assert_true(AudioService.has_sound(StringName("weapons/%s/far" % sound)), "ferner Schussklang für %s (über %s)" % [id, sound])


## Befund für Audio-Design (21.12.2026): Die Pionierbefehle (B, N) melden die
## Befehlsarten build und clear über GameEvents.order_issued; dafür gibt es
## noch keine Stimmen, der Befehl bleibt stumm. Wie bei allen anderen
## Befehlsarten soll ein Ruf kommen.
func test_contract_voice_sounds_exist_for_engineering_orders() -> void:
	for task: StringName in [Squad.TASK_BUILD, Squad.TASK_CLEAR]:
		var kind := EngineeringCommand.new(task).get_order_kind()
		for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
			var id := StringName("voices/%s/%s" % [GameEventSoundMapper.language_of(faction), kind])
			assert_true(AudioService.has_sound(id), "Stimme für Befehlsart vorhanden: %s" % id)
