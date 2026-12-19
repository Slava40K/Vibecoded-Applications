extends "res://tests/framework/test_case.gd"
## Unit-Tests für das Bus-Layout (default_bus_layout.tres) und den Namensraum AudioBuses.
##
## Spezifikation: HANDOFF.md ("Busse: Master, Waffen, Stimmen, Umgebung, Musik,
## Oberfläche") und Doc-Kommentar von AudioBuses ("Master (Limiter) ← Waffen
## (Kompressor), Stimmen (Hochpass), Umgebung, Musik, Oberflaeche, Innenhall
## (nur Hall)"; Namen in ASCII).

const LAYOUT_PATH: String = "res://default_bus_layout.tres"
const GAME_BUSES: Array[StringName] = [&"Waffen", &"Stimmen", &"Umgebung", &"Musik", &"Oberflaeche", &"Innenhall"]

## Lautstärken vor dem Test (dB), damit kein Test die Abmischung verstellt.
var _saved_db: Dictionary = {}


func before_each() -> void:
	_saved_db.clear()
	for i in AudioServer.bus_count:
		_saved_db[i] = AudioServer.get_bus_volume_db(i)


func after_each() -> void:
	for i: int in _saved_db:
		if i < AudioServer.bus_count:
			AudioServer.set_bus_volume_db(i, _saved_db[i])


func _effect_classes(bus: StringName) -> Array[String]:
	var result: Array[String] = []
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return result
	for e in AudioServer.get_bus_effect_count(index):
		if AudioServer.is_bus_effect_enabled(index, e):
			result.append(AudioServer.get_bus_effect(index, e).get_class())
	return result


# ================================================================ Layout

func test_layout_file_is_project_default_and_loads() -> void:
	assert_eq(String(ProjectSettings.get_setting("audio/buses/default_bus_layout", LAYOUT_PATH)), LAYOUT_PATH, "Projekt nutzt default_bus_layout.tres")
	var layout := load(LAYOUT_PATH) as AudioBusLayout
	assert_not_null(layout, "default_bus_layout.tres lädt als AudioBusLayout")


func test_constants_match_contract_names() -> void:
	assert_eq(AudioBuses.MASTER, &"Master", "Master")
	assert_eq(AudioBuses.WEAPONS, &"Waffen", "Waffen")
	assert_eq(AudioBuses.VOICES, &"Stimmen", "Stimmen")
	assert_eq(AudioBuses.AMBIENCE, &"Umgebung", "Umgebung")
	assert_eq(AudioBuses.MUSIC, &"Musik", "Musik")
	assert_eq(AudioBuses.UI, &"Oberflaeche", "Oberflaeche (ASCII)")
	assert_eq(AudioBuses.INTERIOR, &"Innenhall", "Innenhall")


func test_all_buses_exist() -> void:
	assert_eq(AudioServer.get_bus_name(0), "Master", "Bus 0 ist der Master")
	for bus: StringName in [AudioBuses.MASTER, AudioBuses.WEAPONS, AudioBuses.VOICES, AudioBuses.AMBIENCE,
			AudioBuses.MUSIC, AudioBuses.UI, AudioBuses.INTERIOR]:
		assert_true(AudioServer.get_bus_index(bus) >= 0, "Bus '%s' existiert im geladenen Layout" % bus)
		assert_true(AudioBuses.exists(bus), "AudioBuses.exists('%s')" % bus)
	assert_eq(AudioServer.bus_count, 7, "genau die sieben beschriebenen Busse")


func test_bus_names_are_ascii() -> void:
	for i in AudioServer.bus_count:
		var bus_name := AudioServer.get_bus_name(i)
		assert_eq(bus_name.to_ascii_buffer().get_string_from_ascii(), bus_name, "Busname '%s' ist ASCII" % bus_name)
		assert_eq(bus_name.to_utf8_buffer().size(), bus_name.length(), "Busname '%s' ohne Umlaute" % bus_name)


func test_every_game_bus_sends_to_master() -> void:
	for bus in GAME_BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			fail("Bus '%s' fehlt" % bus)
			continue
		assert_eq(AudioServer.get_bus_send(index), &"Master", "'%s' mündet in den Master" % bus)


func test_no_bus_muted_soloed_or_bypassed() -> void:
	for i in AudioServer.bus_count:
		var bus_name := AudioServer.get_bus_name(i)
		assert_false(AudioServer.is_bus_mute(i), "'%s' nicht stumm" % bus_name)
		assert_false(AudioServer.is_bus_solo(i), "'%s' nicht solo" % bus_name)
		assert_false(AudioServer.is_bus_bypassing_effects(i), "'%s' Effekte aktiv" % bus_name)


func test_no_bus_boosts_volume() -> void:
	var layout := load(LAYOUT_PATH) as AudioBusLayout
	assert_not_null(layout, "Layout lädt")
	if layout == null:
		return
	for i in AudioServer.bus_count:
		var db: float = layout.get("bus/%d/volume_db" % i)
		assert_true(db <= 0.0, "Bus '%s' hebt nicht an (%.1f dB): keine übersteuerten Sounds" % [layout.get("bus/%d/name" % i), db])
		assert_true(db > -30.0, "Bus '%s' ist nicht praktisch stumm (%.1f dB)" % [layout.get("bus/%d/name" % i), db])
	assert_eq(float(layout.get("bus/0/volume_db")), 0.0, "Master auf 0 dB")


func test_bus_effects() -> void:
	assert_has(_effect_classes(AudioBuses.MASTER), "AudioEffectHardLimiter", "Master: Limiter gegen Übersteuern")
	assert_has(_effect_classes(AudioBuses.WEAPONS), "AudioEffectCompressor", "Waffen: Kompressor")
	assert_has(_effect_classes(AudioBuses.VOICES), "AudioEffectHighPassFilter", "Stimmen: Hochpass")
	assert_has(_effect_classes(AudioBuses.INTERIOR), "AudioEffectReverb", "Innenhall: Hall")
	assert_eq(_effect_classes(AudioBuses.AMBIENCE).size(), 0, "Umgebung: keine Effekte")
	assert_eq(_effect_classes(AudioBuses.MUSIC).size(), 0, "Musik: keine Effekte")
	assert_eq(_effect_classes(AudioBuses.UI).size(), 0, "Oberflaeche: keine Effekte")


func test_master_limiter_below_full_scale() -> void:
	var index := AudioServer.get_bus_index(AudioBuses.MASTER)
	var limiter: AudioEffectHardLimiter = null
	for e in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, e) is AudioEffectHardLimiter:
			limiter = AudioServer.get_bus_effect(index, e)
	assert_not_null(limiter, "Limiter auf dem Master")
	if limiter:
		assert_true(limiter.ceiling_db < 0.0, "Limiter begrenzt unter 0 dBFS (%.2f dB)" % limiter.ceiling_db)
		assert_true(limiter.ceiling_db >= -3.0, "Limiter schneidet nicht unnötig viel Pegel weg")


func test_interior_reverb_is_wet_only() -> void:
	var index := AudioServer.get_bus_index(AudioBuses.INTERIOR)
	var reverb: AudioEffectReverb = null
	for e in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, e) is AudioEffectReverb:
			reverb = AudioServer.get_bus_effect(index, e)
	assert_not_null(reverb, "Hall auf dem Innenhall-Bus")
	if reverb:
		assert_eq(reverb.dry, 0.0, "reiner Hallanteil (dry = 0)")
		assert_true(reverb.wet > 0.0, "Hallanteil hörbar")


# ================================================================ AudioBuses (Hilfsmethoden)

func test_exists_unknown_bus() -> void:
	assert_false(AudioBuses.exists(&"GibtEsNicht"), "unbekannter Bus")
	assert_false(AudioBuses.exists(&"Oberfläche"), "Name mit Umlaut ist nicht der Bus (ASCII-Regel)")
	assert_false(AudioBuses.exists(&""), "leerer Name")


func test_volume_round_trip() -> void:
	AudioBuses.set_volume_linear(AudioBuses.MUSIC, 0.5)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.MUSIC), 0.5, 0.0001, "0,5 gesetzt und gelesen")
	assert_almost(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioBuses.MUSIC)), -6.0206, 0.001, "0,5 linear = -6 dB")
	AudioBuses.set_volume_linear(AudioBuses.MUSIC, 1.0)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.MUSIC), 1.0, 0.0001, "1 = unverändert")
	assert_almost(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioBuses.MUSIC)), 0.0, 0.001, "1 linear = 0 dB")


func test_volume_zero_is_silent() -> void:
	AudioBuses.set_volume_linear(AudioBuses.UI, 0.0)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.UI), 0.0, 0.0001, "0 = stumm")


func test_volume_negative_is_clamped() -> void:
	AudioBuses.set_volume_linear(AudioBuses.UI, -3.0)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.UI), 0.0, 0.0001, "negativer Wert wird auf 0 begrenzt")


func test_volume_upper_limit() -> void:
	AudioBuses.set_volume_linear(AudioBuses.UI, 50.0)
	assert_true(AudioBuses.get_volume_linear(AudioBuses.UI) <= 2.0001, "extreme Werte werden begrenzt (höchstens Faktor 2)")


func test_volume_changes_only_the_named_bus() -> void:
	var before := AudioBuses.get_volume_linear(AudioBuses.WEAPONS)
	AudioBuses.set_volume_linear(AudioBuses.VOICES, 0.25)
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.WEAPONS), before, 0.0001, "anderer Bus bleibt unverändert")
	assert_almost(AudioBuses.get_volume_linear(AudioBuses.VOICES), 0.25, 0.0001, "gemeinter Bus geändert")


func test_unknown_bus_is_ignored_without_error() -> void:
	var before: Array[float] = []
	for i in AudioServer.bus_count:
		before.append(AudioServer.get_bus_volume_db(i))
	AudioBuses.set_volume_linear(&"GibtEsNicht", 0.1)   # nur eine Warnung, kein Fehler
	for i in AudioServer.bus_count:
		assert_almost(AudioServer.get_bus_volume_db(i), before[i], 0.0001, "Bus %d unverändert" % i)
	assert_eq(AudioBuses.get_volume_linear(&"GibtEsNicht"), 0.0, "unbekannter Bus liefert Lautstärke 0")
