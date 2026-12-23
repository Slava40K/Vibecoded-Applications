extends "res://tests/framework/test_case.gd"
## Himmelsstimmung (SkyMood): Überblenden zweier Stimmungen und die
## mitgelieferten Stimmungen in assets/environment/moods/. Spezifikation:
## HANDOFF.md, Abschnitt „Himmel".

const MOOD_DIR: String = "res://assets/environment/moods/"
const MOOD_NAMES: Array[String] = ["aufgelockert", "heiter", "bedeckt", "duester"]


## Liefert eine Stimmung, die sich in jedem Wert von der Vorgabe unterscheidet.
func _stormy() -> SkyMood:
	var mood := SkyMood.new()
	mood.cloud_coverage = 1.0
	mood.cloud_density = 0.9
	mood.cloud_erosion = 0.2
	mood.cloud_base = 700.0
	mood.cloud_thickness = 3000.0
	mood.cirrus_amount = 0.0
	mood.haze = 5.0
	mood.ground_haze = 1.2
	mood.sky_energy = 0.6
	mood.wind = Vector2(10.0, 4.0)
	mood.cloud_shadow_strength = 0.9
	mood.fog_color = Color(0.2, 0.3, 0.4)
	mood.fog_density = 0.008
	mood.fog_sky_affect = 0.5
	mood.fill_color = Color(0.3, 0.3, 0.35)
	mood.fill_amount = 0.2
	return mood


## Prüft, dass [param actual] und [param expected] in jedem überblendbaren Wert
## übereinstimmen. Farben vergleicht assert_almost nicht, deshalb als Vektor.
func _assert_same_values(actual: SkyMood, expected: SkyMood, label: String) -> void:
	for value_name in SkyMood.blendable_names():
		var a: Variant = actual.get(value_name)
		var e: Variant = expected.get(value_name)
		if a is Color:
			a = Vector3(a.r, a.g, a.b)
			e = Vector3(e.r, e.g, e.b)
		assert_almost(a, e, 0.0001, "%s: %s" % [label, value_name])


func test_blend_at_zero_equals_first_mood() -> void:
	var calm := SkyMood.new()
	_assert_same_values(calm.blended(_stormy(), 0.0), calm, "Gewicht 0")


func test_blend_at_one_equals_second_mood() -> void:
	var stormy := _stormy()
	_assert_same_values(SkyMood.new().blended(stormy, 1.0), stormy, "Gewicht 1")


func test_blend_halfway_is_the_mean() -> void:
	var calm := SkyMood.new()
	var stormy := _stormy()
	var result := calm.blended(stormy, 0.5)
	assert_almost(result.cloud_coverage, (calm.cloud_coverage + stormy.cloud_coverage) * 0.5, 0.0001, "Bedeckung")
	assert_almost(result.cloud_base, (calm.cloud_base + stormy.cloud_base) * 0.5, 0.01, "Wolkenhöhe")
	assert_almost(result.wind, (calm.wind + stormy.wind) * 0.5, 0.0001, "Wind")
	assert_almost(result.fog_color.b, (calm.fog_color.b + stormy.fog_color.b) * 0.5, 0.0001, "Nebelfarbe")


func test_blend_weight_is_clamped() -> void:
	var calm := SkyMood.new()
	var stormy := _stormy()
	assert_almost(calm.blended(stormy, 3.0).haze, stormy.haze, 0.0001, "über 1 bleibt beim Ziel")
	assert_almost(calm.blended(stormy, -2.0).haze, calm.haze, 0.0001, "unter 0 bleibt beim Start")


func test_blend_leaves_both_moods_untouched() -> void:
	var calm := SkyMood.new()
	var stormy := _stormy()
	var coverage := calm.cloud_coverage
	var result := calm.blended(stormy, 0.5)
	result.cloud_coverage = 0.123
	assert_almost(calm.cloud_coverage, coverage, 0.0001, "Start unverändert")
	assert_almost(stormy.cloud_coverage, 1.0, 0.0001, "Ziel unverändert")


func test_copy_is_independent() -> void:
	var stormy := _stormy()
	var twin := stormy.copy()
	assert_almost(twin.wind, stormy.wind, 0.0001, "Kopie hat dieselben Werte")
	twin.wind = Vector2.ZERO
	assert_almost(stormy.wind, Vector2(10.0, 4.0), 0.0001, "Original bleibt")


func test_every_exported_value_is_blended() -> void:
	var names := SkyMood.blendable_names()
	for expected: StringName in [&"cloud_coverage", &"cloud_density", &"cloud_erosion", &"cloud_base",
			&"cloud_thickness", &"cirrus_amount", &"haze", &"ground_haze", &"sky_energy", &"wind",
			&"cloud_shadow_strength", &"fog_color", &"fog_density", &"fog_sky_affect",
			&"fill_color", &"fill_amount"]:
		assert_has(names, expected, "wird überblendet: %s" % expected)
	assert_not_has(names, &"resource_name", "Felder der Basisklasse gehören nicht dazu")


func test_shader_receiver_names_exist_in_mood() -> void:
	var names := SkyMood.blendable_names()
	for uniform in SkyShaderReceiver.UNIFORMS:
		assert_has(names, uniform, "Uniform %s hat einen Wert in der Stimmung" % uniform)


func test_shipped_moods_load_with_sane_values() -> void:
	for mood_name in MOOD_NAMES:
		var mood := load(MOOD_DIR + mood_name + ".tres") as SkyMood
		assert_not_null(mood, "%s ist eine SkyMood" % mood_name)
		if mood == null:
			continue
		assert_between(mood.cloud_coverage, 0.0, 1.0, "%s: Bedeckung" % mood_name)
		assert_between(mood.cloud_shadow_strength, 0.0, 1.0, "%s: Schattenstärke" % mood_name)
		assert_true(mood.cloud_thickness > 0.0, "%s: Wolken haben eine Dicke" % mood_name)
		assert_true(mood.fog_density > 0.0, "%s: Dunst" % mood_name)


func test_default_mood_keeps_the_approved_cloud_shadows() -> void:
	var mood := load(MOOD_DIR + "aufgelockert.tres") as SkyMood
	assert_almost(mood.cloud_shadow_strength, 0.55, 0.0001, "Schattenstärke wie am 23.12.2026 abgenommen")
	assert_almost(mood.cloud_coverage, 0.5, 0.0001, "halbe Bedeckung = Schattenfelder wie vorher")
