extends "res://tests/framework/test_case.gd"
## Wetter der Karte (WeatherDirector) mit seinen Effekten (RainEffect,
## GroundWetness): Startwetter, Wechsel im Lauf der Runde, Regen, nasser
## Boden und die Einbindung in die Karte. Spezifikation: HANDOFF.md,
## Abschnitt „Wetter".

const SKY: PackedScene = preload("res://scenes/environment/sky.tscn")
const WEATHER: PackedScene = preload("res://scenes/environment/weather.tscn")
const MAP_PATH: String = "res://scenes/maps/test_map.tscn"

var _sky: SkyDirector
var _weather: WeatherDirector


func before_each() -> void:
	_sky = SKY.instantiate() as SkyDirector
	add_child(_sky)
	_sky.set_process(false)   # die Tests rechnen die Zeit selbst weiter
	_weather = null


func after_each() -> void:
	if is_instance_valid(_weather):
		_weather.free()
	if is_instance_valid(_sky):
		_sky.free()
	# Globale Shader-Parameter wieder auf die Vorgaben des Projekts.
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.STRENGTH, 0.55)
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.COVERAGE, 0.5)
	RenderingServer.global_shader_parameter_set(CloudDrift.GLOBAL, Vector2.ZERO)
	RenderingServer.global_shader_parameter_set(GroundWetness.GLOBAL, 0.0)


## Hängt das Wetter mit festem Zufall in die Szene und startet es sofort.
func _start(seed_value: int = 5, start_weather: StringName = &"") -> WeatherDirector:
	_weather = WEATHER.instantiate() as WeatherDirector
	_weather.fixed_seed = seed_value
	_weather.start_weather = start_weather
	add_child(_weather)
	_weather.set_process(false)
	for effect in _weather.get_children():
		effect.set_process(false)
	_weather.start()
	return _weather


func _rain() -> RainEffect:
	return _weather.get_node("Rain") as RainEffect


func _wetness() -> GroundWetness:
	return _weather.get_node("Wetness") as GroundWetness


func test_scene_carries_catalog_and_effects() -> void:
	_start()
	assert_true(_weather is WeatherDirector, "Wurzel von weather.tscn ist WeatherDirector")
	assert_eq(String(_weather.name), "Weather", "Knotenname für den Kartengenerator")
	assert_not_null(_weather.catalog, "Katalog der Wetterlagen")
	assert_true(_rain() is WeatherEffect, "Regen ist ein Wettereffekt")
	assert_true(_wetness() is WeatherEffect, "Nässe ist ein Wettereffekt")
	assert_eq(WeatherDirector.find_for(self), _weather, "über die Gruppe auffindbar")
	assert_null(WeatherDirector.find_for(null), "ohne Knoten kein Wetter")


func test_start_shows_a_weather_from_the_catalog() -> void:
	var changed_before := _sky.get_mood()
	_start(21)
	var weather := _weather.get_weather()
	assert_not_null(weather, "eine Wetterlage ist gewählt")
	assert_has(_weather.catalog.ids(), weather.id, "sie stammt aus dem Katalog")
	assert_false(_sky.is_transitioning(), "beim Start ohne Überblendung")
	assert_between(_sky.get_mood().cloud_coverage, weather.mood.cloud_coverage - 0.08,
			weather.mood.cloud_coverage + 0.08, "der Himmel zeigt ihre Stimmung, leicht abgewandelt")
	assert_ne(_sky.get_cloud_offset(), Vector2.ZERO, "das Wolkenbild ist verschoben")
	assert_almost(changed_before.cloud_coverage, 0.5, 0.0001, "vorher galt die Startstimmung des Himmels")


func test_same_seed_gives_the_same_start() -> void:
	_start(77)
	var id := _weather.get_weather().id
	var mood := _sky.get_mood()
	var offset := _sky.get_cloud_offset()
	_weather.free()
	_sky.free()
	before_each()
	_start(77)
	assert_eq(_weather.get_weather().id, id, "dieselbe Wetterlage")
	assert_almost(_sky.get_mood().cloud_coverage, mood.cloud_coverage, 0.0001, "dieselbe Bedeckung")
	assert_almost(_sky.get_mood().wind, mood.wind, 0.0001, "derselbe Wind")
	assert_almost(_sky.get_cloud_offset(), offset, 0.01, "dasselbe Wolkenbild")


func test_different_starts_look_different() -> void:
	var weathers := {}
	var looks := {}
	for seed_value in range(1, 31):
		_start(seed_value)
		weathers[_weather.get_weather().id] = true
		var mood := _sky.get_mood()
		looks["%s %.3f %.2f %.2f" % [_weather.get_weather().id, mood.cloud_coverage, mood.wind.x, mood.wind.y]] = true
		_weather.free()
		_sky.free()
		before_each()
	assert_true(weathers.size() >= 4, "30 Starts zeigen mindestens 4 verschiedene Wetterlagen (%d)" % weathers.size())
	assert_eq(looks.size(), 30, "kein Start gleicht dem anderen")


func test_unseeded_starts_differ() -> void:
	var looks := {}
	for i in 6:
		_start(0)
		var mood := _sky.get_mood()
		looks["%.4f %.3f %.3f" % [mood.cloud_coverage, mood.wind.x, mood.wind.y]] = true
		_weather.free()
		_sky.free()
		before_each()
	assert_true(looks.size() >= 5, "ohne festen Startwert ist jeder Start anders")


func test_fixed_start_weather() -> void:
	_start(3, &"leichter_regen")
	assert_eq(_weather.get_weather().id, &"leichter_regen", "die Karte gibt das Startwetter vor")
	assert_true(_sky.get_mood().rain > 0.0, "es regnet")
	_weather.free()
	_start(3, &"gibt_es_nicht")
	assert_not_null(_weather.get_weather(), "unbekannte Kennung: es wird gewürfelt")


func test_weather_changes_after_its_time() -> void:
	_start(8, &"aufgelockert")
	var changed := watch(_weather.weather_changed)
	var wait := _weather.get_time_left()
	assert_between(wait, _weather.min_hold_seconds, _weather.max_hold_seconds, "Dauer der ersten Wetterlage")
	_weather.advance(wait - 1.0)
	assert_eq(_weather.get_weather().id, &"aufgelockert", "vor Ablauf bleibt das Wetter")
	assert_false(_sky.is_transitioning(), "noch keine Überblendung")
	_weather.advance(2.0)
	var next := _weather.get_weather()
	assert_ne(next.id, &"aufgelockert", "danach eine andere Wetterlage")
	assert_has(_weather.catalog.find(&"aufgelockert").follow_ups, next.id, "eine der Nachfolgerinnen")
	assert_true(_sky.is_transitioning(), "der Himmel blendet weich über")
	assert_eq(changed["count"], 1, "Signal genau einmal")
	assert_eq((changed["args"][0][0] as WeatherType).id, next.id, "Signal nennt die neue Wetterlage")
	assert_between(_weather.get_time_left(), _weather.transition_seconds + _weather.min_hold_seconds,
			_weather.transition_seconds + _weather.max_hold_seconds, "nächste Frist zählt die Überblendung mit")
	_sky.advance(_weather.transition_seconds)
	assert_false(_sky.is_transitioning(), "Überblendung nach transition_seconds fertig")
	assert_between(_sky.get_mood().cloud_coverage, next.mood.cloud_coverage - 0.08,
			next.mood.cloud_coverage + 0.08, "der Himmel zeigt die neue Wetterlage")


func test_weather_can_stay_fixed() -> void:
	_start(8, &"heiter")
	_weather.changes_during_match = false
	_weather.advance(100000.0)
	assert_eq(_weather.get_weather().id, &"heiter", "ohne Wechsel bleibt das Startwetter")
	assert_false(_sky.is_transitioning(), "keine Überblendung")


func test_long_match_visits_several_weathers() -> void:
	_start(4, &"heiter")
	var seen := {}
	for i in 400:
		_weather.advance(60.0)
		_sky.advance(60.0)
		seen[_weather.get_weather().id] = true
	assert_true(seen.size() >= 5, "in vielen Stunden kommen fast alle Wetterlagen vor (%d)" % seen.size())
	assert_true(seen.has(&"leichter_regen"), "auch Regen")


func test_change_to_a_named_weather() -> void:
	_start(2, &"heiter")
	assert_true(_weather.change_to(&"duester", 10.0), "bekannte Wetterlage")
	assert_eq(_weather.get_weather().id, &"duester", "sofort als aktuelle Wetterlage gemeldet")
	assert_true(_sky.is_transitioning(), "der Himmel blendet über")
	assert_false(_weather.change_to(&"gibt_es_nicht", 10.0), "unbekannte Wetterlage")
	assert_eq(_weather.get_weather().id, &"duester", "es bleibt beim alten Ziel")


func test_debug_key_skips_to_the_next_weather() -> void:
	assert_true(InputMap.has_action(WeatherDirector.NEXT_ACTION), "Aktion next_weather ist belegt")
	var has_f6 := false
	for event in InputMap.action_get_events(WeatherDirector.NEXT_ACTION):
		var key := event as InputEventKey
		if key and key.physical_keycode == KEY_F6:
			has_f6 = true
	assert_true(has_f6, "Taste F6")
	assert_true(HelpPanel.HELP_TEXT.contains("F6"), "Hilfe nennt die Taste")
	_start(6, &"heiter")
	var press := InputEventAction.new()
	press.action = WeatherDirector.NEXT_ACTION
	press.pressed = true
	_weather._unhandled_input(press)
	if OS.is_debug_build():
		assert_eq(_weather.get_weather().id, &"aufgelockert", "auf heiter folgt aufgelockert")
		assert_true(_sky.is_transitioning(), "kurze Überblendung")
	else:
		assert_eq(_weather.get_weather().id, &"heiter", "im Release-Build ohne Wirkung")


func test_without_sky_nothing_happens() -> void:
	_sky.free()
	_start(5)
	assert_null(_weather.get_weather(), "ohne Himmel kein Wetter")
	_weather.advance(10000.0)
	assert_false(_weather.change_to(&"heiter", 1.0), "kein Wechsel ohne Himmel")
	assert_false(_rain().is_raining(), "kein Regen")


func test_rain_follows_the_mood() -> void:
	_start(2, &"heiter")
	var rain := _rain()
	var drops := rain.get_node("Drops") as GPUParticles3D
	assert_false(rain.is_raining(), "bei heiterem Wetter trocken")
	assert_false(drops.emitting, "keine Tropfen")
	assert_false(drops.visible, "nichts wird gezeichnet")
	assert_eq(rain.get_drop_count(), 0, "kein Tropfen")
	_weather.change_to(&"leichter_regen", 0.0)
	var strength := _sky.get_mood().rain
	assert_true(rain.is_raining(), "bei Regenwetter fallen Tropfen")
	assert_true(drops.emitting and drops.visible, "Partikel laufen")
	assert_almost(rain.get_intensity(), strength, 0.0001, "Stärke aus der Stimmung")
	assert_almost(drops.amount_ratio, strength, 0.0001, "Anteil der Tropfen")
	assert_eq(rain.get_drop_count(), roundi(rain.max_drops * strength), "Zahl der Tropfen")
	assert_between(float(rain.get_drop_count()), 3000.0, 8000.0, "leichter Regen: einige tausend Tropfen")


func test_rain_fades_in_during_a_transition() -> void:
	_start(2, &"bedeckt")
	_weather.change_to(&"leichter_regen", 20.0)
	var last := 0.0
	for i in 20:
		_sky.advance(1.0)
		assert_true(_rain().get_intensity() >= last, "der Regen setzt stetig ein (Schritt %d)" % i)
		last = _rain().get_intensity()
	assert_almost(last, _sky.get_mood().rain, 0.0001, "am Ende die volle Stärke")
	assert_true(last > 0.2, "es regnet")


func test_rain_slants_with_the_wind() -> void:
	_start(2, &"heiter")
	var rain := _rain()
	rain.set_rain(0.4, Vector2(6.0, -3.0))
	var velocity := rain.get_drop_velocity()
	assert_almost(velocity.y, -rain.fall_speed, 0.0001, "Tropfen fallen mit fall_speed")
	assert_almost(velocity.x, 6.0 * rain.wind_share, 0.0001, "nach Osten getrieben")
	assert_almost(velocity.z, -3.0 * rain.wind_share, 0.0001, "nach Norden getrieben")
	var motion := (rain.get_node("Drops") as GPUParticles3D).process_material as ParticleProcessMaterial
	assert_almost(motion.direction, velocity.normalized(), 0.0001, "Richtung im Partikelsystem")
	assert_almost(motion.initial_velocity_min, velocity.length(), 0.0001, "Tempo im Partikelsystem")
	rain.set_rain(5.0, Vector2.ZERO)
	assert_almost(rain.get_intensity(), 1.0, 0.0001, "Stärke bleibt im gültigen Bereich")
	rain.set_rain(0.0, Vector2.ZERO)
	assert_false(rain.is_raining(), "Stärke 0 schaltet ab")


func test_rain_draws_one_cheap_batch() -> void:
	_start(2, &"leichter_regen")
	var drops := _rain().get_node("Drops") as GPUParticles3D
	assert_eq(drops.draw_passes, 1, "ein Zeichenaufruf")
	assert_eq(drops.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "ohne Schatten")
	assert_false(drops.local_coords, "Tropfen bleiben beim Schwenken in der Welt stehen")
	var material := (drops.draw_pass_1 as QuadMesh).material as ShaderMaterial
	assert_eq(material.shader.resource_path, "res://assets/shaders/rain_drop.gdshader", "Strich-Shader")


func test_rain_follows_the_camera() -> void:
	_start(2, &"leichter_regen")
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(40.0, 30.0, -20.0)
	camera.make_current()
	_rain()._process(0.016)
	var expected := camera.global_position - camera.global_basis.z * _rain().ahead
	assert_almost(_rain().global_position, expected, 0.001, "Kasten vor der Kamera")
	camera.free()


func test_ground_is_wet_at_once_when_the_map_starts_in_rain() -> void:
	_start(2, &"leichter_regen")
	assert_almost(_wetness().get_wetness(), 1.0, 0.0001, "es regnet schon lange: Boden nass")


func test_ground_soaks_and_dries_slowly() -> void:
	_start(2, &"bedeckt")
	var wetness := _wetness()
	assert_almost(wetness.get_wetness(), 0.0, 0.0001, "trocken")
	_weather.change_to(&"leichter_regen", 0.0)
	assert_almost(wetness.get_wetness(), 0.0, 0.0001, "der Boden wird nicht auf einen Schlag nass")
	wetness.advance(wetness.soak_seconds * 0.5)
	assert_almost(wetness.get_wetness(), 0.5, 0.001, "nach der halben Zeit halb nass")
	wetness.advance(wetness.soak_seconds)
	assert_almost(wetness.get_wetness(), 1.0, 0.0001, "dann ganz nass")
	_weather.change_to(&"bedeckt", 0.0)
	wetness.advance(wetness.dry_seconds * 0.5)
	assert_almost(wetness.get_wetness(), 0.5, 0.001, "trocknet langsamer, als er nass wird")
	assert_true(wetness.dry_seconds > wetness.soak_seconds, "Trocknen dauert länger")
	wetness.advance(wetness.dry_seconds)
	assert_almost(wetness.get_wetness(), 0.0, 0.0001, "wieder trocken")


func test_drizzle_only_dampens_the_ground() -> void:
	_start(2, &"bedeckt")
	var drizzle := SkyMood.new()
	drizzle.rain = _wetness().soaking_rain * 0.5
	_wetness().apply_mood(drizzle)
	_wetness().settle()
	assert_almost(_wetness().get_wetness(), 0.5, 0.0001, "halbe Stärke, halbe Nässe")


func test_leaving_the_scene_cleans_up() -> void:
	_start(2, &"leichter_regen")
	_weather.free()
	var rainy := SkyMood.new()
	rainy.rain = 0.5
	_sky.set_mood(rainy)   # darf keinen entfernten Effekt mehr ansprechen
	assert_almost(_sky.get_mood().rain, 0.5, 0.0001, "der Himmel arbeitet ohne Wetter weiter")


func test_rain_value_blends_like_every_mood_value() -> void:
	assert_has(SkyMood.blendable_names(), &"rain", "Regen wird überblendet")
	var dry := SkyMood.new()
	var wet := SkyMood.new()
	wet.rain = 0.4
	assert_almost(dry.blended(wet, 0.5).rain, 0.2, 0.0001, "halber Weg, halber Regen")
	assert_almost(SkyMood.new().rain, 0.0, 0.0001, "Vorgabe: trocken")


func test_wetness_is_a_project_shader_global() -> void:
	assert_true(ProjectSettings.has_setting("shader_globals/ground_wetness"), "ground_wetness in den Projekteinstellungen")
	for path: String in ["res://assets/shaders/terrain.gdshader", "res://assets/shaders/pixel_surface.gdshaderinc",
			"res://assets/shaders/grime.gdshader"]:
		assert_true(FileAccess.get_file_as_string(path).contains("wetness.gdshaderinc"), "%s wird nass" % path)


func test_map_has_the_weather_next_to_the_sky() -> void:
	var state := (load(MAP_PATH) as PackedScene).get_state()
	var found := false
	for i in state.get_node_count():
		if String(state.get_node_name(i)) == "Weather" and String(state.get_node_path(i, true)) == ".":
			var instance := state.get_node_instance(i)
			found = instance != null and instance.resource_path == "res://scenes/environment/weather.tscn"
	assert_true(found, "test_map.tscn instanziert weather.tscn als Knoten Weather")
