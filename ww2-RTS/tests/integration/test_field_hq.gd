extends "res://tests/framework/integration_case.gd"
## Feldquartier als Siegbedingung, ohne Karte.
## [FieldHQ] (Einnahme durch Anwesenheit, Rücklauf, Warnungen, Zählung echter
## Soldaten), [ConquestRules] (Sieg durch Einnahme, Unentschieden),
## [ReinforcementManager] mit [ScoreIncomeRule] (ein Punktestand, verdiente
## Punkte, Bremse), [HQDefenseBuilder] (feste Besatzung), die Optik ([FieldHQVisual],
## [FieldHQPlaceholder]) sowie die Anzeigen [ObjectiveHud] und [HQNotice].
## Spezifikation: konzepte/field_hq.md (Abschnitte 3 bis 8) und die
## Klassenbeschreibungen in scripts/objectives.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET

var _rules: ConquestRules
var _hud: ObjectiveHud
var _notice: HQNotice
var _manager: ReinforcementManager


func after_each() -> void:
	get_tree().paused = false
	for node: Node in [_hud, _notice]:
		if is_instance_valid(node):
			node.free()
	_hud = null
	_notice = null
	_rules = null
	_manager = null
	await super.after_each()


## Feldquartier von [param faction] an [param position]. Mit [param counting]
## = false zählt es nicht selbst (Rechenprüfungen über set_present/advance).
func _hq(faction: Faction.Id = GERMAN, position: Vector3 = Vector3.ZERO, counting: bool = false) -> FieldHQ:
	var hq := FieldHQ.new()
	hq.faction = faction
	sandbox.add_child(hq)
	hq.global_position = position
	hq.set_physics_process(counting)
	return hq


## Lässt [param defenders] Verteidiger und [param attackers] Angreifer
## [param seconds] Sekunden lang zählen.
func _hold(hq: FieldHQ, defenders: int, attackers: int, seconds: float) -> void:
	hq.set_present(defenders, attackers)
	hq.advance(seconds)


func _rules_for(headquarters: Array[FieldHQ]) -> ConquestRules:
	_rules = ConquestRules.new()
	for hq in headquarters:
		_rules.add_headquarters(hq)
	sandbox.add_child(_rules)
	return _rules


func _reinforcements() -> ReinforcementManager:
	var units := Node3D.new()
	units.name = "Units"
	sandbox.add_child(units)
	_manager = ReinforcementManager.new()
	_manager.setup(units, GERMAN)
	sandbox.add_child(_manager)
	return _manager


# --- FieldHQ: Grundzustand ---------------------------------------------------------------

func test_headquarters_starts_safe() -> void:
	var hq := _hq()
	assert_eq(hq.radius, 20.0, "Radius für die Annäherung der KI")
	assert_eq(hq.capture_time, 90.0, "90 s mit einem Angreifer")
	assert_eq(hq.defender_recovery_factor, 2.0, "Verteidiger drehen doppelt so schnell zurück")
	assert_eq(hq.empty_decay_factor, 0.5, "ohne Anwesende halbe Geschwindigkeit zurück")
	assert_eq(hq.get_progress(), 0.0, "Fortschritt 0")
	assert_false(hq.is_contested(), "nicht umkämpft")
	assert_false(hq.is_captured(), "nicht eingenommen")
	assert_false(hq.is_under_attack(), "nicht bedrängt")
	assert_true(hq.is_in_group(FieldHQ.GROUP), "in der Gruppe field_hqs")
	assert_false(hq.is_in_group(&"capture_points"), "keine Flagge: bringt keine Punkte")
	assert_eq(hq.get_attacker_faction(), SOVIET, "Angreifer ist die Gegenseite")


func test_contains_covers_everything_inside_the_wire() -> void:
	var hq := _hq(GERMAN, Vector3(100, 0, 450))
	hq.rotation.y = PI
	assert_true(hq.contains(Vector3(100 + 24.9, 0, 450)), "seitlich knapp vor dem Draht")
	assert_false(hq.contains(Vector3(100 + 25.1, 0, 450)), "seitlich im Draht")
	assert_true(hq.contains(Vector3(100 + 24, 0, 450 + 19.9)), "auch die Ecken zählen (Geschützstände)")
	assert_false(hq.contains(Vector3(100, 0, 450 - 20.1)), "vor der Front im Draht")
	assert_false(hq.contains(Vector3(100, CaptureCounter.MAX_HEIGHT_DIFFERENCE + 0.1, 450)), "zu hoch")



func test_set_present_takes_defenders_first_for_either_side() -> void:
	var german := _hq(GERMAN)
	german.set_present(3, 1)
	assert_eq(german.get_present(GERMAN), 3, "deutsches HQ: Verteidiger sind die Deutschen")
	assert_eq(german.get_present(SOVIET), 1, "deutsches HQ: Angreifer sind die Sowjets")
	var soviet := _hq(SOVIET, Vector3(50, 0, 0))
	soviet.set_present(3, 1)
	assert_eq(soviet.get_present(SOVIET), 3, "sowjetisches HQ: Verteidiger sind die Sowjets")
	assert_eq(soviet.get_present(GERMAN), 1, "sowjetisches HQ: Angreifer sind die Deutschen")


# --- FieldHQ: Einnahme (Abschnitt 4.2) -----------------------------------------------------

func test_one_attacker_needs_ninety_seconds() -> void:
	var hq := _hq()
	_hold(hq, 0, 1, 45.0)
	assert_almost(hq.get_progress(), 0.5, 0.0001, "halbe Zeit, halber Fortschritt")
	_hold(hq, 0, 1, 44.9)
	assert_false(hq.is_captured(), "nach 89,9 s noch nicht gefallen")
	_hold(hq, 0, 1, 0.2)
	assert_true(hq.is_captured(), "nach 90 s eingenommen")
	assert_eq(hq.get_progress(), 1.0, "Fortschritt begrenzt auf 1")


func test_more_attackers_are_faster_up_to_four() -> void:
	var hq := _hq()
	var gain_of := func(count: int) -> float:
		hq._progress = 0.0
		_hold(hq, 0, count, 1.0)
		return hq.get_progress()
	var one: float = gain_of.call(1)
	var two: float = gain_of.call(2)
	var four: float = gain_of.call(FieldHQ.MAX_CAPTURERS)
	var many: float = gain_of.call(FieldHQ.MAX_CAPTURERS + 6)
	assert_almost(one, 1.0 / 90.0, 0.00001, "ein Angreifer: 1/90 je Sekunde")
	assert_almost(two, 1.25 / 90.0, 0.00001, "zwei: +25 %")
	assert_almost(four, 1.75 / 90.0, 0.00001, "vier: +75 %")
	assert_almost(many, four, 0.00001, "mehr als vier beschleunigen nicht weiter")
	assert_between(1.0 / four, 51.0, 52.0, "mit vier Angreifern etwa 51 Sekunden")


func test_contested_headquarters_stands_still() -> void:
	var hq := _hq()
	_hold(hq, 0, 2, 20.0)
	var before := hq.get_progress()
	var contested := watch(hq.contested_changed)
	_hold(hq, 1, 4, 60.0)
	assert_true(hq.is_contested(), "Angreifer und Verteidiger: umkämpft")
	assert_eq(hq.get_progress(), before, "Fortschritt steht still, auch bei Überzahl der Angreifer")
	_hold(hq, 3, 1, 60.0)
	assert_eq(hq.get_progress(), before, "auch bei Überzahl der Verteidiger")
	assert_eq(contested.count, 1, "Signal nur beim Wechsel")
	assert_eq(contested.args[0], [true], "umkämpft = true")
	_hold(hq, 0, 1, 1.0)
	assert_false(hq.is_contested(), "Verteidiger weg: nicht mehr umkämpft")
	assert_eq(contested.args[-1], [false], "Signal false beim Ende")
	assert_true(hq.get_progress() > before, "Fortschritt läuft wieder")


func test_defenders_alone_turn_progress_back_twice_as_fast() -> void:
	var hq := _hq()
	_hold(hq, 0, 1, 45.0)
	_hold(hq, 1, 0, 9.0)
	assert_almost(hq.get_progress(), 0.5 - 2.0 * 9.0 / 90.0, 0.0001, "ein Verteidiger: doppelte Geschwindigkeit zurück")
	_hold(hq, 1, 0, 60.0)
	assert_eq(hq.get_progress(), 0.0, "nicht unter 0")
	assert_false(hq.is_under_attack(), "wieder sicher")


func test_more_defenders_recover_faster() -> void:
	var hq := _hq()
	_hold(hq, 0, 1, 81.0)
	var before := hq.get_progress()
	_hold(hq, 4, 0, 9.0)
	assert_almost(before - hq.get_progress(), 2.0 * 1.75 * 9.0 / 90.0, 0.0001, "vier Verteidiger: 2 × 1,75-fach")


func test_empty_area_decays_slowly() -> void:
	var hq := _hq()
	_hold(hq, 0, 1, 45.0)
	_hold(hq, 0, 0, 18.0)
	assert_almost(hq.get_progress(), 0.5 - 0.5 * 18.0 / 90.0, 0.0001, "niemand da: halbe Geschwindigkeit zurück")
	assert_true(hq.is_under_attack(), "solange Fortschritt da ist, gilt das HQ als bedrängt")
	_hold(hq, 0, 0, 600.0)
	assert_eq(hq.get_progress(), 0.0, "läuft ganz auf 0 zurück")


func test_short_raids_do_not_add_up() -> void:
	# Unterschied zur Flagge: Dort bliebe der Fortschritt stehen. Drei kurze
	# Vorstöße mit Pausen dürfen das Feldquartier nicht Stück für Stück füllen.
	var hq := _hq()
	for i in 3:
		_hold(hq, 0, 1, 10.0)
		_hold(hq, 0, 0, 25.0)
	assert_eq(hq.get_progress(), 0.0, "nach jeder Pause wieder bei 0")
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	flag.set_physics_process(false)
	for i in 3:
		flag.set_present(0, 1)
		flag.advance(5.0)
		flag.set_present(0, 0)
		flag.advance(25.0)
	assert_almost(flag.get_control(), -0.75, 0.0001, "Vergleich: die Flagge sammelt die Vorstöße")


func test_progress_signal_reports_every_change() -> void:
	var hq := _hq()
	var progress := watch(hq.progress_changed)
	_hold(hq, 0, 0, 10.0)
	assert_eq(progress.count, 0, "bei 0 und ohne Anwesende keine Meldung")
	_hold(hq, 0, 1, 9.0)
	_hold(hq, 1, 1, 9.0)
	_hold(hq, 1, 0, 1.0)
	assert_eq(progress.count, 2, "steigen und sinken gemeldet, umkämpft nicht")
	assert_almost(progress.args[0][0], 0.1, 0.0001, "gemeldeter Fortschritt")


# --- FieldHQ: nur eine Richtung (Abschnitt 4.3) --------------------------------------------

func test_capture_is_reported_once_and_is_final() -> void:
	var hq := _hq(SOVIET)
	var captured := watch(hq.captured)
	var global := watch(GameEvents.hq_captured)
	_hold(hq, 0, 4, 200.0)
	assert_true(hq.is_captured(), "eingenommen")
	assert_eq(captured.args, [[GERMAN]], "captured meldet den Eroberer")
	assert_eq(global.args, [[SOVIET]], "GameEvents.hq_captured meldet die Partei, der das HQ gehörte")
	_hold(hq, 4, 0, 500.0)
	assert_eq(hq.get_progress(), 1.0, "danach ändert sich nichts mehr")
	assert_true(hq.is_captured(), "bleibt eingenommen")
	assert_eq(hq.faction, SOVIET, "das HQ wechselt nie den Besitzer")
	_hold(hq, 0, 4, 500.0)
	assert_eq(captured.count, 1, "kein zweites Signal")
	assert_false(hq.is_contested(), "nach dem Fall nicht umkämpft")


func test_secure_only_for_the_owner_and_only_when_unthreatened() -> void:
	var hq := _hq(GERMAN)
	assert_true(hq.is_secure_for(GERMAN), "eigenes HQ in Ruhe: sicher")
	assert_false(hq.is_secure_for(SOVIET), "für den Angreifer nie sicher (er bleibt, bis es fällt)")
	hq.set_present(2, 1)
	assert_false(hq.is_secure_for(GERMAN), "Angreifer im Bereich: nicht sicher, auch ohne Fortschritt")
	_hold(hq, 0, 1, 9.0)
	_hold(hq, 2, 0, 1.0)
	assert_false(hq.is_secure_for(GERMAN), "Angreifer weg, aber noch Fortschritt: nicht sicher")
	_hold(hq, 2, 0, 60.0)
	assert_true(hq.is_secure_for(GERMAN), "Fortschritt wieder 0: sicher")
	_hold(hq, 0, 4, 500.0)
	assert_false(hq.is_secure_for(GERMAN), "gefallen: nicht sicher")


# --- FieldHQ: Meldungen (Abschnitt 4.4) ---------------------------------------------------

func test_attack_and_alert_signals() -> void:
	var hq := _hq(GERMAN)
	var attacked := watch(GameEvents.hq_attacked)
	var alert := watch(GameEvents.hq_alert)
	hq.set_present(0, 1)
	assert_eq(attacked.count, 0, "Anwesenheit allein meldet noch nichts")
	hq.advance(1.0)
	assert_eq(attacked.args, [[GERMAN]], "sobald der Fortschritt über 0 steigt")
	hq.advance(30.0)
	assert_eq(attacked.count, 1, "nicht bei jedem Schritt erneut")
	assert_eq(alert.count, 0, "unter 50 % keine weitere Warnung")
	hq.advance(15.0)
	assert_eq(alert.args, [[GERMAN, 0.5]], "Warnung bei 50 %")
	hq.advance(23.0)
	assert_eq(alert.count, 2, "Warnung bei 75 %")
	assert_eq(alert.args[1], [GERMAN, 0.75], "mit dem Schwellenwert")
	hq.advance(5.0)
	assert_eq(alert.count, 2, "danach keine weitere")


func test_alerts_skip_ahead_and_rearm_only_at_zero() -> void:
	var hq := _hq(SOVIET)
	var attacked := watch(GameEvents.hq_attacked)
	var alert := watch(GameEvents.hq_alert)
	_hold(hq, 0, 1, 72.0)
	assert_eq(attacked.count, 1, "Angriff gemeldet")
	assert_eq(alert.count, 2, "ein großer Schritt meldet beide Schwellen")
	_hold(hq, 1, 0, 20.0)
	_hold(hq, 0, 1, 30.0)
	assert_eq(attacked.count, 1, "nicht ganz auf 0 gefallen: kein neuer Angriff")
	assert_eq(alert.count, 2, "Schwellen nicht doppelt")
	_hold(hq, 4, 0, 200.0)
	assert_eq(hq.get_progress(), 0.0, "Vorbedingung: wieder sicher")
	_hold(hq, 0, 1, 1.0)
	assert_eq(attacked.count, 2, "nach 0 zählt ein neuer Angriff wieder")
	assert_eq(attacked.args[1], [SOVIET], "Partei des angegriffenen HQ")


# --- FieldHQ: Zählung echter Soldaten ------------------------------------------------------

func test_counts_living_soldiers_inside_the_area() -> void:
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	lone_soldier(SOVIET, Vector3(18, 0, 0))
	lone_soldier(SOVIET, Vector3(-6, 0, 4))
	lone_soldier(SOVIET, Vector3(0, 0, -23))
	var dead := lone_soldier(SOVIET, Vector3(3, 0, 3))
	kill(dead)
	await wait_seconds(0.6)
	assert_eq(hq.get_present(SOVIET), 2, "zwei Angreifer im Bereich (außerhalb und gefallen zählen nicht)")
	assert_eq(hq.get_present(GERMAN), 0, "keine Verteidiger")
	assert_true(hq.get_progress() > 0.0, "Fortschritt steigt")
	assert_true(hq.is_under_attack(), "bedrängt")


func test_downed_soldiers_neither_capture_nor_defend() -> void:
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	var attacker := lone_soldier(SOVIET, Vector3(4, 0, 0))
	bring_down(attacker)
	await wait_seconds(0.6)
	assert_eq(hq.get_present(SOVIET), 0, "ein schwer verwundeter Angreifer zählt nicht")
	assert_eq(hq.get_progress(), 0.0, "und nimmt nichts ein")
	attacker.treat()
	await wait_seconds(0.6)
	assert_eq(hq.get_present(SOVIET), 1, "nach der Versorgung zählt er wieder")
	var defender := lone_soldier(GERMAN, Vector3(-5, 0, 0))
	defender.get_squad().execute_fire_mode(true)
	attacker.get_squad().execute_fire_mode(true)
	bring_down(defender)
	var before := hq.get_progress()
	await wait_seconds(0.6)
	assert_false(hq.is_contested(), "ein schwer verwundeter Verteidiger hält nichts auf")
	assert_true(hq.get_progress() > before, "der Fortschritt steigt weiter")


func test_real_time_capture_rate() -> void:
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	lone_soldier(SOVIET, Vector3(4, 0, 0))
	await wait_seconds(9.0)
	# 9 s mit einem Angreifer = 9/90 (± ein Takt von 0,25 s).
	assert_between(hq.get_progress(), 0.095, 0.105, "Fortschritt nach 9 s: %.3f" % hq.get_progress())


func test_defender_in_the_area_stops_the_capture() -> void:
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	lone_soldier(SOVIET, Vector3(5, 0, 0))
	lone_soldier(GERMAN, Vector3(-5, 0, 0))
	await wait_seconds(1.5)
	assert_true(hq.is_contested(), "umkämpft")
	assert_eq(hq.get_progress(), 0.0, "kein Fortschritt")


func test_tanks_do_not_count() -> void:
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	var tank := Tank.create(TankBlueprint.Kind.T34)
	tank.position = Vector3(6, 0, 0)
	sandbox.add_child(tank)
	await wait_seconds(1.5)
	assert_eq(tank.get_faction(), SOVIET, "Vorbedingung: sowjetischer Panzer im Bereich")
	assert_eq(hq.get_present(SOVIET), 0, "Panzer zählen nicht als Anwesende")
	assert_eq(hq.get_progress(), 0.0, "Infanterie muss hinein")


# --- Optik (Abschnitte 7.3 und 8.2) ---------------------------------------------------------

func test_visual_fulfils_the_contract() -> void:
	var hq := _hq(SOVIET)
	var visual := hq._visual as FieldHQVisual
	assert_not_null(visual, "die Szene von Graphics-Modelling steht (FieldHQVisual)")
	if visual == null:
		return
	for method: StringName in [&"set_faction", &"set_progress", &"set_contested"]:
		assert_true(visual.has_method(method), "Vertrag: %s" % method)
	assert_eq(visual.get_flag_faction(), SOVIET, "auf dem Dach weht die Fahne der Partei")
	assert_false(visual.is_bar_visible(), "Balken nur sichtbar, wenn der Fortschritt über 0 liegt")
	var flag_up := visual.get_cloth_height()
	_hold(hq, 0, 1, 45.0)
	assert_true(visual.is_bar_visible(), "Balken erscheint mit dem Fortschritt")
	assert_almost(visual.get_bar().get_progress(), 0.5, 0.0001, "Optik kennt den Fortschritt")
	assert_eq(visual._attacker, GERMAN, "Füllung in der Farbe des Angreifers")
	assert_almost(visual.get_bar().get_fill_width(), CaptureProgressBar.PIXELS.x * 0.5, 0.01, "Füllung halb so breit wie der Balken")
	assert_true(visual.get_cloth_height() < flag_up - 1.0, "mit dem Fortschritt sinkt die Fahne am Mast")
	_hold(hq, 1, 1, 1.0)
	assert_true(visual.get_bar()._contested, "Optik kennt den Zustand umkämpft")
	_hold(hq, 4, 0, 200.0)
	assert_false(visual.is_bar_visible(), "bei 0 verschwindet der Balken wieder")
	assert_almost(visual.get_cloth_height(), flag_up, 0.001, "und die Fahne steht wieder oben")


func test_visual_is_only_decoration() -> void:
	var hq := _hq()
	var bodies := hq.find_children("*", "CollisionObject3D", true, false)
	assert_eq(bodies.size(), 0, "keine Kollision am Modell: Körper und Deckung stellt die HQFortification")
	var visual := hq._visual as FieldHQVisual
	for part: String in ["House", "Attic", "Sandbags", "Dressing", "Flag/Mast", "Flag/Cloth", "ProgressBar"]:
		assert_not_null(visual.get_node_or_null(part), "Bauteil %s" % part)
	assert_true(FieldHQVisual.mast_top() > FieldHQLayout.ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT + 3.0,
		"der Fahnenmast überragt den First deutlich")
	assert_true(visual.get_bar()._back.fixed_size, "Balken in fester Bildschirmgröße")
	assert_eq(visual.get_bar()._back.billboard, BaseMaterial3D.BILLBOARD_ENABLED, "Balken immer zur Kamera gedreht")


func test_placeholder_still_fulfils_the_contract() -> void:
	var placeholder := FieldHQPlaceholder.new()
	sandbox.add_child(placeholder)
	placeholder.set_faction(SOVIET)
	assert_eq(placeholder._faction, SOVIET, "Platzhalter kennt die Partei")
	assert_false(placeholder.is_bar_visible(), "Balken nur sichtbar, wenn der Fortschritt über 0 liegt")
	placeholder.set_progress(0.5, GERMAN)
	assert_true(placeholder.is_bar_visible(), "Balken erscheint mit dem Fortschritt")
	assert_almost(placeholder.get_bar().get_fill_width(), CaptureProgressBar.PIXELS.x * 0.5, 0.01, "Füllung halb so breit wie der Balken")
	placeholder.set_contested(true)
	assert_true(placeholder.get_bar()._contested, "umkämpft")
	placeholder.set_progress(0.0, GERMAN)
	assert_false(placeholder.is_bar_visible(), "bei 0 verschwindet der Balken wieder")
	assert_true(FieldHQPlaceholder.MAST_HEIGHT > FieldHQPlaceholder.TENT_WALL_HEIGHT + FieldHQPlaceholder.TENT_ROOF_HEIGHT + 3.0,
		"der Funkmast überragt das Zelt deutlich")


# --- ConquestRules: Sieg durch das Feldquartier (Abschnitt 3.2) ----------------------------

func test_capturing_the_enemy_headquarters_wins() -> void:
	var own := _hq(GERMAN, Vector3(0, 0, 100))
	var enemy := _hq(SOVIET, Vector3(0, 0, -100))
	var rules := _rules_for([own, enemy])
	var ended := watch(rules.match_ended)
	var global := watch(GameEvents.match_ended)
	assert_true(rules.has_headquarters(), "Regeln kennen die Feldquartiere")
	_hold(enemy, 0, 1, 89.0)
	await wait_frames(2)
	assert_false(rules.is_over(), "kurz vor dem Fall läuft die Runde noch")
	_hold(enemy, 0, 1, 2.0)
	await wait_frames(2)
	assert_true(rules.is_over(), "Runde vorbei")
	assert_eq(rules.get_winner(), GERMAN, "wer das feindliche HQ einnimmt, gewinnt")
	assert_eq(ended.args, [[GERMAN, &"hq_captured"]], "Grund hq_captured, nur einmal")
	assert_eq(global.count, 1, "GameEvents.match_ended einmal")
	_hold(own, 0, 4, 500.0)
	await wait_frames(2)
	assert_eq(ended.count, 1, "ein später gefallenes HQ ändert das Ergebnis nicht")
	assert_eq(rules.get_winner(), GERMAN, "Sieger bleibt")


func test_losing_the_own_headquarters_loses() -> void:
	var own := _hq(GERMAN, Vector3(0, 0, 100))
	var enemy := _hq(SOVIET, Vector3(0, 0, -100))
	var rules := _rules_for([own, enemy])
	_hold(own, 0, 4, 500.0)
	await wait_frames(2)
	assert_eq(rules.get_winner(), SOVIET, "der Eroberer gewinnt")


func test_both_headquarters_falling_at_once_is_a_draw() -> void:
	var own := _hq(GERMAN, Vector3(0, 0, 100))
	var enemy := _hq(SOVIET, Vector3(0, 0, -100))
	var rules := _rules_for([own, enemy])
	var ended := watch(rules.match_ended)
	_hold(own, 0, 4, 500.0)
	_hold(enemy, 0, 4, 500.0)
	await wait_frames(2)
	assert_true(rules.is_over(), "Runde vorbei")
	assert_eq(rules.get_winner(), ConquestRules.NO_WINNER, "kein Sieger")
	assert_eq(ended.args, [[ConquestRules.NO_WINNER, &"hq_draw"]], "Grund hq_draw, nur einmal")


func test_unregistered_headquarters_does_not_end_the_match() -> void:
	var hq := _hq(SOVIET)
	var rules := _rules_for([])
	assert_false(rules.has_headquarters(), "Karte ohne Feldquartier")
	_hold(hq, 0, 4, 500.0)
	await wait_frames(2)
	assert_false(rules.is_over(), "nicht angemeldet: kein Rundenende")


func test_flags_alone_never_win() -> void:
	# Entscheidung des Nutzers: kein Sieg mehr durch Punkte.
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	flag.set_physics_process(false)
	flag.set_present(1, 0)
	flag.advance(60.0)
	var manager := _reinforcements()
	var rules := _rules_for([_hq(SOVIET, Vector3(0, 0, -100))])
	rules.reinforcements = manager
	manager.add_points(GERMAN, manager.max_points)
	manager._earned[GERMAN] = 5000.0
	await wait_seconds(1.0)
	assert_eq(flag.get_owner_faction(), GERMAN, "Vorbedingung: Flagge gehalten")
	assert_eq(manager.get_points(GERMAN), 1000.0, "Punkte am Höchststand")
	assert_false(rules.is_over(), "Punkte entscheiden die Runde nicht")


## Auftrag vom 22.12.2026: Die Einnahme des Feldquartiers ist die einzige
## Siegbedingung. Vernichtung zählt nur noch auf Karten ohne Feldquartier
## (integration/test_conquest.gd).
func test_losing_all_units_does_not_end_the_match_with_headquarters() -> void:
	var enemy_hq := _hq(SOVIET, Vector3(0, 0, -100))
	var rules := _rules_for([_hq(GERMAN, Vector3(0, 0, 100)), enemy_hq])
	var ended := watch(rules.match_ended)
	sandbox.spawn_squad("Deutsch", GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8)
	var reds := sandbox.spawn_squad("Rot", SOVIET, Vector3(0, 0, -150), Vector3.BACK, 8)
	await wait_frames(5)
	for s in reds.alive_soldiers():
		kill(s)
	await wait_frames(5)
	assert_eq(ended.count, 0, "alle Soldaten gefallen: Die Runde läuft weiter")
	_hold(enemy_hq, 0, 4, 500.0)
	await wait_frames(2)
	assert_eq(ended.args, [[GERMAN, &"hq_captured"]], "erst die Einnahme entscheidet")


# --- Ein Punktestand: ReinforcementManager mit Ertragsregel (Abschnitte 3.1 und 6) --------

func test_default_income_rule_and_base_income() -> void:
	var manager := _reinforcements()
	assert_true(manager.income_rule is LeadBrakeIncomeRule, "Vorgabe: Ertrag mit Bremse bei großem Vorsprung")
	assert_eq(manager.get_income(GERMAN), 0.5, "ohne Flagge der Grundertrag")
	await wait_seconds(4.0)
	assert_between(manager.get_points(GERMAN), 1.9, 2.1, "4 s Grundertrag = 2 Punkte")
	assert_between(manager.get_points(SOVIET), 1.9, 2.1, "beide Seiten gleich")


func test_held_flag_earns_one_point_per_second() -> void:
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	flag.set_physics_process(false)
	flag.set_present(0, 1)
	flag.advance(30.0)
	var manager := _reinforcements()
	assert_eq(flag.get_owner_faction(), SOVIET, "Vorbedingung: sowjetische Flagge")
	assert_eq(manager.get_income(SOVIET), 1.5, "Grundertrag plus 1 Punkt je Flagge")
	assert_eq(manager.get_income(GERMAN), 0.5, "Gegner nur den Grundertrag")
	await wait_seconds(4.0)
	assert_between(manager.get_points(SOVIET), 5.8, 6.2, "4 s × 1,5")
	assert_between(manager.get_lead(SOVIET), 3.8, 4.2, "Vorsprung an verdienten Punkten")
	assert_almost(manager.get_lead(GERMAN), -manager.get_lead(SOVIET), 0.0001, "Rückstand der Gegenseite")


func test_earned_points_are_not_reduced_by_spending() -> void:
	var manager := _reinforcements()
	manager.set_spawn_points(GERMAN, [[Vector3(0, 0, 150), Vector3.FORWARD]])
	await wait_seconds(2.0)
	var earned := manager.get_earned(GERMAN)
	assert_between(earned, 0.9, 1.1, "2 s Grundertrag verdient")
	manager.add_points(GERMAN, 200.0)
	assert_eq(manager.get_earned(GERMAN), earned, "gutgeschriebene Punkte (Test) zählen nicht als verdient")
	assert_true(manager.request(GERMAN, &"rifle"), "Schützentrupp angefordert")
	assert_true(manager.get_points(GERMAN) < 150.0, "Kontostand um die Kosten gesunken")
	assert_eq(manager.get_earned(GERMAN), earned, "verdiente Punkte bleiben")


func test_big_lead_slows_the_flag_income_of_the_leader() -> void:
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	flag.set_physics_process(false)
	flag.set_present(1, 0)
	flag.advance(30.0)
	var manager := _reinforcements()
	manager.set_physics_process(false)
	manager._earned[GERMAN] = 400.0
	manager._earned[SOVIET] = 0.0
	assert_almost(manager.get_income(GERMAN), 0.5 + 1.0 * 0.5, 0.0001, "400 Punkte Vorsprung: Flaggenertrag halbiert")
	assert_almost(manager.get_income(SOVIET), 0.5, 0.0001, "die zurückliegende Seite bekommt keinen Bonus")
	manager._earned[SOVIET] = 300.0
	assert_almost(manager.get_income(GERMAN), 1.5, 0.0001, "100 Punkte Vorsprung: keine Bremse")


func test_income_rule_can_be_exchanged() -> void:
	var manager := _reinforcements()
	manager.income_rule = FlagIncomeRule.new(0.0, 0.0)
	await wait_seconds(1.0)
	assert_eq(manager.get_points(GERMAN), 0.0, "Regel ohne Ertrag: keine Punkte")
	manager.income_rule = FlagIncomeRule.new(3.0, 0.0)
	assert_eq(manager.get_income(SOVIET), 3.0, "andere Regel, anderer Ertrag")
	manager.income_rule = null
	assert_eq(manager.get_income(SOVIET), 0.0, "ohne Regel kein Ertrag und kein Fehler")


# --- Besatzung (Abschnitte 5 und 5.2) -----------------------------------------------------

func test_defense_builder_places_a_fixed_garrison() -> void:
	var hq := _hq(SOVIET, Vector3(40, 0, -60))
	var covers: Array[CoverPoint] = []
	for offset: Vector3 in [Vector3(-9, 0, 8), Vector3(-6, 0, 9), Vector3(6, 0, 9), Vector3(9, 0, 8)]:
		covers.append(sandbox.add_cover(hq.global_position + offset, Vector3.BACK))
	var garrison := HQDefenseBuilder.new().for_headquarters(hq).facing(Vector3.BACK).with_garrison(&"mg").build(sandbox)
	assert_not_null(garrison, "Besatzung aufgestellt")
	if garrison == null:
		return
	assert_true(garrison.is_garrison(), "feste Besatzung")
	assert_false(garrison.is_player_controlled(), "vom Spieler nicht wegzuschicken")
	assert_eq(garrison.get_faction(), SOVIET, "Partei des Feldquartiers")
	assert_eq(garrison.get_type_id(), &"mg", "MG-Trupp (vorhandener Trupptyp)")
	assert_eq(garrison.get_display_name(), HQDefenseBuilder.GARRISON_NAME, "Name")
	assert_eq(garrison.get_alive_strength(), 4, "vier Mann")
	var in_cover := 0
	for soldier in garrison.alive_soldiers():
		assert_true(hq.contains(soldier.global_position), "Besatzung steht im Einnahmebereich")
		for cover in covers:
			if soldier.global_position.distance_to(cover.global_position) < 0.6:
				in_cover += 1
	assert_eq(in_cover, 4, "jeder Soldat sitzt sofort auf einem Deckungsplatz")


func test_garrison_holds_the_area_against_capture() -> void:
	var hq := _hq(GERMAN, Vector3(-30, 0, 40), true)
	var garrison := HQDefenseBuilder.new().for_headquarters(hq).facing(Vector3.FORWARD).build(sandbox)
	garrison.execute_fire_mode(true)  # Feuer halten: Hier geht es nur um die Zählung
	lone_soldier(SOVIET, hq.global_position + Vector3(12, 0, 0))
	await wait_seconds(1.5)
	assert_eq(hq.get_present(GERMAN), 4, "die Besatzung zählt als Verteidiger")
	assert_true(hq.is_contested(), "ein einzelner Eindringling hält nur an")
	assert_eq(hq.get_progress(), 0.0, "solange die Besatzung lebt, fällt das HQ nicht")


func test_builder_without_garrison_or_headquarters_builds_nothing() -> void:
	var hq := _hq()
	assert_null(HQDefenseBuilder.new().for_headquarters(hq).with_garrison(&"").build(sandbox), "ohne Trupptyp keine Besatzung")
	assert_null(HQDefenseBuilder.new().with_garrison(&"mg").build(sandbox), "ohne Feldquartier keine Besatzung")
	assert_null(HQDefenseBuilder.new().for_headquarters(hq).with_garrison(&"gibt_es_nicht").build(sandbox), "unbekannter Trupptyp")
	assert_eq(SquadRegistry.get_all().size(), 0, "kein Trupp entstanden")


func test_garrison_does_not_count_towards_the_squad_limit() -> void:
	var manager := _reinforcements()
	var hq := _hq(GERMAN)
	HQDefenseBuilder.new().for_headquarters(hq).build(sandbox)
	assert_eq(SquadRegistry.get_squads_of(GERMAN).size(), 1, "Vorbedingung: die Besatzung ist ein Trupp")
	assert_eq(manager.squad_count(GERMAN), 0, "sie zählt nicht zur Höchstzahl der Trupps")
	sandbox.spawn_squad("Feld", GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 8, true)
	assert_eq(manager.squad_count(GERMAN), 1, "normale Trupps zählen weiter")
	assert_eq(SquadRegistry.get_player_squads().size(), 1, "die Besatzung steht nicht in der Truppleiste")


func test_treated_garrison_stays_a_garrison() -> void:
	var manager := _reinforcements()
	var hq := _hq(GERMAN, Vector3.ZERO, true)
	var garrison := HQDefenseBuilder.new().for_headquarters(hq).build(sandbox)
	var crew := garrison.alive_soldiers()
	for soldier in crew:
		bring_down(soldier)
	assert_not_has(SquadRegistry.get_all(), garrison, "alle schwer verwundet: abgemeldet")
	crew[0].treat()
	assert_has(SquadRegistry.get_all(), garrison, "nach der Versorgung wieder angemeldet")
	assert_true(garrison.is_garrison(), "weiter feste Besatzung")
	assert_eq(manager.squad_count(GERMAN), 0, "sie zählt weiter nicht zur Höchstzahl der Trupps")
	await wait_seconds(0.6)
	assert_eq(hq.get_present(GERMAN), 1, "der Versorgte verteidigt wieder")


# --- Anzeigen ---------------------------------------------------------------------------

func _hud_for(player: Faction.Id, headquarters: Array[FieldHQ]) -> ObjectiveHud:
	if _rules == null:
		_rules_for(headquarters)
	_hud = ObjectiveHud.new([] as Array[CapturePoint], _rules, player, headquarters)
	add_child(_hud)
	return _hud


func test_hud_lists_own_headquarters_first() -> void:
	var german := _hq(GERMAN, Vector3(0, 0, 100))
	var soviet := _hq(SOVIET, Vector3(0, 0, -100))
	var hud := _hud_for(SOVIET, [german, soviet])
	assert_eq(hud._headquarters, [soviet, german] as Array[FieldHQ], "das eigene HQ steht oben")
	assert_eq(hud._hq_rows.size(), 2, "je HQ eine Zeile mit Balken")
	hud._refresh()
	assert_eq((hud._hq_rows[0]["label"] as Label).text, "Eigenes Feldquartier: sicher  0:0", "eigenes HQ in Ruhe")
	assert_eq((hud._hq_rows[1]["label"] as Label).text, "Feindliches Feldquartier: sicher  0:0", "feindliches HQ in Ruhe")
	assert_false(hud.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains("Siegpunkt")),
		"keine Siegpunkte mehr in der Anzeige")
	assert_false(hud.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains("1000")),
		"kein Stand „x / 1000“ mehr")
	assert_false(hud.find_children("*", "ProgressBar", true, false).any(func(b: ProgressBar) -> bool: return b.visible),
		"in Ruhe kein Balken, auch keine Punkteleiste")


func test_hud_shows_capture_progress() -> void:
	var own := _hq(GERMAN, Vector3(0, 0, 100))
	var hud := _hud_for(GERMAN, [own])
	_hold(own, 0, 3, 30.0)
	hud._refresh()
	var label: Label = hud._hq_rows[0]["label"]
	var bar: ProgressBar = hud._hq_rows[0]["bar"]
	assert_eq(label.text, "Eigenes Feldquartier: wird eingenommen 50 %  0:3", "Text: %s" % label.text)
	assert_almost(bar.value, 0.5, 0.0001, "Balken zeigt den Fortschritt")
	assert_true(bar.visible, "Balken sichtbar, solange die Einnahme läuft")
	_hold(own, 2, 3, 5.0)
	hud._refresh()
	assert_eq(label.text, "Eigenes Feldquartier: umkämpft! 50 %  2:3", "Text: %s" % label.text)
	_hold(own, 2, 0, 4.5)
	hud._refresh()
	assert_true(label.text.begins_with("Eigenes Feldquartier: erholt sich"), "Text: %s" % label.text)
	assert_true(bar.visible, "Balken sichtbar, solange der Fortschritt zurückgeht")
	_hold(own, 2, 0, 200.0)
	hud._refresh()
	assert_false(bar.visible, "Angriff abgewehrt: Balken wieder weg")
	_hold(own, 0, 4, 500.0)
	hud._refresh()
	assert_true(label.text.contains("gefallen"), "Text: %s" % label.text)
	assert_eq(bar.value, 1.0, "Balken voll")


func test_end_texts_for_headquarters() -> void:
	assert_eq(ObjectiveHud.end_text(GERMAN, &"hq_captured", GERMAN),
		"Sieg!\nDeutsch gewinnt (feindliches Feldquartier eingenommen)", "Sieg durch Einnahme")
	assert_eq(ObjectiveHud.end_text(SOVIET, &"hq_captured", GERMAN),
		"Niederlage\nSowjetisch gewinnt (eigenes Feldquartier verloren)", "Niederlage durch Einnahme")
	var draw := ObjectiveHud.end_text(ConquestRules.NO_WINNER, &"hq_draw", GERMAN)
	assert_true(draw.begins_with("Unentschieden"), "Unentschieden: %s" % draw)
	assert_true(draw.contains("Feldquartiere"), "nennt die Feldquartiere: %s" % draw)
	assert_false(draw.contains("Sieg") or draw.contains("Niederlage"), "weder Sieg noch Niederlage")
	for reason: StringName in [&"hq_captured", &"hq_draw", &"elimination", &"draw"]:
		assert_false(ObjectiveHud.end_text(GERMAN, reason, GERMAN).contains("Siegpunkt"), "kein Text nennt mehr Siegpunkte (%s)" % reason)


func test_hud_reacts_to_a_fallen_headquarters() -> void:
	var enemy := _hq(SOVIET, Vector3(0, 0, -100))
	var hud := _hud_for(GERMAN, [enemy])
	assert_false(hud._end_panel.visible, "Ende-Anzeige erst am Ende")
	_hold(enemy, 0, 4, 500.0)
	_rules._resolve_hq_captures()  # sonst am Ende des Bildes; hier sofort, weil das Spiel danach pausiert
	var paused := get_tree().paused
	get_tree().paused = false
	assert_true(paused, "Rundenende hält das Spiel an")
	assert_true(hud._end_panel.visible, "Ende-Anzeige sichtbar")
	assert_true(hud._end_label.text.begins_with("Sieg!"), "Text: %s" % hud._end_label.text)
	assert_true(hud._end_label.text.contains("feindliches Feldquartier eingenommen"), "Grund: %s" % hud._end_label.text)


func test_notice_warns_about_the_own_headquarters() -> void:
	_notice = HQNotice.new(GERMAN)
	add_child(_notice)
	assert_false(_notice.visible, "anfangs keine Meldung")
	var own := _hq(GERMAN, Vector3(0, 0, 100))
	_hold(own, 0, 1, 1.0)
	assert_eq(_notice.get_messages(), PackedStringArray(["Unser Feldquartier wird angegriffen!"]), "Meldung beim Beginn")
	assert_true(_notice.visible, "Meldung sichtbar")
	_hold(own, 0, 1, 45.0)
	_hold(own, 0, 1, 23.0)
	assert_eq(_notice.get_messages()[1], "Unser Feldquartier ist zu 50 % eingenommen!", "dringlicher bei 50 %")
	assert_eq(_notice.get_messages()[2], "Unser Feldquartier ist zu 75 % eingenommen!", "und bei 75 %")
	assert_eq(_notice.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Klicks gehen hindurch")
	assert_true(_notice.offset_top > ReinforcementNotice.TOP_MARGIN, "steht unter den Meldungen der Verstärkung")


func test_notice_reports_the_own_attack() -> void:
	_notice = HQNotice.new(GERMAN)
	add_child(_notice)
	var enemy := _hq(SOVIET, Vector3(0, 0, -100))
	_hold(enemy, 0, 2, 40.0)
	assert_eq(_notice.get_messages(), PackedStringArray(["Wir nehmen das feindliche Feldquartier ein.",
		"Feindliches Feldquartier zu 50 % eingenommen."]), "Meldungen für den Angreifer")
	_notice._process(NoticeLabel.SHOW_TIME + NoticeLabel.FADE_TIME + 0.1)
	assert_false(_notice.visible, "Meldung blendet nach der Anzeigezeit aus")
