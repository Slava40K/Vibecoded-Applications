extends "res://tests/framework/test_case.gd"
## Tageszeiten ohne Szene: Licht (Daylight), Tageszeit (TimeOfDay), Katalog
## (TimeOfDayCatalog), Abwandlung (DaylightVariator), Filter auf der
## Himmelsstimmung (DaylightFilter) und der mitgelieferte Katalog in
## assets/environment/daytime/. Spezifikation: HANDOFF.md, Abschnitt
## „Tageszeiten".

const CATALOG_PATH: String = "res://assets/environment/daytime/katalog.tres"
const SUN_PATH: String = "res://scenes/environment/sun.tscn"
const EXPECTED_IDS: Array[StringName] = [&"morgen", &"mittag", &"spaeter_nachmittag", &"abend"]


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _evening() -> Daylight:
	var light := Daylight.new()
	light.sun_elevation = 8.0
	light.sun_azimuth = 270.0
	light.sun_color = Color(1.0, 0.6, 0.3)
	light.sun_energy = 2.4
	light.shadow_opacity = 0.7
	light.exposure_scale = 1.6
	light.sky_energy_scale = 1.2
	light.haze_scale = 1.4
	light.ground_haze_scale = 1.5
	light.fog_density_scale = 0.5
	light.fog_tint = Color(0.5, 0.4, 0.2)
	light.fill_tint = Color(0.8, 0.6, 1.2)
	return light


func _time(id: StringName, weight: float, with_light: bool = true) -> TimeOfDay:
	var time := TimeOfDay.new()
	time.id = id
	time.title = String(id)
	time.light = Daylight.new() if with_light else null
	time.weight = weight
	return time


func _catalog(times: Array[TimeOfDay]) -> TimeOfDayCatalog:
	var catalog := TimeOfDayCatalog.new()
	catalog.times = times
	return catalog


func _shipped() -> TimeOfDayCatalog:
	return load(CATALOG_PATH) as TimeOfDayCatalog


## Vergleicht zwei Zahlen oder zwei Farben bis auf Rundung.
func _same(a: Variant, b: Variant) -> bool:
	if a is Color:
		return (a as Color).is_equal_approx(b)
	return is_equal_approx(a, b)


func test_direction_to_sun_follows_the_compass() -> void:
	assert_almost(SunLight.direction_to_sun(0.0, 0.0), Vector3(0, 0, -1), 0.0001, "0 Grad = Norden (−Z)")
	assert_almost(SunLight.direction_to_sun(0.0, 90.0), Vector3(1, 0, 0), 0.0001, "90 Grad = Osten (+X)")
	assert_almost(SunLight.direction_to_sun(0.0, 180.0), Vector3(0, 0, 1), 0.0001, "180 Grad = Süden (+Z)")
	assert_almost(SunLight.direction_to_sun(0.0, 270.0), Vector3(-1, 0, 0), 0.0001, "270 Grad = Westen (−X)")
	assert_almost(SunLight.direction_to_sun(90.0, 123.0), Vector3(0, 1, 0), 0.0001, "90 Grad hoch = Zenit")
	assert_almost(SunLight.direction_to_sun(30.0, 200.0).y, 0.5, 0.0001, "Höhe 30 Grad")
	assert_almost(SunLight.direction_to_sun(37.0, 311.0).length(), 1.0, 0.0001, "Länge 1")


func test_default_light_is_the_sun_of_the_shared_scene() -> void:
	var sun := (load(SUN_PATH) as PackedScene).instantiate() as SunLight
	var light := Daylight.new()
	assert_almost(sun.get_elevation_degrees(), light.sun_elevation, 0.05, "Höhe wie in sun.tscn")
	assert_almost(sun.get_azimuth_degrees(), light.sun_azimuth, 0.05, "Himmelsrichtung wie in sun.tscn")
	assert_almost(sun.light_energy, light.sun_energy, 0.0001, "Stärke wie in sun.tscn")
	assert_almost(sun.shadow_opacity, light.shadow_opacity, 0.0001, "Schatten wie in sun.tscn")
	assert_almost(Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b),
			Vector3(light.sun_color.r, light.sun_color.g, light.sun_color.b), 0.0001, "Farbe wie in sun.tscn")
	sun.free()


func test_blend_ends_equal_the_inputs() -> void:
	var a := Daylight.new()
	var b := _evening()
	for value_name in Daylight.blendable_names():
		assert_true(_same(a.blended(b, 0.0).get(value_name), a.get(value_name)), "Gewicht 0: %s" % value_name)
		assert_true(_same(a.blended(b, 1.0).get(value_name), b.get(value_name)), "Gewicht 1: %s" % value_name)
	assert_eq(a.blended(b, 7.0).sun_elevation, b.sun_elevation, "Gewicht wird begrenzt")


func test_blend_halfway_is_the_mean() -> void:
	var half := Daylight.new().blended(_evening(), 0.5)
	assert_almost(half.sun_elevation, 18.0, 0.0001, "Sonnenhöhe")
	assert_almost(half.sun_azimuth, 250.0, 0.001, "Himmelsrichtung")
	assert_almost(half.sun_energy, 2.0, 0.0001, "Stärke")
	assert_almost(half.sun_color.g, 0.72, 0.0001, "Farbe")
	assert_almost(half.exposure_scale, 1.3, 0.0001, "Belichtung")
	assert_almost(half.fill_tint.b, 1.1, 0.0001, "Farbfaktor des Aufhelllichts")


func test_blend_turns_the_sun_the_short_way() -> void:
	var east := Daylight.new()
	east.sun_azimuth = 20.0
	var west := Daylight.new()
	west.sun_azimuth = 340.0
	assert_almost(east.blended(west, 0.5).sun_azimuth, 0.0, 0.001, "über Norden, nicht über Süden")
	assert_almost(east.blended(west, 0.75).sun_azimuth, 350.0, 0.001, "bleibt zwischen 0 und 360")


func test_every_exported_value_is_blended() -> void:
	var names := Daylight.blendable_names()
	for value_name: StringName in [&"sun_elevation", &"sun_azimuth", &"sun_color", &"sun_energy", &"shadow_opacity",
			&"exposure_scale", &"sky_energy_scale", &"haze_scale", &"ground_haze_scale", &"fog_density_scale",
			&"fog_tint", &"fill_tint"]:
		assert_has(names, value_name, "%s wird überblendet" % value_name)


func test_copy_is_independent() -> void:
	var light := _evening()
	var copy := light.copy()
	copy.sun_elevation = 60.0
	copy.fog_tint = Color.BLACK
	assert_almost(light.sun_elevation, 8.0, 0.0001, "Vorlage bleibt")
	assert_almost(light.fog_tint.r, 0.5, 0.0001, "Farbe der Vorlage bleibt")


func test_catalog_finds_and_lists() -> void:
	var catalog := _catalog([_time(&"a", 1.0), _time(&"b", 1.0)])
	assert_eq(catalog.find(&"b").id, &"b", "Tageszeit über die Kennung")
	assert_null(catalog.find(&"x"), "unbekannte Kennung")
	assert_eq(catalog.ids(), [&"a", &"b"] as Array[StringName], "Kennungen in der Reihenfolge des Katalogs")


func test_empty_catalog_picks_nothing() -> void:
	assert_null(_catalog([]).pick_start(_rng(1)), "leerer Katalog")
	assert_null(_catalog([_time(&"a", 0.0)]).pick_start(_rng(1)), "nur Häufigkeit 0")
	assert_null(_catalog([_time(&"a", 1.0, false)]).pick_start(_rng(1)), "ohne Licht")


func test_start_follows_the_weights() -> void:
	var catalog := _catalog([_time(&"oft", 3.0), _time(&"selten", 1.0), _time(&"nie", 0.0), _time(&"leer", 5.0, false)])
	var rng := _rng(42)
	var counts := {&"oft": 0, &"selten": 0, &"nie": 0, &"leer": 0}
	for i in 4000:
		counts[catalog.pick_start(rng).id] += 1
	assert_eq(counts[&"nie"], 0, "Häufigkeit 0 kommt nie")
	assert_eq(counts[&"leer"], 0, "ohne Licht kommt nie")
	assert_between(float(counts[&"oft"]) / 4000.0, 0.72, 0.78, "drei Viertel der Starts")


func test_same_seed_picks_the_same_time() -> void:
	var catalog := _shipped()
	for seed_value in [1, 2, 3, 99]:
		assert_eq(catalog.pick_start(_rng(seed_value)).id, catalog.pick_start(_rng(seed_value)).id,
				"Startwert %d" % seed_value)


func test_next_after_walks_through_the_day() -> void:
	var a := _time(&"a", 1.0)
	var skipped := _time(&"ohne_licht", 1.0, false)
	var b := _time(&"b", 0.0)
	var catalog := _catalog([a, skipped, b])
	assert_eq(catalog.next_after(a), b, "die nächste mit Licht, auch mit Häufigkeit 0")
	assert_eq(catalog.next_after(b), a, "nach der letzten wieder die erste")
	assert_eq(catalog.next_after(null), a, "ohne aktuelle die erste")
	assert_eq(_catalog([a]).next_after(a), a, "allein bleibt sie")
	assert_null(_catalog([]).next_after(null), "leerer Katalog")


func test_shipped_catalog_has_the_four_times_in_order() -> void:
	var catalog := _shipped()
	assert_not_null(catalog, "Katalog lädt")
	assert_eq(catalog.ids(), EXPECTED_IDS, "Morgen, Mittag, später Nachmittag, Abend")
	for time in catalog.times:
		assert_true(time.is_pickable(), "%s kann gewürfelt werden" % time.id)
		assert_ne(time.title, "", "%s hat einen Namen" % time.id)
		assert_almost(time.weight, 1.0, 0.0001, "%s ist so häufig wie die anderen" % time.id)


func test_shipped_times_have_sane_light() -> void:
	var catalog := _shipped()
	for time in catalog.times:
		var light := time.light
		assert_between(light.sun_elevation, 5.0, 70.0, "%s: Sonne über dem Horizont" % time.id)
		assert_between(light.sun_azimuth, 0.0, 360.0, "%s: Himmelsrichtung" % time.id)
		assert_between(light.sun_energy, 1.0, 3.0, "%s: Stärke der Sonne" % time.id)
		assert_between(light.shadow_opacity, 0.6, 1.0, "%s: sichtbare Schatten" % time.id)
		assert_between(light.exposure_scale, 0.9, 1.8, "%s: Belichtung" % time.id)
		assert_between(light.fog_density_scale, 0.4, 2.0, "%s: Dunst" % time.id)
	var morning := catalog.find(&"morgen").light
	var noon := catalog.find(&"mittag").light
	var afternoon := catalog.find(&"spaeter_nachmittag").light
	var evening := catalog.find(&"abend").light
	assert_true(noon.sun_elevation > afternoon.sun_elevation, "mittags steht die Sonne am höchsten")
	assert_true(afternoon.sun_elevation > morning.sun_elevation, "morgens tiefer als am Nachmittag")
	assert_true(morning.sun_elevation > evening.sun_elevation, "abends am tiefsten")
	assert_true(morning.sun_azimuth < 180.0, "morgens steht die Sonne im Osten")
	assert_between(noon.sun_azimuth, 160.0, 200.0, "mittags im Süden")
	assert_true(evening.sun_azimuth > afternoon.sun_azimuth and evening.sun_azimuth < 300.0, "abends im Westen")
	assert_true(evening.sun_color.b < afternoon.sun_color.b, "abends röteres Licht")
	assert_true(noon.sun_color.b > afternoon.sun_color.b, "mittags weißeres Licht")
	assert_true(evening.exposure_scale > 1.2 and morning.exposure_scale > 1.1, "bei tiefer Sonne heller belichtet")
	assert_true(morning.ground_haze_scale > 1.2, "Morgendunst")


func test_late_afternoon_is_the_look_without_daytime() -> void:
	var afternoon := _shipped().find(&"spaeter_nachmittag").light
	var plain := Daylight.new()
	for value_name in Daylight.blendable_names():
		assert_eq(afternoon.get(value_name), plain.get(value_name), "%s wie ohne Tageszeit" % value_name)


func test_variator_stays_close_to_the_time() -> void:
	var variator := DaylightVariator.new()
	var light := _evening()
	var rng := _rng(7)
	var azimuths := {}
	for i in 200:
		var varied := variator.varied(light, rng)
		assert_between(varied.sun_azimuth, 260.0, 280.0, "Himmelsrichtung ±10 Grad")
		assert_between(varied.sun_elevation, 8.0 * 0.88, 8.0 * 1.12, "Sonnenhöhe ±12 %")
		assert_between(varied.sun_energy, 2.4 * 0.95, 2.4 * 1.05, "Stärke ±5 %")
		assert_almost(varied.exposure_scale, 1.6, 0.0001, "Belichtung bleibt")
		azimuths[snappedf(varied.sun_azimuth, 0.01)] = true
	assert_true(azimuths.size() > 150, "die Sonne steht fast jedes Mal woanders")
	assert_almost(light.sun_azimuth, 270.0, 0.0001, "Vorlage bleibt unverändert")


func test_variator_keeps_the_sun_above_the_horizon() -> void:
	var variator := DaylightVariator.new()
	variator.elevation_spread = 0.9
	var low := Daylight.new()
	low.sun_elevation = 4.0
	var high := Daylight.new()
	high.sun_elevation = 85.0
	var rng := _rng(3)
	for i in 200:
		assert_true(variator.varied(low, rng).sun_elevation >= DaylightVariator.MIN_ELEVATION, "nie unter 3 Grad")
		assert_true(variator.varied(high, rng).sun_elevation <= SunLight.MAX_ELEVATION, "nie über den Zenit")


func test_variator_without_spread_changes_nothing() -> void:
	var variator := DaylightVariator.new()
	variator.azimuth_spread = 0.0
	variator.elevation_spread = 0.0
	variator.energy_spread = 0.0
	var light := _evening()
	var varied := variator.varied(light, _rng(1))
	for value_name in Daylight.blendable_names():
		assert_eq(varied.get(value_name), light.get(value_name), "%s unverändert" % value_name)


func test_variator_wraps_the_azimuth() -> void:
	var variator := DaylightVariator.new()
	var north := Daylight.new()
	north.sun_azimuth = 355.0
	var rng := _rng(11)
	for i in 100:
		assert_between(variator.varied(north, rng).sun_azimuth, 0.0, 360.0, "bleibt zwischen 0 und 360")


func test_filter_scales_air_and_tints_ground() -> void:
	var mood := SkyMood.new()
	mood.sky_energy = 1.1
	mood.exposure = 1.0
	mood.haze = 2.0
	mood.ground_haze = 0.4
	mood.fog_density = 0.004
	mood.fog_color = Color(0.5, 0.5, 0.5)
	mood.fill_color = Color(0.5, 0.5, 0.25)
	var filter := DaylightFilter.new()
	filter.set_light(_evening())
	var shown := filter.filtered(mood)
	assert_almost(shown.exposure, 1.6, 0.0001, "Belichtung")
	assert_almost(shown.sky_energy, 1.32, 0.0001, "Helligkeit des Himmels")
	assert_almost(shown.haze, 2.8, 0.0001, "Dunst")
	assert_almost(shown.ground_haze, 0.6, 0.0001, "Bodendunst")
	assert_almost(shown.fog_density, 0.002, 0.00001, "Dunst über dem Gelände")
	assert_almost(Vector3(shown.fog_color.r, shown.fog_color.g, shown.fog_color.b), Vector3(0.25, 0.2, 0.1), 0.0001,
			"Farbe des Dunsts")
	assert_almost(Vector3(shown.fill_color.r, shown.fill_color.g, shown.fill_color.b), Vector3(0.4, 0.3, 0.3), 0.0001,
			"Farbe des Aufhelllichts")
	assert_almost(mood.haze, 2.0, 0.0001, "die Stimmung des Wetters bleibt unverändert")


func test_filter_leaves_the_weather_alone() -> void:
	var mood := SkyMood.new()
	mood.cloud_coverage = 0.93
	mood.cloud_density = 0.7
	mood.rain = 0.35
	mood.wind = Vector2(5.0, -2.0)
	mood.cloud_shadow_strength = 0.9
	mood.fill_amount = 0.3
	mood.fog_sky_affect = 0.25
	var filter := DaylightFilter.new()
	filter.set_light(_evening())
	var shown := filter.filtered(mood)
	for value_name: StringName in [&"cloud_coverage", &"cloud_density", &"cloud_erosion", &"cloud_base",
			&"cloud_thickness", &"cirrus_amount", &"rain", &"wind", &"cloud_shadow_strength", &"fill_amount",
			&"fog_sky_affect"]:
		assert_eq(shown.get(value_name), mood.get(value_name), "%s gehört dem Wetter" % value_name)


func test_filter_with_default_light_changes_nothing() -> void:
	var mood := load("res://assets/environment/moods/leichter_regen.tres") as SkyMood
	var shown := DaylightFilter.new().filtered(mood)
	for value_name in SkyMood.blendable_names():
		assert_eq(shown.get(value_name), mood.get(value_name), "%s unverändert" % value_name)


func test_filter_keeps_its_own_copy_of_the_light() -> void:
	var light := _evening()
	var filter := DaylightFilter.new()
	filter.set_light(light)
	light.exposure_scale = 4.0
	assert_almost(filter.filtered(SkyMood.new()).exposure, 1.6, 0.0001, "spätere Änderungen am Licht wirken nicht")


func test_abstract_filter_reports_an_error() -> void:
	allow_errors(1)
	var mood := SkyMood.new()
	assert_eq(SkyMoodFilter.new().filtered(mood), mood, "die Basis gibt die Stimmung unverändert zurück")
