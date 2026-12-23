extends "res://tests/framework/test_case.gd"
## Tageszeit der Karte (DaytimeDirector): Start, Stand und Farbe der Sonne,
## Wirkung auf Himmel, Dunst und Belichtung, Zusammenspiel mit dem Wetter,
## Wechsel mit der Debug-Taste und die Einbindung in die Karte.
## Spezifikation: HANDOFF.md, Abschnitt „Tageszeiten".

const SKY: PackedScene = preload("res://scenes/environment/sky.tscn")
const SUN: PackedScene = preload("res://scenes/environment/sun.tscn")
const WEATHER: PackedScene = preload("res://scenes/environment/weather.tscn")
const DAYTIME: PackedScene = preload("res://scenes/environment/daytime.tscn")
const DAYTIME_PATH: String = "res://scenes/environment/daytime.tscn"
const MAP_PATH: String = "res://scenes/maps/test_map.tscn"
const PREVIEWS: Array[String] = [
	"res://scenes/vehicles/tank_firing_range.tscn",
	"res://scenes/vehicles/tank_training_ground.tscn",
	"res://scenes/vehicles/tank_preview.tscn",
]
const TIMES: Array[StringName] = [&"morgen", &"mittag", &"spaeter_nachmittag", &"abend"]

var _sky: SkyDirector
var _sun: SunLight
var _daytime: DaytimeDirector
var _weather: WeatherDirector


func before_each() -> void:
	_sky = SKY.instantiate() as SkyDirector
	add_child(_sky)
	_sky.set_process(false)   # die Tests rechnen die Zeit selbst weiter
	_sun = SUN.instantiate() as SunLight
	add_child(_sun)
	_daytime = null
	_weather = null


func after_each() -> void:
	if is_instance_valid(_daytime):
		_daytime.free()
	if is_instance_valid(_weather):
		_weather.free()
	if is_instance_valid(_sun):
		_sun.free()
	if is_instance_valid(_sky):
		_sky.free()
	# Globale Shader-Parameter wieder auf die Vorgaben des Projekts.
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.STRENGTH, 0.55)
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.COVERAGE, 0.5)
	RenderingServer.global_shader_parameter_set(CloudDrift.GLOBAL, Vector2.ZERO)
	RenderingServer.global_shader_parameter_set(GroundWetness.GLOBAL, 0.0)


## Hängt die Tageszeit mit festem Zufall in die Szene und startet sie sofort.
func _start(seed_value: int = 5, start_time: StringName = &"") -> DaytimeDirector:
	_daytime = DAYTIME.instantiate() as DaytimeDirector
	_daytime.fixed_seed = seed_value
	_daytime.start_time = start_time
	add_child(_daytime)
	_daytime.set_process(false)
	_daytime.start()
	return _daytime


## Wie [method _start], aber die Sonne steht genau wie in der Ressource.
func _start_exact(start_time: StringName) -> DaytimeDirector:
	_daytime = DAYTIME.instantiate() as DaytimeDirector
	_daytime.fixed_seed = 5
	_daytime.start_time = start_time
	_daytime.variator = _no_variation()
	add_child(_daytime)
	_daytime.set_process(false)
	_daytime.start()
	return _daytime


func _no_variation() -> DaylightVariator:
	var variator := DaylightVariator.new()
	variator.azimuth_spread = 0.0
	variator.elevation_spread = 0.0
	variator.energy_spread = 0.0
	return variator


func _restart() -> void:
	after_each()
	before_each()


func _light_of(id: StringName) -> Daylight:
	return _daytime.catalog.find(id).light


func test_scene_carries_the_catalog() -> void:
	_start()
	assert_true(_daytime is DaytimeDirector, "Wurzel von daytime.tscn ist DaytimeDirector")
	assert_eq(String(_daytime.name), "Daytime", "Knotenname für den Kartengenerator")
	assert_not_null(_daytime.catalog, "Katalog der Tageszeiten")
	assert_eq(_daytime.catalog.ids(), TIMES, "die vier Tageszeiten")
	assert_eq(DaytimeDirector.find_for(self), _daytime, "über die Gruppe auffindbar")
	assert_null(DaytimeDirector.find_for(null), "ohne Knoten keine Tageszeit")
	assert_eq(SunLight.find_for(self), _sun, "die Sonne ist über ihre Gruppe auffindbar")


func test_start_shows_a_time_from_the_catalog() -> void:
	var changed := []
	_daytime = DAYTIME.instantiate() as DaytimeDirector
	_daytime.fixed_seed = 21
	_daytime.time_of_day_changed.connect(func(time: TimeOfDay) -> void: changed.append(time))
	add_child(_daytime)
	_daytime.set_process(false)
	assert_null(_daytime.get_time_of_day(), "vor dem Start keine Tageszeit")
	assert_null(_daytime.get_light(), "vor dem Start kein Licht")
	_daytime.start()
	var time := _daytime.get_time_of_day()
	assert_not_null(time, "eine Tageszeit ist gewählt")
	assert_has(TIMES, time.id, "sie stammt aus dem Katalog")
	assert_false(_daytime.is_transitioning(), "beim Start ohne Übergang")
	assert_eq(changed, [time], "der Start wird einmal gemeldet")
	assert_almost(_sun.get_elevation_degrees(), _daytime.get_light().sun_elevation, 0.01, "die Sonne steht danach")
	assert_almost(_sun.get_azimuth_degrees(), _daytime.get_light().sun_azimuth, 0.01, "auch in der Himmelsrichtung")


func test_start_happens_by_itself_once_the_scene_stands() -> void:
	_daytime = DAYTIME.instantiate() as DaytimeDirector
	_daytime.fixed_seed = 4
	add_child(_daytime)
	await wait_frames(2)
	assert_not_null(_daytime.get_time_of_day(), "ohne Aufruf von start()")
	var first := _daytime.get_time_of_day()
	var light := _daytime.get_light()
	_daytime.start()
	assert_eq(_daytime.get_time_of_day(), first, "ein zweiter Start würfelt nicht neu")
	assert_almost(_daytime.get_light().sun_azimuth, light.sun_azimuth, 0.0001, "die Sonne bleibt stehen")


func test_each_time_sets_sun_and_shadows() -> void:
	for id in TIMES:
		_start_exact(id)
		var light := _light_of(id)
		assert_eq(_daytime.get_time_of_day().id, id, "feste Tageszeit %s" % id)
		assert_almost(_sun.get_elevation_degrees(), light.sun_elevation, 0.01, "%s: Sonnenhöhe" % id)
		assert_almost(_sun.get_azimuth_degrees(), light.sun_azimuth, 0.01, "%s: Himmelsrichtung" % id)
		assert_almost(_sun.light_energy, light.sun_energy, 0.0001, "%s: Stärke" % id)
		assert_almost(_sun.shadow_opacity, light.shadow_opacity, 0.0001, "%s: Schatten" % id)
		assert_eq(_sun.light_color, light.sun_color, "%s: Farbe" % id)
		assert_true(_sun.shadow_enabled, "%s: die Sonne wirft Schatten" % id)
		assert_almost(_sun.basis.determinant(), 1.0, 0.001, "%s: die Sonne ist nicht verzerrt" % id)
		assert_almost(_sun.position, Vector3(0, 50, 0), 0.001, "%s: der Ort des Knotens bleibt" % id)
		_restart()


func test_shadows_fall_away_from_the_sun() -> void:
	_start_exact(&"morgen")
	var morning := -_sun.global_basis.z   # Richtung, in die das Licht fällt
	assert_true(morning.x < -0.5, "morgens fallen die Schatten nach Westen")
	assert_true(morning.y < 0.0, "das Licht fällt nach unten")
	_daytime.change_to(&"abend", 0.0)
	var evening := -_sun.global_basis.z
	assert_true(evening.x > 0.5, "abends fallen die Schatten nach Osten")
	assert_true(absf(evening.y) < absf(morning.y), "abends flacher, also längere Schatten")
	_daytime.change_to(&"mittag", 0.0)
	var noon := -_sun.global_basis.z
	assert_true(noon.y < -0.75, "mittags steil von oben, kurze Schatten")
	assert_true(noon.z < 0.0, "mittags nach Norden")


func test_late_afternoon_keeps_the_look_of_the_sun_scene() -> void:
	var before := _sun.basis
	var color := _sun.light_color
	var fog := _sky.environment.fog_density
	var exposure := _sky.environment.tonemap_exposure
	_start_exact(&"spaeter_nachmittag")
	assert_almost(_sun.basis.z, before.z, 0.001, "dieselbe Richtung wie in sun.tscn")
	assert_eq(_sun.light_color, color, "dieselbe Farbe")
	assert_almost(_sun.light_energy, 1.6, 0.0001, "dieselbe Stärke")
	assert_almost(_sky.environment.fog_density, fog, 0.000001, "derselbe Dunst")
	assert_almost(_sky.environment.tonemap_exposure, exposure, 0.0001, "dieselbe Belichtung")


func test_same_seed_gives_the_same_start() -> void:
	_start(77)
	var id := _daytime.get_time_of_day().id
	var light := _daytime.get_light()
	_restart()
	_start(77)
	assert_eq(_daytime.get_time_of_day().id, id, "dieselbe Tageszeit")
	assert_almost(_daytime.get_light().sun_azimuth, light.sun_azimuth, 0.0001, "dieselbe Himmelsrichtung")
	assert_almost(_daytime.get_light().sun_elevation, light.sun_elevation, 0.0001, "dieselbe Sonnenhöhe")


func test_different_starts_show_all_four_times() -> void:
	var counts := {}
	var looks := {}
	for seed_value in range(1, 41):
		_start(seed_value)
		var id := _daytime.get_time_of_day().id
		counts[id] = int(counts.get(id, 0)) + 1
		looks["%s %.3f %.3f" % [id, _daytime.get_light().sun_azimuth, _daytime.get_light().sun_elevation]] = true
		_restart()
	assert_eq(counts.size(), 4, "40 Starts zeigen alle vier Tageszeiten (%s)" % str(counts))
	for id: StringName in counts:
		assert_true(counts[id] >= 4, "%s kommt nicht nur vereinzelt vor (%d von 40)" % [id, counts[id]])
	assert_eq(looks.size(), 40, "die Sonne steht bei keinem Start genau gleich")


func test_unseeded_starts_differ() -> void:
	var looks := {}
	for i in 6:
		_start(0)
		looks["%.4f %.4f" % [_daytime.get_light().sun_azimuth, _daytime.get_light().sun_elevation]] = true
		_restart()
	assert_true(looks.size() >= 5, "ohne festen Startwert ist jeder Start anders")


func test_unknown_start_time_falls_back_to_the_dice() -> void:
	_start(9, &"mitternacht")
	assert_has(TIMES, _daytime.get_time_of_day().id, "unbekannte Kennung: es wird gewürfelt")


func test_daytime_colours_fog_fill_and_exposure() -> void:
	var mood := _sky.get_mood()
	var base_exposure := _sky.environment.tonemap_exposure
	_start_exact(&"abend")
	var light := _light_of(&"abend")
	var env := _sky.environment
	assert_almost(env.tonemap_exposure, base_exposure * light.exposure_scale, 0.0001, "abends heller belichtet")
	assert_almost(env.fog_density, mood.fog_density * light.fog_density_scale, 0.000001, "Dichte des Dunsts")
	assert_almost(env.fog_light_color.r, mood.fog_color.r * light.fog_tint.r, 0.0001, "Farbe des Dunsts")
	assert_almost(env.ambient_light_color.g, mood.fill_color.g * light.fill_tint.g, 0.0001, "Farbe des Aufhelllichts")
	var material := env.sky.sky_material as ShaderMaterial
	assert_almost(material.get_shader_parameter(&"sky_energy"), mood.sky_energy * light.sky_energy_scale, 0.0001,
			"Helligkeit des Himmels im Shader")
	assert_almost(material.get_shader_parameter(&"haze"), mood.haze * light.haze_scale, 0.0001, "Dunst im Shader")
	assert_almost(material.get_shader_parameter(&"cloud_coverage"), mood.cloud_coverage, 0.0001,
			"die Wolken gehören dem Wetter")
	assert_almost(_sky.get_mood().fog_density, mood.fog_density, 0.000001, "die Stimmung des Wetters bleibt, wie sie war")
	assert_almost(_sky.get_shown_mood().fog_density, env.fog_density, 0.000001, "gezeigt wird die gefilterte")


func test_weather_change_keeps_the_daytime() -> void:
	_start_exact(&"morgen")
	var light := _light_of(&"morgen")
	var rain := load("res://assets/environment/moods/leichter_regen.tres") as SkyMood
	_sky.set_mood(rain)
	assert_almost(_sky.environment.fog_density, rain.fog_density * light.fog_density_scale, 0.000001,
			"neues Wetter, derselbe Morgendunst")
	_sky.transition_to(load("res://assets/environment/moods/heiter.tres") as SkyMood, 10.0)
	_sky.advance(10.0)
	var clear := load("res://assets/environment/moods/heiter.tres") as SkyMood
	assert_almost(_sky.environment.fog_density, clear.fog_density * light.fog_density_scale, 0.000001,
			"auch am Ende einer Überblendung")
	assert_almost(_sun.get_elevation_degrees(), light.sun_elevation, 0.01, "die Sonne bleibt stehen")


func test_weather_and_daytime_roll_independently() -> void:
	var pairs := {}
	for seed_value in range(1, 61):
		_weather = WEATHER.instantiate() as WeatherDirector
		_weather.fixed_seed = seed_value * 7 + 1
		add_child(_weather)
		_weather.set_process(false)
		for effect in _weather.get_children():
			effect.set_process(false)
		_weather.start()
		_start(seed_value)
		pairs["%s/%s" % [_daytime.get_time_of_day().id, _weather.get_weather().id]] = true
		_restart()
	assert_true(pairs.size() >= 12, "60 Starts zeigen mindestens 12 Paare aus Tageszeit und Wetter (%d)" % pairs.size())


func test_rain_in_the_evening_keeps_both() -> void:
	_weather = WEATHER.instantiate() as WeatherDirector
	_weather.fixed_seed = 3
	_weather.start_weather = &"leichter_regen"
	add_child(_weather)
	_weather.set_process(false)
	for effect in _weather.get_children():
		effect.set_process(false)
	_weather.start()
	_start_exact(&"abend")
	assert_true((_weather.get_node("Rain") as RainEffect).is_raining(), "es regnet weiter")
	assert_true(_sky.get_shown_mood().rain > 0.0, "der Regen steht auch in der gezeigten Stimmung")
	assert_almost(_sun.get_elevation_degrees(), _light_of(&"abend").sun_elevation, 0.01, "und die Sonne steht tief")
	assert_almost(_sky.environment.tonemap_exposure, 1.15 * _light_of(&"abend").exposure_scale, 0.0001,
			"mit der Belichtung des Abends")


func test_change_to_blends_the_sun_across_the_sky() -> void:
	_start_exact(&"mittag")
	var changed := watch(_daytime.time_of_day_changed)
	assert_true(_daytime.change_to(&"abend", 10.0), "Wechsel angenommen")
	assert_eq(_daytime.get_time_of_day().id, &"abend", "gilt sofort als aktuelle Tageszeit")
	assert_eq(changed["count"], 1, "Signal")
	assert_true(_daytime.is_transitioning(), "Übergang läuft")
	assert_almost(_sun.get_elevation_degrees(), _light_of(&"mittag").sun_elevation, 0.01, "beginnt am alten Stand")
	var last := _sun.get_elevation_degrees()
	for i in 10:
		_daytime.advance(1.0)
		assert_true(_sun.get_elevation_degrees() <= last + 0.0001, "die Sonne sinkt stetig (Schritt %d)" % i)
		last = _sun.get_elevation_degrees()
	assert_false(_daytime.is_transitioning(), "Übergang fertig")
	assert_almost(last, _light_of(&"abend").sun_elevation, 0.01, "am Ende steht die Abendsonne")
	assert_almost(_sky.environment.tonemap_exposure, 1.15 * _light_of(&"abend").exposure_scale, 0.0001,
			"die Belichtung ist mitgegangen")
	assert_eq(_sun.light_color, _light_of(&"abend").sun_color, "die Farbe auch")


func test_halfway_through_a_change_everything_is_in_between() -> void:
	_start_exact(&"mittag")
	_daytime.change_to(&"abend", 10.0)
	_daytime.advance(5.0)
	var noon := _light_of(&"mittag")
	var evening := _light_of(&"abend")
	assert_almost(_sun.get_elevation_degrees(), (noon.sun_elevation + evening.sun_elevation) * 0.5, 0.01, "Sonnenhöhe")
	assert_almost(_sun.light_energy, (noon.sun_energy + evening.sun_energy) * 0.5, 0.0001, "Stärke")
	assert_almost(_sky.environment.tonemap_exposure, 1.15 * (noon.exposure_scale + evening.exposure_scale) * 0.5,
			0.0001, "Belichtung")


func test_change_to_unknown_time_is_refused() -> void:
	_start_exact(&"mittag")
	assert_false(_daytime.change_to(&"mitternacht", 1.0), "unbekannte Kennung")
	assert_eq(_daytime.get_time_of_day().id, &"mittag", "die Tageszeit bleibt")
	assert_false(_daytime.is_transitioning(), "kein Übergang")


func test_skip_to_next_walks_through_the_day() -> void:
	_start_exact(&"morgen")
	var seen: Array[StringName] = []
	for i in 4:
		_daytime.skip_to_next(0.0)
		seen.append(_daytime.get_time_of_day().id)
	assert_eq(seen, [&"mittag", &"spaeter_nachmittag", &"abend", &"morgen"] as Array[StringName],
			"Mittag, Nachmittag, Abend und wieder Morgen")


func test_debug_key_switches_to_the_next_time() -> void:
	assert_true(InputMap.has_action(DaytimeDirector.NEXT_ACTION), "Aktion next_daytime ist belegt")
	var keys := InputMap.action_get_events(DaytimeDirector.NEXT_ACTION)
	assert_true(keys.size() == 1 and (keys[0] as InputEventKey).physical_keycode == KEY_F5, "auf F5")
	for other: StringName in InputMap.get_actions():
		if other == DaytimeDirector.NEXT_ACTION or String(other).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(other):
			var key := event as InputEventKey
			assert_false(key != null and key.physical_keycode == KEY_F5, "F5 ist nicht auch %s" % other)
	_start_exact(&"mittag")
	var press := InputEventAction.new()
	press.action = DaytimeDirector.NEXT_ACTION
	press.pressed = true
	_daytime._unhandled_input(press)
	if OS.is_debug_build():
		assert_eq(_daytime.get_time_of_day().id, &"spaeter_nachmittag", "auf den Mittag folgt der späte Nachmittag")
		assert_true(_daytime.is_transitioning(), "die Sonne wandert in wenigen Sekunden")
	else:
		assert_eq(_daytime.get_time_of_day().id, &"mittag", "im Release-Build ohne Wirkung")
	assert_true(HelpPanel.HELP_TEXT.contains("F5: zur nächsten Tageszeit"), "die Hilfe nennt die Taste")


func test_without_sun_nothing_happens() -> void:
	_sun.free()
	var exposure := _sky.environment.tonemap_exposure
	_start(5)
	assert_null(_daytime.get_time_of_day(), "ohne Sonne keine Tageszeit")
	assert_false(_daytime.change_to(&"abend", 1.0), "kein Wechsel ohne Sonne")
	_daytime.skip_to_next(1.0)
	_daytime.advance(10.0)
	assert_almost(_sky.environment.tonemap_exposure, exposure, 0.0001, "der Himmel bleibt, wie er war")


func test_without_sky_the_sun_is_still_set() -> void:
	_sky.free()
	_start_exact(&"abend")
	assert_eq(_daytime.get_time_of_day().id, &"abend", "Tageszeit gilt")
	assert_almost(_sun.get_elevation_degrees(), _light_of(&"abend").sun_elevation, 0.01, "die Sonne steht tief")
	_daytime.change_to(&"mittag", 2.0)
	_daytime.advance(2.0)
	assert_almost(_sun.get_elevation_degrees(), _light_of(&"mittag").sun_elevation, 0.01, "auch ein Wechsel läuft")


func test_without_catalog_nothing_happens() -> void:
	var before := _sun.basis
	_daytime = DAYTIME.instantiate() as DaytimeDirector
	_daytime.catalog = null
	add_child(_daytime)
	_daytime.set_process(false)
	_daytime.start()
	assert_null(_daytime.get_time_of_day(), "ohne Katalog keine Tageszeit")
	assert_almost(_sun.basis.z, before.z, 0.0001, "die Sonne bleibt, wie sun.tscn sie stellt")


func test_leaving_the_scene_gives_the_sky_back() -> void:
	var fog := _sky.environment.fog_density
	var exposure := _sky.environment.tonemap_exposure
	_start_exact(&"morgen")
	assert_ne(_sky.environment.fog_density, fog, "der Morgen hat mehr Dunst")
	_daytime.free()
	assert_almost(_sky.environment.fog_density, fog, 0.000001, "ohne Tageszeit wieder der Dunst des Wetters")
	assert_almost(_sky.environment.tonemap_exposure, exposure, 0.0001, "und die Belichtung der Umgebung")


func test_map_instances_daytime_next_to_weather() -> void:
	var state := (load(MAP_PATH) as PackedScene).get_state()
	var found := false
	for i in state.get_node_count():
		if state.get_node_name(i) == &"Daytime":
			var instance := state.get_node_instance(i)
			found = instance != null and instance.resource_path == DAYTIME_PATH
	assert_true(found, "test_map.tscn instanziert daytime.tscn als Daytime")
	var exporter := FileAccess.get_file_as_string("res://tools/map_builder/exporters.py")
	if exporter != "":
		assert_true(exporter.contains('"Daytime"'), "der Kartengenerator übernimmt den Knoten Daytime")


func test_previews_keep_the_fixed_sun() -> void:
	for path in PREVIEWS:
		var state := (load(path) as PackedScene).get_state()
		for i in state.get_node_count():
			assert_ne(state.get_node_name(i), &"Daytime", "%s hat keine gewürfelte Tageszeit" % path)
