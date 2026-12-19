extends "res://tests/framework/test_case.gd"
## Unit-Tests für die Schallausbreitung (scripts/audio/propagation/*) und die
## Warteschlange der verzögerten Klänge (DelayedSoundQueue).
##
## Spezifikation: Doc-Kommentare in sound_propagation.gd, acoustic_propagation.gd,
## instant_propagation.gd und delayed_sound_queue.gd.

var acoustic: AcousticPropagation


func before_each() -> void:
	acoustic = AcousticPropagation.new()


# ================================================================ SoundPropagation (Basis)

func test_base_class_is_abstract() -> void:
	assert_false((SoundPropagation as GDScript).can_instantiate(), "SoundPropagation ist abstrakt und nicht direkt erzeugbar")
	assert_true(acoustic is SoundPropagation, "AcousticPropagation ist eine SoundPropagation")
	assert_true(InstantPropagation.new() is SoundPropagation, "InstantPropagation ist eine SoundPropagation")


func test_silent_db_constant() -> void:
	assert_eq(SoundPropagation.SILENT_DB, -80.0, "stumm = -80 dB")


func test_gain_to_db() -> void:
	assert_almost(SoundPropagation.gain_to_db(1.0), 0.0, 0.0001, "Faktor 1 = 0 dB")
	assert_almost(SoundPropagation.gain_to_db(0.5), -6.0206, 0.001, "Faktor 0,5 = -6 dB")
	assert_eq(SoundPropagation.gain_to_db(0.0), SoundPropagation.SILENT_DB, "Faktor 0 = stumm")
	assert_eq(SoundPropagation.gain_to_db(-0.5), SoundPropagation.SILENT_DB, "negativer Faktor = stumm (kein NaN)")
	assert_true(SoundPropagation.gain_to_db(0.01) > SoundPropagation.SILENT_DB, "Faktor 0,01 (-40 dB) ist noch hörbar")
	for gain: float in [0.0, 0.0005, 0.001, 0.002, 0.1, 1.0]:
		var db := SoundPropagation.gain_to_db(gain)
		assert_false(is_nan(db) or is_inf(db), "gain_to_db(%s) ist endlich" % gain)
		assert_true(db >= SoundPropagation.SILENT_DB, "gain_to_db(%s) nie leiser als SILENT_DB" % gain)


# ================================================================ AcousticPropagation: Laufzeit

func test_acoustic_defaults() -> void:
	assert_eq(acoustic.speed_of_sound, 343.0, "Schallgeschwindigkeit 343 m/s")
	assert_eq(acoustic.delay_threshold, 25.0, "Verzögerung ab 25 m")
	assert_true(acoustic.far_blend_start < acoustic.near_fade_end, "Überblendung hat positive Länge")


func test_acoustic_delay_is_distance_over_speed() -> void:
	for d: float in [30.0, 100.0, 343.0, 500.0, 800.0]:
		assert_almost(acoustic.get_delay(d), d / 343.0, 0.0001, "Laufzeit bei %d m" % int(d))
	assert_almost(acoustic.get_delay(343.0), 1.0, 0.0001, "343 m = 1 s")
	assert_true(acoustic.get_delay(400.0) > 1.0, "Schuss in 400 m erst nach über einer Sekunde (Doc-Kommentar)")


func test_acoustic_delay_zero_below_threshold() -> void:
	assert_eq(acoustic.get_delay(0.0), 0.0, "0 m")
	assert_eq(acoustic.get_delay(10.0), 0.0, "10 m")
	assert_eq(acoustic.get_delay(25.0), 0.0, "genau an der Schwelle noch keine Verzögerung")
	assert_true(acoustic.get_delay(25.01) > 0.07, "knapp über der Schwelle volle Laufzeit")


func test_acoustic_delay_monotonic() -> void:
	var last := -1.0
	for i in 200:
		var d := float(i) * 5.0
		var delay := acoustic.get_delay(d)
		assert_true(delay >= last, "Laufzeit wächst mit der Entfernung (bei %d m)" % int(d))
		last = delay


func test_acoustic_delay_follows_configured_speed() -> void:
	acoustic.speed_of_sound = 100.0
	acoustic.delay_threshold = 0.0
	assert_almost(acoustic.get_delay(50.0), 0.5, 0.0001, "50 m bei 100 m/s")


# ================================================================ AcousticPropagation: Schichten

func test_acoustic_near_layer_full_when_close() -> void:
	for d: float in [0.0, 5.0, 39.9, 40.0]:
		assert_almost(acoustic.get_near_gain_db(d), 0.0, 0.001, "nahe Schicht voll bei %s m" % d)
		assert_eq(acoustic.get_far_gain_db(d), SoundPropagation.SILENT_DB, "ferne Schicht stumm bei %s m" % d)


func test_acoustic_far_layer_full_when_distant() -> void:
	for d: float in [220.0, 300.0, 500.0, 800.0]:
		assert_almost(acoustic.get_far_gain_db(d), 0.0, 0.001, "ferne Schicht voll bei %s m" % d)
		assert_eq(acoustic.get_near_gain_db(d), SoundPropagation.SILENT_DB, "nahe Schicht stumm bei %s m" % d)


func test_acoustic_crossfade_is_equal_power() -> void:
	var d := 41.0
	while d < 220.0:
		var near := db_to_linear(acoustic.get_near_gain_db(d))
		var far := db_to_linear(acoustic.get_far_gain_db(d))
		if acoustic.get_near_gain_db(d) > SoundPropagation.SILENT_DB and acoustic.get_far_gain_db(d) > SoundPropagation.SILENT_DB:
			assert_almost(near * near + far * far, 1.0, 0.001, "gleiche Gesamtleistung bei %s m" % d)
		d += 3.0


func test_acoustic_crossfade_midpoint() -> void:
	var mid := (acoustic.far_blend_start + acoustic.near_fade_end) * 0.5
	assert_almost(acoustic.get_near_gain_db(mid), -3.0103, 0.01, "Mitte: nahe Schicht -3 dB")
	assert_almost(acoustic.get_far_gain_db(mid), -3.0103, 0.01, "Mitte: ferne Schicht -3 dB")


func test_acoustic_crossfade_monotonic() -> void:
	var last_near := 1.0
	var last_far := -100.0
	for i in 81:
		var d := float(i) * 5.0
		var near := acoustic.get_near_gain_db(d)
		var far := acoustic.get_far_gain_db(d)
		assert_true(near <= last_near + 0.0001, "nahe Schicht wird mit der Entfernung nie lauter (%d m)" % int(d))
		assert_true(far >= last_far - 0.0001, "ferne Schicht wird mit der Entfernung nie leiser (%d m)" % int(d))
		assert_true(near <= 0.0001 and far <= 0.0001, "Ausbreitung verstärkt nie (%d m)" % int(d))
		last_near = near
		last_far = far


func test_acoustic_always_at_least_one_layer_audible() -> void:
	for i in 161:
		var d := float(i) * 5.0
		var near := acoustic.get_near_gain_db(d)
		var far := acoustic.get_far_gain_db(d)
		assert_true(maxf(near, far) >= -3.02, "bei %d m ist mindestens eine Schicht mit -3 dB oder lauter zu hören" % int(d))


func test_acoustic_blend_follows_configured_range() -> void:
	acoustic.far_blend_start = 10.0
	acoustic.near_fade_end = 20.0
	assert_eq(acoustic.get_far_gain_db(10.0), SoundPropagation.SILENT_DB, "ferne Schicht setzt erst nach far_blend_start ein")
	assert_almost(acoustic.get_far_gain_db(20.0), 0.0, 0.001, "ferne Schicht voll ab near_fade_end")
	assert_eq(acoustic.get_near_gain_db(20.0), SoundPropagation.SILENT_DB, "nahe Schicht ab near_fade_end ausgeblendet")


# ================================================================ InstantPropagation

func test_instant_propagation() -> void:
	var instant := InstantPropagation.new()
	for d: float in [0.0, 30.0, 400.0, 5000.0]:
		assert_eq(instant.get_delay(d), 0.0, "keine Verzögerung bei %s m" % d)
		assert_eq(instant.get_near_gain_db(d), 0.0, "nahe Schicht immer voll bei %s m" % d)
		assert_eq(instant.get_far_gain_db(d), SoundPropagation.SILENT_DB, "ferne Schicht nie bei %s m" % d)


# ================================================================ DelayedSoundQueue

func _cue() -> SoundCue:
	return SoundCue.new()


func test_queue_starts_empty() -> void:
	var queue := DelayedSoundQueue.new()
	assert_eq(queue.size(), 0, "leer")
	assert_eq(queue.pop_due().size(), 0, "nichts fällig")


func test_queue_holds_entries_until_due() -> void:
	var queue := DelayedSoundQueue.new()
	queue.push(_cue(), Vector3.ZERO, 0.0, 60.0)
	assert_eq(queue.size(), 1, "ein Eintrag wartet")
	assert_eq(queue.pop_due().size(), 0, "Klang in 60 s ist noch nicht fällig")
	assert_eq(queue.size(), 1, "Eintrag bleibt in der Schlange")


func test_queue_releases_due_entries_with_data() -> void:
	var queue := DelayedSoundQueue.new()
	var cue := _cue()
	queue.push(cue, Vector3(1, 2, 3), -4.5, 0.0)
	var due := queue.pop_due()
	assert_eq(due.size(), 1, "Verzögerung 0 ist sofort fällig")
	assert_eq(queue.size(), 0, "entnommen")
	if due.size() == 1:
		assert_eq(due[0].cue, cue, "Cue bleibt erhalten")
		assert_eq(due[0].position, Vector3(1, 2, 3), "Position bleibt erhalten")
		assert_eq(due[0].extra_db, -4.5, "Zusatzlautstärke bleibt erhalten")
	assert_eq(queue.pop_due().size(), 0, "jeder Eintrag wird nur einmal geliefert")


func test_queue_entry_becomes_due_after_delay() -> void:
	var queue := DelayedSoundQueue.new()
	queue.push(_cue(), Vector3.ZERO, 0.0, 0.2)
	assert_eq(queue.pop_due().size(), 0, "nach 0 ms noch nicht fällig")
	OS.delay_msec(260)
	assert_eq(queue.pop_due().size(), 1, "nach 260 ms ist ein 200-ms-Eintrag fällig")


func test_queue_sorted_by_due_time() -> void:
	var queue := DelayedSoundQueue.new()
	var a := _cue()
	var b := _cue()
	var c := _cue()
	queue.push(c, Vector3.ZERO, 0.0, 0.06)
	queue.push(a, Vector3.ZERO, 0.0, 0.0)
	queue.push(b, Vector3.ZERO, 0.0, 0.03)
	queue.push(_cue(), Vector3.ZERO, 0.0, 60.0)
	OS.delay_msec(100)
	var due := queue.pop_due()
	assert_eq(due.size(), 3, "drei fällige Einträge, der späte bleibt")
	if due.size() == 3:
		assert_eq(due[0].cue, a, "frühester zuerst")
		assert_eq(due[1].cue, b, "dann der mittlere")
		assert_eq(due[2].cue, c, "dann der späteste")
		assert_true(due[0].due_msec <= due[1].due_msec and due[1].due_msec <= due[2].due_msec, "zeitliche Reihenfolge")
	assert_eq(queue.size(), 1, "der 60-s-Eintrag wartet weiter")


func test_queue_keeps_insertion_order_for_equal_time() -> void:
	var queue := DelayedSoundQueue.new()
	var cues: Array[SoundCue] = []
	for i in 6:
		cues.append(_cue())
		queue.push(cues[i], Vector3.ZERO, 0.0, 0.0)
	# Gleiche Startzeit erzwingen, falls zwischen zwei push() eine Millisekunde umsprang.
	for entry in queue._entries:
		entry.due_msec = 0
	var due := queue.pop_due()
	assert_eq(due.size(), 6, "alle fällig")
	for i in mini(due.size(), 6):
		assert_eq(due[i].cue, cues[i], "Eintrag %d in Einreihungsreihenfolge" % i)


func test_queue_clear() -> void:
	var queue := DelayedSoundQueue.new()
	for i in 5:
		queue.push(_cue(), Vector3.ZERO, 0.0, float(i))
	queue.clear()
	assert_eq(queue.size(), 0, "geleert")
	assert_eq(queue.pop_due().size(), 0, "nichts mehr fällig")


func test_queue_many_entries() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var queue := DelayedSoundQueue.new()
	for i in 300:
		queue.push(_cue(), Vector3.ZERO, 0.0, rng.randf_range(10.0, 20.0))
	assert_eq(queue.size(), 300, "300 Einträge (MG-Feuerstöße)")
	var last := 0
	for entry in queue._entries:
		assert_true(entry.due_msec >= last, "Schlange bleibt aufsteigend sortiert")
		last = entry.due_msec
	assert_eq(queue.pop_due().size(), 0, "keiner ist vor 10 s fällig")
