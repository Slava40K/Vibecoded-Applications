extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für die Trupp-Icons (SquadIcon, SquadIconLayer).
##
## Spezifikation (docs/ARCHITEKTUR.md „Trupp-Icons“; HANDOFF.md „Rennen und Icons“;
## Doc-Kommentare in scripts/ui/squad_icon.gd und squad_icon_layer.gd): Rechteck über
## eigenen Trupps, Raute über entdeckten Feinden; grau und halb durchsichtig,
## hervorgehoben bei Auswahl (halb, wenn nur einzelne Soldaten gewählt sind). Feind-Icons
## nur über gesehenen Soldaten. Klick auf eigenes Icon wählt den Trupp, Rechtsklick auf
## Feind-Icon greift an. Grafiken unter assets/ui/icons/ werden automatisch verwendet.

var squad: Squad
var enemies: Squad
var layer: SquadIconLayer
var selection: SelectionModel


func before_each() -> void:
	await super()
	blind_vision()
	add_camera(Vector3.ZERO, 80.0)
	squad = sandbox.spawn_squad("1. Trupp", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 8, true)
	enemies = sandbox.spawn_squad("Feind 1", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	await add_player_rig()
	layer = icon_layer()
	selection = controller.get_selection()


func after_each() -> void:
	if is_instance_valid(controller):
		controller.get_selection().clear()
	await super()


func _icon(of: Squad) -> SquadIcon:
	return layer._icons.get(of)


func _mouse(button: MouseButton, shift: bool = false, pressed: bool = true) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.shift_pressed = shift
	event.position = SquadIcon.ICON_SIZE / 2.0
	return event


func _icon_center(icon: SquadIcon) -> Vector2:
	return icon.position + icon.size / 2.0


func _mean(soldiers: Array[Soldier]) -> Vector3:
	var sum := Vector3.ZERO
	for soldier in soldiers:
		sum += soldier.global_position
	return sum / soldiers.size()


## Lässt die deutsche Partei genau diese Gegner sehen (Sichtsystem ist abgeschaltet).
func _reveal(soldiers: Array[Soldier]) -> void:
	for soldier in soldiers:
		squad.get_knowledge().report_seen(soldier, VisionService.now())


# ---------------------------------------------------------------- SquadIcon

func test_icon_basics() -> void:
	var own := _icon(squad)
	var hostile := _icon(enemies)
	assert_not_null(own, "Icon für den eigenen Trupp")
	assert_not_null(hostile, "Icon für den feindlichen Trupp")
	assert_eq(own.get_squad(), squad, "eigener Trupp")
	assert_eq(hostile.get_squad(), enemies, "feindlicher Trupp")
	assert_false(own._hostile, "eigener Trupp: Rechteck")
	assert_true(hostile._hostile, "Feind: Raute")
	assert_eq(own.size, Vector2(40, 28), "Größe 40 × 28 px")
	assert_eq(own.tooltip_text, "1. Trupp", "Hinweistext nennt den Trupp")
	assert_eq(hostile.tooltip_text, "Feind 1", "Hinweistext nennt den Feindtrupp")


func test_icon_place_at_centers_on_point() -> void:
	var icon := _icon(squad)
	icon.place_at(Vector2(300, 200))
	assert_almost(_icon_center(icon), Vector2(300, 200), 0.6, "Mitte des Icons auf dem Punkt")
	icon.place_at(Vector2(100.4, 50.6))
	assert_eq(icon.position, icon.position.round(), "auf ganze Pixel gerundet")


func test_icon_colors_follow_highlight() -> void:
	var icon := _icon(squad)
	assert_eq(icon._current_color(), SquadIcon.COLOR_IDLE, "Ruhezustand")
	assert_true(SquadIcon.COLOR_IDLE.a < 0.6, "im Ruhezustand halb durchsichtig")
	assert_almost(SquadIcon.COLOR_IDLE.r, SquadIcon.COLOR_IDLE.g, 0.001, "im Ruhezustand grau")
	assert_almost(SquadIcon.COLOR_IDLE.g, SquadIcon.COLOR_IDLE.b, 0.001, "im Ruhezustand grau")
	icon.set_highlight(SquadIcon.Highlight.PARTIAL)
	assert_eq(icon._current_color(), SquadIcon.COLOR_PARTIAL, "teilweise gewählt")
	icon.set_highlight(SquadIcon.Highlight.FULL)
	assert_eq(icon._current_color(), SquadIcon.COLOR_SELECTED, "ganz gewählt")
	assert_true(SquadIcon.COLOR_SELECTED.a > SquadIcon.COLOR_PARTIAL.a, "ganz gewählt deutlicher als teilweise")
	assert_true(SquadIcon.COLOR_PARTIAL.a > SquadIcon.COLOR_IDLE.a, "teilweise deutlicher als Ruhezustand")
	icon.set_highlight(SquadIcon.Highlight.NONE)


func test_icon_uses_texture_when_present() -> void:
	var pairs := {SquadIcon.TEXTURE_FRIENDLY: _icon(squad), SquadIcon.TEXTURE_HOSTILE: _icon(enemies)}
	assert_eq(SquadIcon.TEXTURE_FRIENDLY, "res://assets/ui/icons/squad_friendly.png", "vereinbarter Pfad (eigene)")
	assert_eq(SquadIcon.TEXTURE_HOSTILE, "res://assets/ui/icons/squad_hostile.png", "vereinbarter Pfad (Feind)")
	for path: String in pairs:
		var icon: SquadIcon = pairs[path]
		if ResourceLoader.exists(path):
			assert_not_null(icon._texture, "Grafik %s ist vorhanden und wird verwendet" % path)
		else:
			assert_null(icon._texture, "ohne Grafik %s wird die Form gezeichnet" % path)
	await wait_frames(2)  # Zeichnen (mit oder ohne Grafik) darf keinen Fehler auslösen


func test_icon_draws_every_state_without_errors() -> void:
	_reveal(enemies.alive_soldiers())
	for highlight: SquadIcon.Highlight in [SquadIcon.Highlight.NONE, SquadIcon.Highlight.PARTIAL, SquadIcon.Highlight.FULL]:
		_icon(squad).set_highlight(highlight)
		_icon(enemies).set_highlight(highlight)
		await wait_frames(2)
	assert_true(_icon(squad).visible and _icon(enemies).visible, "beide Icons sichtbar gezeichnet")


# ---------------------------------------------------------------- SquadIconLayer: Icons anlegen

func test_layer_basics() -> void:
	assert_eq(String(layer.name), "SquadIcons", "Knotenname")
	assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "die Ebene selbst fängt keine Klicks ab")
	assert_eq(layer._icons.size(), 2, "ein Icon je Trupp")
	assert_eq(layer.get_child_count(), 2, "zwei Icon-Knoten")
	assert_eq(SquadIconLayer.ICON_HEIGHT, 3.2, "Icon 3,2 m über der Truppmitte")


func test_icon_appears_for_new_squad_and_disappears_with_it() -> void:
	var late := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 30), Vector3.FORWARD, 8, true)
	assert_not_null(_icon(late), "neuer Trupp bekommt sofort ein Icon")
	assert_false(_icon(late)._hostile, "eigener Trupp: Rechteck")
	var icon := _icon(late)
	late.free()
	assert_false(layer._icons.has(late), "abgemeldeter Trupp verliert sein Icon")
	await wait_frames(3)
	assert_false(is_instance_valid(icon), "Icon-Knoten ist freigegeben")
	assert_eq(layer.get_child_count(), 2, "wieder zwei Icons")


func test_new_enemy_squad_gets_hostile_icon() -> void:
	var late := sandbox.spawn_squad("Feind 2", Faction.Id.SOVIET, Vector3(40, 0, -30), Vector3.BACK)
	assert_not_null(_icon(late), "neuer Feindtrupp bekommt ein Icon")
	assert_true(_icon(late)._hostile, "als Raute")
	await wait_frames(3)
	assert_false(_icon(late).visible, "unentdeckt bleibt es unsichtbar")


# ---------------------------------------------------------------- Position und Sichtbarkeit

func test_own_icon_floats_above_squad_center() -> void:
	await wait_frames(3)
	var icon := _icon(squad)
	assert_true(icon.visible, "Icon des eigenen Trupps ist sichtbar")
	var expected := cam.unproject_position(squad.get_center() + Vector3.UP * 3.2)
	assert_almost(_icon_center(icon), expected, 1.5, "über der Truppmitte (3,2 m hoch)")


func test_own_icon_follows_the_squad() -> void:
	await wait_frames(3)
	var before := _icon_center(_icon(squad))
	for soldier in squad.alive_soldiers():
		sandbox.place(soldier, soldier.global_position + Vector3(30, 0, -10))
	await wait_frames(3)
	var expected := cam.unproject_position(squad.get_center() + Vector3.UP * 3.2)
	assert_almost(_icon_center(_icon(squad)), expected, 1.5, "Icon folgt dem Trupp")
	assert_true(_icon_center(_icon(squad)).distance_to(before) > 50.0, "es hat sich deutlich bewegt")


func test_own_icon_ignores_detached_soldiers() -> void:
	var loner := squad.alive_soldiers()[3]
	squad.set_member_detached(loner, true)
	sandbox.place(loner, Vector3(60, 0, -20))
	await wait_frames(3)
	var expected := cam.unproject_position(_mean(squad.attached_soldiers()) + Vector3.UP * 3.2)
	assert_almost(_icon_center(_icon(squad)), expected, 1.5, "Icon steht über den nicht eigenständigen Soldaten")


func test_own_icon_hidden_when_all_detached_or_dead() -> void:
	for soldier in squad.alive_soldiers():
		squad.set_member_detached(soldier, true)
	await wait_frames(3)
	assert_false(_icon(squad).visible, "sind alle eigenständig, zeigt der Trupp kein Icon (die Ringe zeigen sie)")
	squad.execute_rejoin()
	await wait_frames(3)
	assert_true(_icon(squad).visible, "nach dem Eingliedern wieder sichtbar")
	for soldier in squad.alive_soldiers():
		kill(soldier)
	await wait_frames(3)
	assert_false(_icon(squad).visible, "aufgeriebener Trupp: kein Icon")


func test_icon_hidden_when_squad_is_behind_camera() -> void:
	await wait_frames(3)
	assert_true(_icon(squad).visible, "Vorbedingung: sichtbar")
	cam.global_position = Vector3(0, 2, 60)
	cam.look_at(Vector3(0, 2, 200), Vector3.UP)  # blickt nach Süden, der Trupp steht dahinter
	await wait_frames(3)
	assert_false(_icon(squad).visible, "Trupp hinter der Kamera: kein Icon")


func test_icons_survive_missing_camera() -> void:
	cam.current = false
	await wait_frames(3)
	assert_false(_icon(squad).visible, "ohne Kamera kein Icon und kein Fehler")
	cam.current = true
	await wait_frames(3)
	assert_true(_icon(squad).visible, "mit Kamera wieder sichtbar")


func test_hostile_icon_hidden_while_undiscovered() -> void:
	await wait_seconds(0.5)
	assert_false(_icon(enemies).visible, "unentdeckter Feindtrupp hat kein sichtbares Icon")
	assert_true(_icon(squad).visible, "der eigene Trupp schon")


func test_hostile_icon_shown_over_seen_soldiers_only() -> void:
	var foes := enemies.alive_soldiers()
	for i in foes.size():
		sandbox.place(foes[i], Vector3(-60.0 + i * 15.0, 0, -30))
	var seen: Array[Soldier] = [foes[0], foes[1]]
	_reveal(seen)
	await wait_frames(3)
	var icon := _icon(enemies)
	assert_true(icon.visible, "entdeckter Feind: Icon sichtbar")
	var over_seen := cam.unproject_position(_mean(seen) + Vector3.UP * 3.2)
	var over_all := cam.unproject_position(_mean(foes) + Vector3.UP * 3.2)
	assert_almost(_icon_center(icon), over_seen, 1.5, "über der Mitte der gesehenen Soldaten")
	assert_true(_icon_center(icon).distance_to(over_all) > 50.0, "nicht über der Mitte des ganzen Trupps (verrät nichts)")


func test_hostile_icon_disappears_when_contact_is_lost() -> void:
	_reveal(enemies.alive_soldiers())
	await wait_frames(3)
	assert_true(_icon(enemies).visible, "Vorbedingung: sichtbar")
	await wait_seconds(1.5)  # keine neue Sichtung: Kontakt verfällt nach 1 s
	assert_false(_icon(enemies).visible, "ohne Kontakt verschwindet das Feind-Icon")


func test_hostile_icon_with_real_vision() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	assert_true(await wait_seen(squad.alive_soldiers()[0], enemies.alive_soldiers()[0], 1.0), "Vorbedingung: Sichtsystem entdeckt den Feind")
	await wait_frames(3)
	assert_true(_icon(enemies).visible, "vom Sichtsystem entdeckt: Icon sichtbar")
	var blocker := wall(Vector3(0, 0, 0), Vector3(120, 8, 1))
	await wait_seconds(1.5)
	assert_false(_icon(enemies).visible, "hinter einer Wand verschwunden: Icon weg")
	blocker.free()


# ---------------------------------------------------------------- Hervorhebung

func test_highlight_follows_selection() -> void:
	var icon := _icon(squad)
	assert_eq(icon._highlight, SquadIcon.Highlight.NONE, "nichts gewählt")
	selection.select_only(squad)
	assert_eq(icon._highlight, SquadIcon.Highlight.FULL, "ganzer Trupp gewählt: hervorgehoben")
	selection.select_soldier_only(squad.alive_soldiers()[2])
	assert_eq(icon._highlight, SquadIcon.Highlight.PARTIAL, "nur ein Soldat gewählt: halb hervorgehoben")
	selection.clear()
	assert_eq(icon._highlight, SquadIcon.Highlight.NONE, "abgewählt: Ruhezustand")


func test_highlight_per_squad() -> void:
	var second := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 30), Vector3.FORWARD, 8, true)
	selection.select_only(second)
	assert_eq(_icon(second)._highlight, SquadIcon.Highlight.FULL, "gewählter Trupp hervorgehoben")
	assert_eq(_icon(squad)._highlight, SquadIcon.Highlight.NONE, "der andere nicht")
	selection.set_selection([second] as Array[Squad], [squad.alive_soldiers()[0]] as Array[Soldier])
	assert_eq(_icon(squad)._highlight, SquadIcon.Highlight.PARTIAL, "einzelner Soldat des anderen Trupps: halb")
	assert_eq(_icon(enemies)._highlight, SquadIcon.Highlight.NONE, "Feind-Icons werden nie hervorgehoben")


func test_squad_registered_while_selected_shows_highlight() -> void:
	var second := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 30), Vector3.FORWARD, 8, true)
	selection.select_only(second)
	# Trupp verlässt und betritt den Baum wieder (z. B. Umhängen): Icon wird neu angelegt.
	sandbox.remove_child(second)
	sandbox.add_child(second)
	assert_not_null(_icon(second), "Icon neu angelegt")
	assert_eq(_icon(second)._highlight, SquadIcon.Highlight.FULL, "neues Icon übernimmt die bestehende Auswahl")


# ---------------------------------------------------------------- Klicks

func test_left_click_on_own_icon_selects_squad() -> void:
	_icon(squad)._gui_input(_mouse(MOUSE_BUTTON_LEFT))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Linksklick auf das eigene Icon wählt den Trupp")
	assert_eq(_icon(squad)._highlight, SquadIcon.Highlight.FULL, "Icon hervorgehoben")


func test_left_click_replaces_selection_shift_click_toggles() -> void:
	var second := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 30), Vector3.FORWARD, 8, true)
	_icon(squad)._gui_input(_mouse(MOUSE_BUTTON_LEFT))
	_icon(second)._gui_input(_mouse(MOUSE_BUTTON_LEFT))
	assert_eq(selection.get_squads(), [second] as Array[Squad], "Klick ersetzt die Auswahl")
	_icon(squad)._gui_input(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_eq(selection.get_squads(), [second, squad] as Array[Squad], "Shift + Klick fügt hinzu")
	_icon(second)._gui_input(_mouse(MOUSE_BUTTON_LEFT, true))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Shift + Klick entfernt wieder")


func test_release_and_other_buttons_on_own_icon_do_nothing() -> void:
	_icon(squad)._gui_input(_mouse(MOUSE_BUTTON_LEFT, false, false))
	assert_true(selection.is_empty(), "Loslassen wählt nicht")
	_icon(squad)._gui_input(_mouse(MOUSE_BUTTON_RIGHT))
	assert_true(selection.is_empty(), "Rechtsklick auf das eigene Icon wählt nicht")
	assert_eq(controller.get_invoker().get_history().size(), 0, "und erteilt keinen Befehl")
	var motion := InputEventMouseMotion.new()
	_icon(squad)._gui_input(motion)
	assert_true(selection.is_empty(), "Mausbewegung wählt nicht")


func test_right_click_on_hostile_icon_attacks() -> void:
	var issued := watch(GameEvents.order_issued)
	selection.select_only(squad)
	_icon(enemies)._gui_input(_mouse(MOUSE_BUTTON_RIGHT))
	var command := controller.get_invoker().get_history().back() as AttackCommand
	assert_not_null(command, "Rechtsklick auf das Feind-Icon: AttackCommand")
	if command:
		assert_eq(command.get_target(), enemies, "auf diesen Trupp")
	assert_eq(squad.get_focus_target(), enemies, "Zieltrupp gesetzt")
	assert_false(squad.is_holding_fire(), "Angriff hebt Feuer halten auf")
	assert_eq(issued["count"], 1, "ein order_issued")
	if issued["count"] == 1:
		assert_eq(issued["args"][0][0], &"attack", "Befehlsart attack")
	squad.execute_fire_mode(true)


func test_right_click_on_hostile_icon_without_selection_does_nothing() -> void:
	_icon(enemies)._gui_input(_mouse(MOUSE_BUTTON_RIGHT))
	assert_eq(controller.get_invoker().get_history().size(), 0, "ohne Auswahl kein Befehl")
	assert_null(squad.get_focus_target(), "kein Zieltrupp")


func test_left_click_on_hostile_icon_does_not_select_or_attack() -> void:
	selection.select_only(squad)
	_icon(enemies)._gui_input(_mouse(MOUSE_BUTTON_LEFT))
	assert_eq(selection.get_squads(), [squad] as Array[Squad], "Feindtrupp lässt sich nicht auswählen")
	assert_eq(controller.get_invoker().get_history().size(), 0, "Linksklick greift nicht an")


func test_click_on_icon_of_freed_squad_is_safe() -> void:
	selection.select_only(squad)
	var icon := _icon(enemies)
	layer._icons.erase(enemies)  # Icon lebt noch einen Moment weiter als sein Trupp
	enemies.free()
	icon._gui_input(_mouse(MOUSE_BUTTON_RIGHT))
	assert_eq(controller.get_invoker().get_history().size(), 0, "Klick auf das Icon eines gelöschten Trupps: kein Befehl, kein Fehler")
	icon.queue_free()
