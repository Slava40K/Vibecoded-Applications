extends "res://tests/framework/integration_case.gd"
## Runde 6: Spielmodus "Flagge halten" ohne Karte.
## [CapturePoint] (Eroberung, umkämpft, neutralisieren, Zählung echter Soldaten),
## [ConquestRules] (Punkte, Sieg nach Punkten oder durch Ausschalten) und die
## Anzeige [ObjectiveHud]. Spezifikation: Klassenbeschreibungen in
## scripts/objectives und HELP_TEXT ("allein im Umkreis von 15 m", seit 21.12.2026
## drei Flaggen und 500 Siegpunkte).

var _point: CapturePoint
var _rules: ConquestRules
var _hud: ObjectiveHud


func after_each() -> void:
	get_tree().paused = false
	for node: Node in [_hud, _rules, _point]:
		if is_instance_valid(node):
			node.free()
	_hud = null
	_rules = null
	_point = null
	await super.after_each()


## Flagge an [param position]. Mit [param counting] = false zählt sie nicht
## selbst (für Rechenprüfungen über set_present/advance).
func _flag(position: Vector3 = Vector3.ZERO, counting: bool = false) -> CapturePoint:
	_point = CapturePoint.new()
	sandbox.add_child(_point)
	_point.global_position = position
	_point.set_physics_process(counting)
	return _point


func _rules_node(score_to_win: float = 300.0) -> ConquestRules:
	_rules = ConquestRules.new()
	_rules.score_to_win = score_to_win
	sandbox.add_child(_rules)
	return _rules


## Lässt nur [param germans] Deutsche und [param soviets] Sowjets für
## [param seconds] Sekunden zählen.
func _hold(germans: int, soviets: int, seconds: float) -> void:
	_point.set_present(germans, soviets)
	_point.advance(seconds)


# --- CapturePoint: Grundzustand und Radius ---------------------------------------

func test_flag_starts_neutral_and_uncontested() -> void:
	var p := _flag()
	assert_eq(p.get_owner_faction(), CapturePoint.NEUTRAL, "neutral")
	assert_eq(p.get_control(), 0.0, "Kontrolle 0")
	assert_false(p.is_contested(), "nicht umkämpft")
	assert_eq(p.radius, 15.0, "Radius 15 m (Hilfetext)")
	assert_eq(p.capture_time, 20.0, "20 s mit einem Soldaten")
	assert_true(p.is_in_group(&"capture_points"), "in der Gruppe capture_points")


func test_contains_respects_radius_and_height() -> void:
	var p := _flag(Vector3(10, 0, 10))
	assert_true(p.contains(Vector3(10, 0, 10)), "Mitte")
	assert_true(p.contains(Vector3(10 + 14.9, 0, 10)), "knapp im Radius")
	assert_false(p.contains(Vector3(10 + 15.1, 0, 10)), "knapp außerhalb")
	assert_true(p.contains(Vector3(10 + 10, 0, 10 + 10)), "diagonal 14.1 m")
	assert_false(p.contains(Vector3(10 + 11, 0, 10 + 11)), "diagonal 15.6 m")
	assert_true(p.contains(Vector3(10, CapturePoint.MAX_HEIGHT_DIFFERENCE - 0.1, 10)), "Höhe knapp erlaubt")
	assert_false(p.contains(Vector3(10, CapturePoint.MAX_HEIGHT_DIFFERENCE + 0.1, 10)), "zu hoch (Stockwerk/Hang)")
	assert_false(p.contains(Vector3(10, -CapturePoint.MAX_HEIGHT_DIFFERENCE - 0.1, 10)), "zu tief")


# --- CapturePoint: Eroberung ----------------------------------------------------------

func test_one_soldier_captures_in_capture_time() -> void:
	var p := _flag()
	_hold(1, 0, 19.9)
	assert_eq(p.get_owner_faction(), CapturePoint.NEUTRAL, "nach 19.9 s noch neutral")
	assert_almost(p.get_control(), 0.995, 0.001, "Kontrolle wächst gleichmäßig")
	_hold(1, 0, 0.2)
	assert_eq(p.get_owner_faction(), Faction.Id.GERMAN, "nach 20 s deutsch")
	assert_eq(p.get_control(), 1.0, "Kontrolle begrenzt auf +1")


func test_soviets_capture_towards_minus_one() -> void:
	var p := _flag()
	_hold(0, 1, 10.0)
	assert_almost(p.get_control(), -0.5, 0.001, "halbe Zeit = halbe Kontrolle (negativ)")
	_hold(0, 1, 30.0)
	assert_eq(p.get_owner_faction(), Faction.Id.SOVIET, "sowjetisch")
	assert_eq(p.get_control(), -1.0, "begrenzt auf −1")


func test_more_capturers_are_faster_up_to_max() -> void:
	var p := _flag()
	var speed_of := func(count: int) -> float:
		p._control = 0.0
		p._owner = CapturePoint.NEUTRAL
		_hold(count, 0, 1.0)
		return p.get_control()
	var one: float = speed_of.call(1)
	var two: float = speed_of.call(2)
	var four: float = speed_of.call(CapturePoint.MAX_CAPTURERS)
	var many: float = speed_of.call(CapturePoint.MAX_CAPTURERS + 6)
	assert_almost(one, 1.0 / 20.0, 0.0001, "ein Soldat: 1/20 je Sekunde")
	assert_almost(two, (1.0 + CapturePoint.EXTRA_CAPTURER_SPEED) / 20.0, 0.0001, "zwei: +25 %")
	assert_almost(four, (1.0 + CapturePoint.EXTRA_CAPTURER_SPEED * 3) / 20.0, 0.0001, "vier: +75 %")
	assert_almost(many, four, 0.0001, "mehr als vier beschleunigen nicht weiter")


func test_nobody_present_changes_nothing() -> void:
	var p := _flag()
	_hold(1, 0, 8.0)
	var contested := watch(p.contested_changed)
	_hold(0, 0, 60.0)
	assert_almost(p.get_control(), 0.4, 0.0001, "Fortschritt bleibt stehen, kein Verfall")
	assert_eq(p.get_owner_faction(), CapturePoint.NEUTRAL, "weiter neutral")
	assert_eq(contested.count, 0, "kein Umkämpft-Signal")


func test_contested_flag_freezes_control() -> void:
	var p := _flag()
	_hold(2, 0, 6.0)
	var before := p.get_control()
	var contested := watch(p.contested_changed)
	var global := watch(GameEvents.flag_contested)
	_hold(3, 1, 30.0)
	assert_true(p.is_contested(), "beide da: umkämpft")
	assert_eq(p.get_control(), before, "Kontrolle steht still, auch bei Überzahl")
	_hold(3, 1, 5.0)
	assert_eq(contested.count, 1, "Signal nur beim Wechsel")
	assert_eq(contested.args[0], [true], "umkämpft = true")
	assert_eq(global.count, 1, "GameEvents.flag_contested einmal")
	assert_eq(global.args[0][0], true, "GameEvents: umkämpft")
	assert_eq(global.args[0][1], p.global_position, "GameEvents: Ort der Flagge")
	_hold(3, 0, 1.0)
	assert_false(p.is_contested(), "Gegner weg: nicht mehr umkämpft")
	assert_eq(contested.args[-1], [false], "Signal false beim Ende")
	assert_true(p.get_control() > before, "Kontrolle läuft wieder")


func test_enemy_flag_is_neutralised_before_it_is_taken() -> void:
	var p := _flag()
	_hold(1, 0, 20.0)
	assert_eq(p.get_owner_faction(), Faction.Id.GERMAN, "Vorbedingung: deutsch")
	var owner := watch(p.owner_changed)
	var captured := watch(GameEvents.flag_captured)
	_hold(0, 1, 10.0)
	assert_eq(p.get_owner_faction(), Faction.Id.GERMAN, "halb heruntergeholt: noch deutsch")
	_hold(0, 1, 10.1)
	assert_eq(p.get_owner_faction(), CapturePoint.NEUTRAL, "über 0: neutralisiert")
	_hold(0, 1, 19.0)
	assert_eq(p.get_owner_faction(), CapturePoint.NEUTRAL, "noch nicht ganz sowjetisch")
	_hold(0, 1, 1.0)
	assert_eq(p.get_owner_faction(), Faction.Id.SOVIET, "nach 40 s sowjetisch")
	assert_eq(owner.args, [[CapturePoint.NEUTRAL], [Faction.Id.SOVIET]], "owner_changed: erst neutral, dann sowjetisch")
	assert_eq(captured.count, 2, "GameEvents.flag_captured je Wechsel")
	assert_eq(captured.args[0][0], CapturePoint.NEUTRAL, "GameEvents: −1 beim Neutralisieren")
	assert_eq(captured.args[1][0], Faction.Id.SOVIET, "GameEvents: sowjetisch")


func test_owner_keeps_flag_when_attack_is_repelled() -> void:
	var p := _flag()
	_hold(1, 0, 20.0)
	var owner := watch(p.owner_changed)
	_hold(0, 2, 6.0)
	assert_true(p.get_control() > 0.0 and p.get_control() < 1.0, "angeknabbert")
	_hold(1, 0, 60.0)
	assert_eq(p.get_owner_faction(), Faction.Id.GERMAN, "bleibt deutsch")
	assert_eq(p.get_control(), 1.0, "wieder ganz oben")
	assert_eq(owner.count, 0, "kein Halterwechsel gemeldet")


func test_flag_visual_follows_control() -> void:
	var p := _flag()
	var visual: Node3D = p._visual
	assert_true(visual.has_method(&"set_owner_faction") and visual.has_method(&"set_progress"),
		"Optik aus flag.tscn erfüllt den Vertrag")
	_hold(0, 1, 30.0)
	assert_eq(visual.get(&"_owner_faction"), Faction.Id.SOVIET, "Optik kennt den Halter")
	assert_eq(visual.get(&"_control"), -1.0, "Optik kennt den Fortschritt")


# --- CapturePoint: Zählung echter Soldaten --------------------------------------------

func test_counts_only_living_soldiers_inside_radius() -> void:
	var p := _flag(Vector3(0, 0, 0), true)
	var inside := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 5))
	var edge := lone_soldier(Faction.Id.GERMAN, Vector3(14, 0, 0))
	var outside := lone_soldier(Faction.Id.SOVIET, Vector3(16, 0, 0))
	var dead := lone_soldier(Faction.Id.SOVIET, Vector3(-3, 0, 0))
	kill(dead)
	await wait_seconds(0.6)
	assert_eq(p.get_present(Faction.Id.GERMAN), 2, "zwei Deutsche im Radius")
	assert_eq(p.get_present(Faction.Id.SOVIET), 0, "außerhalb und gefallen zählen nicht")
	assert_false(p.is_contested(), "nicht umkämpft")
	assert_true(p.get_control() > 0.0, "Kontrolle wandert zu den Deutschen")
	assert_true(is_instance_valid(inside) and is_instance_valid(edge) and is_instance_valid(outside), "Soldaten leben")


func test_flag_on_higher_floor_ignores_soldiers_below() -> void:
	var p := _flag(Vector3(0, CapturePoint.MAX_HEIGHT_DIFFERENCE + 1.0, 0), true)
	lone_soldier(Faction.Id.GERMAN, Vector3(2, 0, 0))
	await wait_seconds(0.6)
	assert_eq(p.get_present(Faction.Id.GERMAN), 0, "7 m tiefer zählt nicht")
	assert_eq(p.get_control(), 0.0, "keine Kontrolle")


func test_real_time_capture_rate() -> void:
	var p := _flag(Vector3(0, 0, 0), true)
	lone_soldier(Faction.Id.SOVIET, Vector3(3, 0, 0))
	await wait_seconds(4.0)
	# 4 s mit einem Soldaten = 4/20 (± ein Takt von 0,25 s).
	assert_between(-p.get_control(), 0.18, 0.22, "Kontrolle nach 4 s: %.3f" % p.get_control())


func test_both_factions_inside_contest_the_flag() -> void:
	var p := _flag(Vector3(0, 0, 0), true)
	lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 0))
	lone_soldier(Faction.Id.SOVIET, Vector3(-5, 0, 0))
	await wait_seconds(1.0)
	assert_true(p.is_contested(), "umkämpft")
	assert_eq(p.get_control(), 0.0, "keine Kontrolle")


# --- ConquestRules ----------------------------------------------------------------------

func test_score_ends_match_once_at_score_to_win() -> void:
	var rules := _rules_node(10.0)
	var ended := watch(rules.match_ended)
	var global := watch(GameEvents.match_ended)
	rules.add_score(Faction.Id.SOVIET, 9.5)
	assert_false(rules.is_over(), "9.5 von 10: läuft")
	assert_eq(rules.get_winner(), -1, "kein Sieger")
	rules.add_score(Faction.Id.SOVIET, 3.0)
	assert_true(rules.is_over(), "Ziel erreicht")
	assert_eq(rules.get_winner(), Faction.Id.SOVIET, "Sowjets gewinnen")
	assert_eq(rules.get_score(Faction.Id.SOVIET), 10.0, "Punkte begrenzt auf das Ziel")
	assert_eq(ended.args, [[Faction.Id.SOVIET, &"score"]], "match_ended mit Grund score")
	assert_eq(global.count, 1, "GameEvents.match_ended einmal")
	rules.add_score(Faction.Id.GERMAN, 50.0)
	assert_eq(rules.get_score(Faction.Id.GERMAN), 0.0, "nach dem Ende keine Punkte mehr")
	assert_eq(ended.count, 1, "kein zweites Ende")


func test_default_score_to_win_is_500() -> void:
	var rules := ConquestRules.new()
	assert_eq(rules.score_to_win, 500.0, "500 Siegpunkte (Hilfetext, seit den drei Flaggen)")
	assert_eq(rules.points_per_second, 1.0, "1 Punkt je Sekunde")
	rules.free()


func test_held_flag_earns_one_point_per_second() -> void:
	var p := _flag()
	_hold(1, 0, 20.0)
	var rules := _rules_node()
	await wait_seconds(3.0)
	assert_between(rules.get_score(Faction.Id.GERMAN), 2.9, 3.1, "3 s gehalten = 3 Punkte")
	assert_eq(rules.get_score(Faction.Id.SOVIET), 0.0, "Gegner bekommt nichts")
	assert_eq(p.get_owner_faction(), Faction.Id.GERMAN, "Vorbedingung: deutsch")


func test_neutral_or_half_taken_flag_earns_nothing() -> void:
	_flag()
	_hold(0, 1, 15.0)
	var rules := _rules_node()
	await wait_seconds(2.0)
	assert_eq(rules.get_score(Faction.Id.SOVIET), 0.0, "Fortschritt ohne Halten zählt nicht")
	assert_eq(rules.get_score(Faction.Id.GERMAN), 0.0, "neutral: niemand punktet")


func test_elimination_wins_the_match() -> void:
	var rules := _rules_node()
	var ended := watch(rules.match_ended)
	sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8)
	var reds := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3.BACK, 8)
	await wait_frames(5)
	assert_false(rules.is_over(), "beide Seiten leben")
	for s in reds.alive_soldiers():
		kill(s)
	await wait_frames(5)
	assert_eq(rules.get_winner(), Faction.Id.GERMAN, "Sowjets ausgeschaltet: Deutsche gewinnen")
	assert_eq(ended.args, [[Faction.Id.GERMAN, &"elimination"]], "Grund elimination, nur einmal")


func test_no_elimination_for_a_side_that_never_had_soldiers() -> void:
	var rules := _rules_node()
	sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8)
	await wait_frames(10)
	assert_false(rules.is_over(), "ohne Gegner-Trupps (noch nicht aufgestellt) kein Sieg")


func test_detached_survivor_keeps_the_side_alive() -> void:
	var rules := _rules_node()
	sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8)
	var reds := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3.BACK, 8)
	await wait_frames(3)
	var survivor: Soldier = reds.alive_soldiers()[0]
	reds.set_member_detached(survivor, true)
	for s in reds.alive_soldiers():
		if s != survivor:
			kill(s)
	await wait_frames(5)
	assert_false(rules.is_over(), "ein eigenständiger Soldat lebt noch")


# --- ObjectiveHud ------------------------------------------------------------------------

func _hud_for(player: Faction.Id) -> ObjectiveHud:
	if _point == null:
		_flag()
	if _rules == null:
		_rules_node()
	_hud = ObjectiveHud.new(_point, _rules, player)
	add_child(_hud)
	return _hud


func test_hud_shows_flag_state() -> void:
	var hud := _hud_for(Faction.Id.GERMAN)
	hud._refresh()
	var label: Label = hud._flag_rows[0]["label"]
	var bar: ProgressBar = hud._flag_rows[0]["bar"]
	assert_true(label.text.contains("neutral"), "neutral: %s" % label.text)
	_hold(2, 1, 0.5)
	hud._refresh()
	assert_true(label.text.contains("umkämpft"), "umkämpft: %s" % label.text)
	assert_true(label.text.ends_with("2:1"), "eigene zuerst: %s" % label.text)
	_hold(0, 1, 30.0)
	hud._refresh()
	assert_true(label.text.contains("Feind"), "Halter aus Spielersicht: %s" % label.text)
	assert_eq(bar.value, -1.0, "Balken zeigt die Kontrolle")
	_hold(3, 0, 60.0)
	hud._refresh()
	assert_true(label.text.contains("eigene"), "eigene Flagge: %s" % label.text)


func test_hud_scores_mark_the_player() -> void:
	var hud := _hud_for(Faction.Id.SOVIET)
	_rules.add_score(Faction.Id.SOVIET, 42.7)
	hud._refresh()
	var own: Label = hud._score_labels[Faction.Id.SOVIET]
	var other: Label = hud._score_labels[Faction.Id.GERMAN]
	assert_eq(own.text, "Sowjetisch (du): 42 / 300 Siegpunkte", "eigener Stand")
	assert_eq(other.text, "Deutsch: 0 / 300 Siegpunkte", "Gegner")
	assert_eq(hud.get_child(1), own, "eigene Partei steht oben (unter der Flaggenzeile)")
	assert_eq((hud._score_bars[Faction.Id.SOVIET] as ProgressBar).value, 42.7, "Balken mit dem genauen Stand")


func test_hud_end_panel_texts() -> void:
	var cases := [
		[Faction.Id.GERMAN, Faction.Id.GERMAN, &"score", "Sieg!", "Siegpunkte erreicht"],
		[Faction.Id.GERMAN, Faction.Id.SOVIET, &"score", "Niederlage", "Siegpunkte erreicht"],
		[Faction.Id.GERMAN, Faction.Id.GERMAN, &"elimination", "Sieg!", "Gegner ausgeschaltet"],
		[Faction.Id.GERMAN, Faction.Id.SOVIET, &"elimination", "Niederlage", "keine Verstärkung mehr bezahlbar"],
	]
	for c: Array in cases:
		var hud := _hud_for(c[0])
		assert_false(hud._end_panel.visible, "Ende-Anzeige erst am Ende")
		hud._on_match_ended(c[1], c[2])
		var paused := get_tree().paused
		get_tree().paused = false
		assert_true(hud._end_panel.visible, "Ende-Anzeige sichtbar")
		assert_true(paused, "Spiel angehalten")
		assert_true(hud._end_label.text.begins_with(c[3]), "%s: %s" % [c[3], hud._end_label.text])
		assert_true(hud._end_label.text.contains(c[4]), "Grund: %s" % hud._end_label.text)
		hud.free()
		_hud = null


func test_hud_reacts_to_real_match_end() -> void:
	var hud := _hud_for(Faction.Id.GERMAN)
	_rules.add_score(Faction.Id.GERMAN, 300.0)
	var paused := get_tree().paused
	get_tree().paused = false
	assert_true(paused, "Rundenende hält das Spiel an")
	assert_true(hud._end_panel.visible, "Ende-Anzeige")
	assert_eq(hud.process_mode, Node.PROCESS_MODE_ALWAYS, "Anzeige bleibt bedienbar, wenn pausiert")


# --- Unentschieden (Gameplay-Logic, nach QA-Runde 6) ---------------------------------------

func test_both_sides_wiped_out_at_once_is_a_draw() -> void:
	var rules := _rules_node()
	var ended := watch(rules.match_ended)
	var global := watch(GameEvents.match_ended)
	var blues := sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8)
	var reds := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3.BACK, 8)
	await wait_frames(3)
	for s in blues.alive_soldiers() + reds.alive_soldiers():
		kill(s)
	await wait_frames(3)
	assert_true(rules.is_over(), "Runde vorbei")
	assert_eq(rules.get_winner(), ConquestRules.NO_WINNER, "kein Sieger")
	assert_eq(ConquestRules.NO_WINNER, -1, "NO_WINNER = −1 (Vertrag mit HUD und Ton)")
	assert_eq(ended.args, [[ConquestRules.NO_WINNER, &"draw"]], "match_ended(−1, draw), nur einmal")
	assert_eq(global.count, 1, "GameEvents.match_ended einmal")


func test_no_points_after_a_draw() -> void:
	var rules := _rules_node(10.0)
	var ended := watch(rules.match_ended)
	rules._end(ConquestRules.NO_WINNER, &"draw")
	rules.add_score(Faction.Id.GERMAN, 50.0)
	assert_eq(rules.get_score(Faction.Id.GERMAN), 0.0, "nach dem Unentschieden keine Punkte")
	assert_eq(ended.count, 1, "kein zweites Ende durch Punkte")
	assert_eq(rules.get_winner(), ConquestRules.NO_WINNER, "bleibt unentschieden")


func test_hud_shows_draw() -> void:
	var hud := _hud_for(Faction.Id.GERMAN)
	hud._on_match_ended(ConquestRules.NO_WINNER, &"draw")
	var paused := get_tree().paused
	get_tree().paused = false
	assert_true(hud._end_panel.visible, "Ende-Anzeige")
	assert_true(paused, "Spiel angehalten")
	assert_true(hud._end_label.text.begins_with("Unentschieden"), "Text: %s" % hud._end_label.text)
	assert_false(hud._end_label.text.contains("Sieg") or hud._end_label.text.contains("Niederlage"), "weder Sieg noch Niederlage")
