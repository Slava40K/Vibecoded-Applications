extends "res://tests/framework/test_case.gd"
## Himmel der Karte (SkyDirector): Stimmung setzen, überblenden, Wolkenzug,
## Abnehmer und die Einbindung in die Szenen. Spezifikation: HANDOFF.md,
## Abschnitt „Himmel".

const SKY: PackedScene = preload("res://scenes/environment/sky.tscn")
const SKY_PATH: String = "res://scenes/environment/sky.tscn"
const SCENES_WITH_SKY: Array[String] = [
	"res://scenes/maps/test_map.tscn",
	"res://scenes/vehicles/tank_firing_range.tscn",
	"res://scenes/vehicles/tank_training_ground.tscn",
	"res://scenes/vehicles/tank_preview.tscn",
]


## Abnehmer, der nur mitzählt.
class CountingReceiver extends SkyMoodReceiver:
	var calls: int = 0
	var last: SkyMood

	func apply(mood: SkyMood) -> void:
		calls += 1
		last = mood


## Filter, der die Stimmung dunstiger macht und mitzählt.
class HazeFilter extends SkyMoodFilter:
	var factor: float = 2.0
	var calls: int = 0

	func filtered(mood: SkyMood) -> SkyMood:
		calls += 1
		var result := mood.copy()
		result.fog_density = mood.fog_density * factor
		result.exposure = mood.exposure * factor
		return result


var _sky: SkyDirector


func before_each() -> void:
	_sky = SKY.instantiate() as SkyDirector
	add_child(_sky)
	_sky.set_process(false)   # die Tests rechnen die Zeit selbst weiter


func after_each() -> void:
	if is_instance_valid(_sky):
		_sky.free()
	# Globale Shader-Parameter wieder auf die Vorgaben des Projekts.
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.STRENGTH, 0.55)
	RenderingServer.global_shader_parameter_set(CloudShadowReceiver.COVERAGE, 0.5)
	RenderingServer.global_shader_parameter_set(CloudDrift.GLOBAL, Vector2.ZERO)


func _material() -> ShaderMaterial:
	return _sky.environment.sky.sky_material as ShaderMaterial


func _overcast() -> SkyMood:
	var mood := SkyMood.new()
	mood.cloud_coverage = 0.9
	mood.cloud_density = 0.8
	mood.haze = 3.0
	mood.wind = Vector2(4.0, 0.0)
	mood.cloud_shadow_strength = 0.8
	mood.fog_color = Color(0.4, 0.45, 0.5)
	mood.fog_density = 0.004
	mood.fog_sky_affect = 0.3
	mood.fill_color = Color(0.3, 0.35, 0.4)
	mood.fill_amount = 0.25
	return mood


func test_scene_root_is_the_sky_director() -> void:
	assert_true(_sky is SkyDirector, "Wurzel von sky.tscn ist SkyDirector")
	assert_eq(String(_sky.name), "WorldEnvironment", "Knotenname bleibt für den Kartengenerator")
	assert_eq(SkyDirector.find_for(self), _sky, "über die Gruppe auffindbar")
	assert_null(SkyDirector.find_for(null), "ohne Knoten kein Himmel")


func test_sky_uses_the_shader_with_noise() -> void:
	var material := _material()
	assert_not_null(material, "Himmel ist ein Shader-Material")
	assert_eq(material.shader.resource_path, "res://assets/shaders/sky.gdshader", "Himmel-Shader")
	assert_true(material.get_shader_parameter(&"cloud_noise") is Texture3D, "Rauschwürfel als 3D-Textur")
	assert_eq(_sky.environment.background_mode, Environment.BG_SKY, "Himmel ist der Hintergrund")


func test_director_works_on_private_copies() -> void:
	var shared := load("res://assets/environment/world_environment.tres") as Environment
	assert_ne(_sky.environment, shared, "eigene Umgebung")
	assert_ne(_sky.environment.sky, shared.sky, "eigener Himmel")
	assert_ne(_material(), shared.sky.sky_material, "eigenes Material")
	_sky.set_mood(_overcast())
	assert_almost(shared.fog_density, 0.0025, 0.00001, "Ressource auf der Platte bleibt unverändert")


func test_start_mood_is_applied() -> void:
	var start := load("res://assets/environment/moods/aufgelockert.tres") as SkyMood
	assert_almost(_sky.get_mood().cloud_coverage, start.cloud_coverage, 0.0001, "Startstimmung der Szene")
	assert_almost(_material().get_shader_parameter(&"cloud_coverage"), start.cloud_coverage, 0.0001, "im Shader")
	assert_almost(_sky.environment.fog_density, start.fog_density, 0.00001, "im Nebel")


func test_set_mood_reaches_shader_and_fog() -> void:
	var mood := _overcast()
	_sky.set_mood(mood)
	var material := _material()
	for uniform in SkyShaderReceiver.UNIFORMS:
		assert_almost(material.get_shader_parameter(uniform), mood.get(uniform), 0.0001, "Uniform %s" % uniform)
	assert_almost(_sky.environment.fog_light_color.b, 0.5, 0.0001, "Nebelfarbe")
	assert_almost(_sky.environment.fog_density, 0.004, 0.00001, "Nebeldichte")
	assert_almost(_sky.environment.fog_sky_affect, 0.3, 0.0001, "Nebel über dem Himmel")


func test_set_mood_reaches_ambient_light() -> void:
	_sky.set_mood(_overcast())
	assert_almost(_sky.environment.ambient_light_color.b, 0.4, 0.0001, "Farbe des Aufhelllichts")
	assert_almost(_sky.environment.ambient_light_sky_contribution, 0.75, 0.0001, "Anteil des Himmels")
	var only_fill := _overcast()
	only_fill.fill_amount = 3.0
	_sky.set_mood(only_fill)
	assert_almost(_sky.environment.ambient_light_sky_contribution, 0.0, 0.0001, "Anteil bleibt im gültigen Bereich")


func test_shared_environment_matches_the_start_mood() -> void:
	var shared := load("res://assets/environment/world_environment.tres") as Environment
	var start := load("res://assets/environment/moods/aufgelockert.tres") as SkyMood
	assert_almost(shared.ambient_light_sky_contribution, 1.0 - start.fill_amount, 0.0001,
			"ohne SkyDirector gilt dasselbe Aufhelllicht")
	assert_almost(shared.ambient_light_color.r, start.fill_color.r, 0.0001, "Farbe des Aufhelllichts")


func test_get_mood_returns_a_copy() -> void:
	var mood := _sky.get_mood()
	mood.cloud_coverage = 0.01
	assert_ne(_sky.get_mood().cloud_coverage, 0.01, "die gezeigte Stimmung lässt sich nicht von außen ändern")


func test_transition_blends_and_finishes() -> void:
	var start := SkyMood.new()
	start.cloud_coverage = 0.2
	_sky.set_mood(start)
	var done := watch(_sky.transition_finished)
	_sky.transition_to(_overcast(), 10.0)
	assert_true(_sky.is_transitioning(), "Überblendung läuft")
	assert_almost(_sky.get_mood().cloud_coverage, 0.2, 0.0001, "beginnt beim alten Stand")
	_sky.advance(5.0)
	assert_almost(_sky.get_mood().cloud_coverage, 0.55, 0.0001, "zur Halbzeit in der Mitte")
	assert_almost(_material().get_shader_parameter(&"cloud_coverage"), 0.55, 0.0001, "Zwischenstand im Shader")
	assert_eq(done["count"], 0, "noch nicht fertig")
	_sky.advance(5.0)
	assert_almost(_sky.get_mood().cloud_coverage, 0.9, 0.0001, "am Ende beim Ziel")
	assert_false(_sky.is_transitioning(), "Überblendung beendet")
	assert_eq(done["count"], 1, "Signal genau einmal")
	_sky.advance(5.0)
	assert_eq(done["count"], 1, "danach kein weiteres Signal")


func test_transition_is_monotonic() -> void:
	var start := SkyMood.new()
	start.cloud_coverage = 0.0
	_sky.set_mood(start)
	_sky.transition_to(_overcast(), 8.0)
	var last := 0.0
	for i in 8:
		_sky.advance(1.0)
		var now := _sky.get_mood().cloud_coverage
		assert_true(now >= last, "Bedeckung wächst stetig (Schritt %d)" % i)
		last = now


func test_transition_without_duration_switches_at_once() -> void:
	var done := watch(_sky.transition_finished)
	_sky.transition_to(_overcast(), 0.0)
	assert_false(_sky.is_transitioning(), "keine Überblendung")
	assert_almost(_sky.get_mood().cloud_coverage, 0.9, 0.0001, "sofort beim Ziel")
	assert_eq(done["count"], 1, "Signal auch beim sofortigen Wechsel")


func test_new_transition_continues_from_current_state() -> void:
	var start := SkyMood.new()
	start.cloud_coverage = 0.2
	_sky.set_mood(start)
	_sky.transition_to(_overcast(), 10.0)
	_sky.advance(5.0)
	var clear := SkyMood.new()
	clear.cloud_coverage = 0.0
	_sky.transition_to(clear, 4.0)
	assert_almost(_sky.get_mood().cloud_coverage, 0.55, 0.0001, "kein Sprung beim Umschwenken")
	_sky.advance(4.0)
	assert_almost(_sky.get_mood().cloud_coverage, 0.0, 0.0001, "neues Ziel erreicht")


func test_set_mood_cancels_a_transition() -> void:
	_sky.transition_to(_overcast(), 10.0)
	_sky.advance(2.0)
	var clear := SkyMood.new()
	clear.cloud_coverage = 0.1
	_sky.set_mood(clear)
	_sky.advance(20.0)
	assert_false(_sky.is_transitioning(), "abgebrochen")
	assert_almost(_sky.get_mood().cloud_coverage, 0.1, 0.0001, "bleibt bei der gesetzten Stimmung")


func test_clouds_drift_with_the_wind() -> void:
	var mood := SkyMood.new()
	mood.wind = Vector2(2.0, -1.0)
	_sky.set_mood(mood)
	_sky.advance(10.0)
	assert_almost(_sky.get_cloud_offset(), Vector2(20.0, -10.0), 0.001, "10 s Wind")


func test_wind_change_does_not_move_the_clouds() -> void:
	var mood := SkyMood.new()
	mood.wind = Vector2(3.0, 0.0)
	_sky.set_mood(mood)
	_sky.advance(100.0)
	var before := _sky.get_cloud_offset()
	mood.wind = Vector2(-9.0, 5.0)
	_sky.set_mood(mood)
	assert_almost(_sky.get_cloud_offset(), before, 0.001, "neuer Wind verschiebt nichts rückwirkend")
	_sky.advance(1.0)
	assert_almost(_sky.get_cloud_offset(), before + Vector2(-9.0, 5.0), 0.001, "ab jetzt mit dem neuen Wind")


func test_calm_air_keeps_clouds_in_place() -> void:
	var mood := SkyMood.new()
	mood.wind = Vector2.ZERO
	_sky.set_mood(mood)
	_sky.advance(60.0)
	assert_almost(_sky.get_cloud_offset(), Vector2.ZERO, 0.0001, "Windstille")


func test_added_receiver_gets_current_and_later_moods() -> void:
	var receiver := CountingReceiver.new()
	_sky.add_receiver(receiver)
	assert_eq(receiver.calls, 1, "bekommt sofort die aktuelle Stimmung")
	_sky.set_mood(_overcast())
	assert_eq(receiver.calls, 2, "und jede Änderung")
	assert_almost(receiver.last.cloud_coverage, 0.9, 0.0001, "mit den neuen Werten")
	_sky.remove_receiver(receiver)
	_sky.set_mood(SkyMood.new())
	assert_eq(receiver.calls, 2, "nach dem Abmelden nichts mehr")


func test_receivers_hear_every_transition_step() -> void:
	var receiver := CountingReceiver.new()
	_sky.add_receiver(receiver)
	_sky.transition_to(_overcast(), 3.0)
	for i in 3:
		_sky.advance(1.0)
	assert_eq(receiver.calls, 4, "ein Aufruf beim Anmelden, drei während der Überblendung")


func test_exposure_follows_the_mood() -> void:
	var shared := load("res://assets/environment/world_environment.tres") as Environment
	assert_almost(_sky.environment.tonemap_exposure, shared.tonemap_exposure, 0.0001, "Vorgabe: Belichtung der Umgebung")
	var bright := _overcast()
	bright.exposure = 1.5
	_sky.set_mood(bright)
	assert_almost(_sky.environment.tonemap_exposure, shared.tonemap_exposure * 1.5, 0.0001, "Faktor der Stimmung")
	bright.exposure = -2.0
	_sky.set_mood(bright)
	assert_almost(_sky.environment.tonemap_exposure, 0.0, 0.0001, "nie unter 0")
	assert_almost(shared.tonemap_exposure, 1.15, 0.0001, "Ressource auf der Platte bleibt unverändert")


func test_filter_changes_what_is_shown_not_the_mood() -> void:
	var filter := HazeFilter.new()
	var counter := CountingReceiver.new()
	_sky.add_receiver(counter)
	var density := _sky.get_mood().fog_density
	_sky.add_filter(filter)
	assert_eq(counter.calls, 2, "beim Anmelden des Filters wird neu verteilt")
	assert_almost(_sky.environment.fog_density, density * 2.0, 0.000001, "der Nebel zeigt die gefilterte Stimmung")
	assert_almost(counter.last.fog_density, density * 2.0, 0.000001, "Abnehmer bekommen die gefilterte Stimmung")
	assert_almost(_sky.get_mood().fog_density, density, 0.000001, "get_mood bleibt die Stimmung des Wetters")
	assert_almost(_sky.get_shown_mood().fog_density, density * 2.0, 0.000001, "get_shown_mood ist die gefilterte")
	_sky.set_mood(_overcast())
	assert_almost(_sky.environment.fog_density, 0.008, 0.000001, "jede neue Stimmung läuft durch den Filter")
	filter.factor = 3.0
	_sky.refresh()
	assert_almost(_sky.environment.fog_density, 0.012, 0.000001, "refresh verteilt nach einer Änderung am Filter neu")
	_sky.remove_filter(filter)
	assert_almost(_sky.environment.fog_density, 0.004, 0.000001, "ohne Filter wieder die Stimmung des Wetters")


func test_filters_apply_in_order_and_during_transitions() -> void:
	var first := HazeFilter.new()
	var second := HazeFilter.new()
	second.factor = 5.0
	_sky.add_filter(first)
	_sky.add_filter(second)
	var start := SkyMood.new()
	start.fog_density = 0.001
	_sky.set_mood(start)
	assert_almost(_sky.environment.fog_density, 0.01, 0.000001, "beide Filter nacheinander")
	var late := CountingReceiver.new()
	_sky.add_receiver(late)
	assert_almost(late.last.fog_density, 0.01, 0.000001, "ein neuer Abnehmer bekommt gleich die gefilterte Stimmung")
	var target := SkyMood.new()
	target.fog_density = 0.003
	_sky.transition_to(target, 10.0)
	_sky.advance(5.0)
	assert_almost(_sky.environment.fog_density, 0.02, 0.000001, "auch der Zwischenstand ist gefiltert")
	assert_almost(_sky.get_mood().fog_density, 0.002, 0.000001, "die Überblendung selbst rechnet ungefiltert")


func test_abstract_receiver_reports_an_error() -> void:
	allow_errors(1)
	SkyMoodReceiver.new().apply(SkyMood.new())


func test_director_without_environment_still_works() -> void:
	var bare := SkyDirector.new()
	add_child(bare)
	bare.set_process(false)
	bare.set_mood(_overcast())
	bare.advance(1.0)
	assert_almost(bare.get_mood().cloud_coverage, 0.9, 0.0001, "Stimmung gilt auch ohne Umgebung")
	assert_almost(bare.get_cloud_offset(), Vector2(4.0, 0.0), 0.001, "Wolkenzug läuft")
	bare.free()


func test_maps_and_previews_instance_the_shared_sky() -> void:
	for path in SCENES_WITH_SKY:
		var state := (load(path) as PackedScene).get_state()
		var found := false
		for i in state.get_node_count():
			if state.get_node_name(i) == &"WorldEnvironment":
				var instance := state.get_node_instance(i)
				found = instance != null and instance.resource_path == SKY_PATH
		assert_true(found, "%s instanziert sky.tscn als WorldEnvironment" % path)


func test_project_declares_the_cloud_globals() -> void:
	for global_name: String in ["cloud_shadow_strength", "cloud_shadow_scale", "cloud_shadow_coverage", "cloud_drift"]:
		assert_true(ProjectSettings.has_setting("shader_globals/" + global_name), "globaler Shader-Parameter %s" % global_name)
	assert_false(ProjectSettings.has_setting("shader_globals/cloud_shadow_speed"), "die feste Zuggeschwindigkeit ist durch den Wind ersetzt")
