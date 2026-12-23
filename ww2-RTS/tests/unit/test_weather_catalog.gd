extends "res://tests/framework/test_case.gd"
## Wetterlagen (WeatherType, WeatherCatalog) und die Abwandlung der Stimmungen
## (MoodVariator), dazu der mitgelieferte Katalog in
## assets/environment/weather/. Spezifikation: HANDOFF.md, Abschnitt „Wetter".

const CATALOG_PATH: String = "res://assets/environment/weather/katalog.tres"
const EXPECTED_IDS: Array[StringName] = [
	&"heiter", &"aufgelockert", &"bedeckt", &"nebel", &"leichter_regen", &"duester",
]


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _type(id: StringName, weight: float, follow_ups: Array[StringName] = []) -> WeatherType:
	var type := WeatherType.new()
	type.id = id
	type.title = String(id)
	type.mood = SkyMood.new()
	type.weight = weight
	type.follow_ups = follow_ups
	return type


func _catalog(types: Array[WeatherType]) -> WeatherCatalog:
	var catalog := WeatherCatalog.new()
	catalog.types = types
	return catalog


func _shipped() -> WeatherCatalog:
	return load(CATALOG_PATH) as WeatherCatalog


func test_find_and_ids() -> void:
	var catalog := _catalog([_type(&"a", 1.0), _type(&"b", 1.0)])
	assert_eq(catalog.find(&"b").id, &"b", "Wetterlage über die Kennung")
	assert_null(catalog.find(&"x"), "unbekannte Kennung")
	assert_eq(catalog.ids(), [&"a", &"b"] as Array[StringName], "Kennungen in der Reihenfolge des Katalogs")


func test_empty_catalog_picks_nothing() -> void:
	assert_null(_catalog([]).pick_start(_rng(1)), "leerer Katalog")
	assert_null(_catalog([_type(&"a", 0.0)]).pick_start(_rng(1)), "nur Häufigkeit 0")


func test_start_follows_the_weights() -> void:
	var catalog := _catalog([_type(&"oft", 3.0), _type(&"selten", 1.0), _type(&"nie", 0.0)])
	var rng := _rng(42)
	var counts := {&"oft": 0, &"selten": 0, &"nie": 0}
	for i in 4000:
		counts[catalog.pick_start(rng).id] += 1
	assert_eq(counts[&"nie"], 0, "Häufigkeit 0 kommt nie")
	assert_between(float(counts[&"oft"]) / 4000.0, 0.71, 0.79, "drei Viertel der Starts")
	assert_between(float(counts[&"selten"]) / 4000.0, 0.21, 0.29, "ein Viertel der Starts")


func test_same_seed_gives_the_same_weather() -> void:
	var catalog := _shipped()
	var first := _rng(7)
	var second := _rng(7)
	for i in 20:
		assert_eq(catalog.pick_start(first).id, catalog.pick_start(second).id, "Wurf %d" % i)


func test_next_comes_from_the_follow_ups() -> void:
	var a := _type(&"a", 1.0, [&"b", &"c"])
	var catalog := _catalog([a, _type(&"b", 1.0), _type(&"c", 1.0), _type(&"d", 5.0)])
	var rng := _rng(3)
	var seen := {}
	for i in 200:
		seen[catalog.pick_next(a, rng).id] = true
	assert_true(seen.has(&"b") and seen.has(&"c"), "beide Nachfolgerinnen kommen vor")
	assert_false(seen.has(&"d"), "andere Wetterlagen folgen nicht")
	assert_false(seen.has(&"a"), "die Wetterlage folgt nicht auf sich selbst")


func test_next_without_follow_ups_is_any_other() -> void:
	var a := _type(&"a", 1.0)
	var catalog := _catalog([a, _type(&"b", 1.0), _type(&"c", 1.0)])
	var rng := _rng(5)
	var seen := {}
	for i in 200:
		seen[catalog.pick_next(a, rng).id] = true
	assert_eq(seen.size(), 2, "jede andere Wetterlage darf folgen")
	assert_false(seen.has(&"a"), "nicht dieselbe")


func test_next_ignores_unknown_and_unlikely_follow_ups() -> void:
	var a := _type(&"a", 1.0, [&"gibt_es_nicht", &"nie"])
	var catalog := _catalog([a, _type(&"nie", 0.0), _type(&"b", 1.0)])
	assert_eq(catalog.pick_next(a, _rng(1)).id, &"b", "Ersatz: jede andere mögliche Wetterlage")


func test_single_weather_stays() -> void:
	var a := _type(&"a", 1.0)
	assert_eq(_catalog([a]).pick_next(a, _rng(1)), a, "ohne andere Wetterlage bleibt es dabei")
	assert_not_null(_catalog([a]).pick_next(null, _rng(1)), "ohne aktuelle Wetterlage wird wie beim Start gewürfelt")


func test_shipped_catalog_is_complete() -> void:
	var catalog := _shipped()
	assert_not_null(catalog, "Katalog lädt")
	assert_eq(catalog.ids(), EXPECTED_IDS, "Wetterlagen des Spiels")
	for type in catalog.types:
		assert_not_null(type.mood, "%s hat eine Stimmung" % type.id)
		assert_true(type.title.length() > 0, "%s hat einen Namen" % type.id)
		assert_true(type.weight > 0.0, "%s kann vorkommen" % type.id)
		assert_false(type.follow_ups.is_empty(), "%s nennt Nachfolgerinnen" % type.id)
		for id in type.follow_ups:
			assert_not_null(catalog.find(id), "%s: Nachfolgerin %s gibt es" % [type.id, id])
			assert_ne(id, type.id, "%s folgt nicht auf sich selbst" % type.id)


func test_shipped_catalog_has_light_rain() -> void:
	var rain := _shipped().find(&"leichter_regen")
	assert_true(rain.is_rainy(), "leichter Regen regnet")
	assert_between(rain.mood.rain, 0.2, 0.5, "leichter Regen, kein Wolkenbruch")
	assert_true(rain.mood.cloud_coverage >= 0.95, "Regen fällt aus geschlossener Decke")
	for type in _shipped().types:
		if type.id != &"leichter_regen":
			assert_false(type.is_rainy(), "%s ist trocken" % type.id)


func test_every_shipped_weather_can_be_reached() -> void:
	var catalog := _shipped()
	var reached := {&"heiter": true}
	var open: Array[StringName] = [&"heiter"]
	while not open.is_empty():
		for next in catalog.successors_of(catalog.find(open.pop_back())):
			if not reached.has(next.id):
				reached[next.id] = true
				open.append(next.id)
	assert_eq(reached.size(), EXPECTED_IDS.size(), "von heiter aus kommt irgendwann jede Wetterlage")


func test_rain_never_follows_fair_weather_directly() -> void:
	var catalog := _shipped()
	for id: StringName in [&"heiter", &"aufgelockert"]:
		for next in catalog.successors_of(catalog.find(id)):
			assert_false(next.is_rainy(), "auf %s folgt kein Regen" % id)


func test_variator_changes_the_mood_a_little() -> void:
	var base := load("res://assets/environment/moods/aufgelockert.tres") as SkyMood
	var variator := MoodVariator.new()
	var rng := _rng(9)
	var coverages := {}
	for i in 50:
		var mood := variator.varied(base, rng)
		coverages[snappedf(mood.cloud_coverage, 0.001)] = true
		assert_between(mood.cloud_coverage, base.cloud_coverage - variator.coverage_spread - 0.0001,
				base.cloud_coverage + variator.coverage_spread + 0.0001, "Bedeckung bleibt nahe der Vorgabe")
		assert_between(mood.wind.length(), base.wind.length() * (1.0 - variator.wind_speed_spread) - 0.0001,
				base.wind.length() * (1.0 + variator.wind_speed_spread) + 0.0001, "Windstärke bleibt nahe der Vorgabe")
		assert_between(mood.fog_density, base.fog_density * 0.84, base.fog_density * 1.16, "Dunst bleibt nahe der Vorgabe")
		assert_almost(mood.rain, 0.0, 0.0001, "trockenes Wetter bleibt trocken")
		assert_almost(mood.fog_color.r, base.fog_color.r, 0.0001, "Farben bleiben")
	assert_true(coverages.size() > 30, "jeder Wurf sieht etwas anders aus")
	assert_almost(base.cloud_coverage, 0.5, 0.0001, "die Vorlage bleibt unverändert")


func test_variator_keeps_values_in_range() -> void:
	var extreme := SkyMood.new()
	extreme.cloud_coverage = 1.0
	extreme.cloud_density = 0.0
	extreme.cirrus_amount = 0.0
	extreme.cloud_base = 300.0
	extreme.rain = 1.0
	var variator := MoodVariator.new()
	var rng := _rng(11)
	for i in 100:
		var mood := variator.varied(extreme, rng)
		assert_between(mood.cloud_coverage, 0.0, 1.0, "Bedeckung")
		assert_between(mood.cloud_density, 0.0, 1.0, "Dichte")
		assert_between(mood.cirrus_amount, 0.0, 1.0, "Schleierwolken")
		assert_true(mood.cloud_base >= 300.0, "Wolkenhöhe")
		assert_between(mood.rain, MoodVariator.MIN_RAIN, 1.0, "Regen")


func test_variator_keeps_rain_raining() -> void:
	var rainy := load("res://assets/environment/moods/leichter_regen.tres") as SkyMood
	var variator := MoodVariator.new()
	var rng := _rng(13)
	for i in 100:
		var mood := variator.varied(rainy, rng)
		assert_between(mood.rain, rainy.rain * 0.74, rainy.rain * 1.26, "Regenstärke bleibt nahe der Vorgabe")


func test_variator_turns_the_wind_all_around() -> void:
	var base := SkyMood.new()
	var variator := MoodVariator.new()
	var rng := _rng(17)
	var quadrants := {}
	for i in 200:
		var wind := variator.varied(base, rng).wind
		quadrants[Vector2i(signi(int(signf(wind.x))), signi(int(signf(wind.y))))] = true
	assert_true(quadrants.size() >= 4, "der Wind kommt aus jeder Richtung")


func test_variator_without_spread_returns_the_mood() -> void:
	var variator := MoodVariator.new()
	for property: Dictionary in variator.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and property["type"] == TYPE_FLOAT:
			variator.set(property["name"], 0.0)
	var base := load("res://assets/environment/moods/leichter_regen.tres") as SkyMood
	var mood := variator.varied(base, _rng(1))
	for value_name in SkyMood.blendable_names():
		var a: Variant = mood.get(value_name)
		var e: Variant = base.get(value_name)
		if a is Color:
			a = Vector3(a.r, a.g, a.b)
			e = Vector3(e.r, e.g, e.b)
		assert_almost(a, e, 0.0001, "ohne Streuung unverändert: %s" % value_name)
