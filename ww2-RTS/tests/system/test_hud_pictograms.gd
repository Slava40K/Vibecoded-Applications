extends "res://tests/framework/map_case.gd"
## Befehlsleiste mit Piktogrammen (unten rechts) und Truppleiste (unten links,
## übereinander, Truppzeichen und Stärke) auf der echten Karte. Beide Leisten
## müssen vollständig im Bild liegen.

## Spielersteuerung.
var pc: PlayerController
## Erster Spieler-Trupp.
var s1: Squad


func before_each() -> void:
	pc = player_controller()
	s1 = player_squads()[0]
	pc.cancel_pending_order()
	pc.get_selection().clear()
	s1.execute_rejoin()
	s1.execute_fire_mode(false)
	s1.execute_attack(null)
	await wait_frames(2)


func _bar() -> CommandBar:
	return pc._selection_box.get_parent().get_node("CommandBar") as CommandBar


func _panel() -> SquadPanel:
	return scene.get_node("HUD/SquadPanel") as SquadPanel


func _first_button() -> SquadButton:
	for child in _panel().get_children():
		if child is SquadButton and (child as SquadButton).get_squad() == s1:
			return child
	return null


## Liefert, ob [param control] ganz im sichtbaren Bild liegt.
func _inside_screen(control: Control) -> bool:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(control.get_global_rect())


# --- Befehlsleiste --------------------------------------------------------------

func test_command_buttons_show_icons_instead_of_text() -> void:
	assert_eq(_bar()._all_buttons.size(), CommandBar.BUTTON_NAMES.size(), "ein Knopf je Befehl")
	for id: StringName in CommandBar.BUTTON_NAMES:
		var button := _bar().get_button(id)
		assert_not_null(button, "Knopf „%s“" % id)
		if button == null:
			continue
		assert_eq(button.text, "", "kein Text auf „%s“" % CommandBar.BUTTON_NAMES[id])
		assert_true(button.icon == CommandIcons.texture(id), "Piktogramm auf „%s“" % CommandBar.BUTTON_NAMES[id])
		assert_true(button.tooltip_text.begins_with(CommandBar.BUTTON_NAMES[id]), "Tooltip nennt den Befehl: %s" % button.tooltip_text)


func test_command_buttons_still_work() -> void:
	pc.get_selection().select_only(s1)
	_bar().get_button(&"run").pressed.emit()
	assert_eq(pc.get_pending_order(), &"run", "Rennen wartet auf Ziel")
	assert_true(_bar().get_button(&"run").button_pressed, "Knopf eingerastet")
	pc.cancel_pending_order()
	_bar().get_button(&"hold_fire").pressed.emit()
	assert_true(s1.is_holding_fire(), "Feuer halten per Piktogramm")
	await wait_frames(2)
	assert_true(_bar().get_button(&"hold_fire").button_pressed, "Knopf zeigt den Zustand")
	_bar().get_button(&"hold_fire").pressed.emit()
	assert_false(s1.is_holding_fire(), "wieder frei")


func test_command_bar_compact_and_on_screen() -> void:
	pc.get_selection().select_only(s1)
	_bar().get_button(&"attack").pressed.emit()
	await wait_frames(3)
	var bar := _bar()
	assert_true(_inside_screen(bar), "Leiste ganz im Bild: %s" % bar.get_global_rect())
	assert_true(bar.size.x < 320.0, "Langer Hinweis bricht um statt die Leiste zu verbreitern: %.0f px" % bar.size.x)
	for button in bar._all_buttons:
		assert_true(_inside_screen(button), "Knopf im Bild: %s" % button.name)
	var screen := get_viewport().get_visible_rect().size
	assert_almost(bar.get_global_rect().end.x, screen.x - CommandBar.MARGIN, 1.0, "rechts am Rand")
	assert_almost(bar.get_global_rect().end.y, screen.y - CommandBar.MARGIN, 1.0, "unten am Rand")
	pc.cancel_pending_order()


# --- Truppleiste ----------------------------------------------------------------

func test_squad_button_shows_icon_and_strength_only() -> void:
	var button := _first_button()
	assert_not_null(button, "Knopf für den ersten Trupp")
	if button == null:
		return
	var strength := "(%d/%d)" % [s1.get_alive_strength(), s1.get_total_strength()]
	assert_eq(button.text, strength, "nur die Stärke als Text")
	assert_not_null(button.icon, "Truppzeichen statt Name")
	assert_true(button.icon == SquadIcon.texture_for(s1.get_type_id(), false), "Zeichen des Trupptyps")
	assert_true(button.tooltip_text.contains(s1.get_display_name()), "Name im Tooltip")
	assert_eq(button.get_hotkey(), 1, "Taste 1")


func test_squad_button_status_icons() -> void:
	var button := _first_button()
	s1.execute_fire_mode(true)
	assert_eq(button.get_status_icons(), [&"hold_fire"] as Array[StringName], "Feuer halten als Piktogramm")
	assert_true(button.tooltip_text.contains("Feuer halten"), "und im Tooltip")
	assert_false(button.text.contains("Feuer"), "nicht als Text auf dem Knopf")
	s1.execute_fire_mode(false)
	assert_eq(button.get_status_icons(), [] as Array[StringName], "Piktogramm verschwindet")
	for enemy in enemy_squads():
		s1.execute_attack(enemy)
		assert_eq(button.get_status_icons(), [&"attack"] as Array[StringName], "befohlenes Ziel als Fadenkreuz")
		assert_true(button.tooltip_text.contains(enemy.get_display_name()), "Ziel im Tooltip")
		s1.execute_attack(null)
		break


func test_squad_panel_stacks_bottom_left() -> void:
	var panel := _panel()
	assert_true(panel is VBoxContainer, "Knöpfe übereinander")
	# Bis zur Höchstzahl der Trupps auffüllen (Knöpfe nur für die Anzeige).
	var extra: Array[SquadButton] = []
	var limit := 6
	var manager := scene.find_child("ReinforcementManager", true, false) as ReinforcementManager
	if manager:
		limit = manager.max_squads
	while panel.get_child_count() < limit:
		var filler := SquadButton.new(s1, panel.get_child_count() + 1)
		panel.add_child(filler)
		extra.append(filler)
	await wait_frames(3)
	var screen := get_viewport().get_visible_rect().size
	var previous: Control = null
	for child in panel.get_children():
		var button := child as Control
		assert_true(_inside_screen(button), "Knopf ganz im Bild: %s" % button.get_global_rect())
		assert_almost(button.get_global_rect().position.x, SquadPanel.MARGIN, 1.0, "linksbündig")
		if previous:
			assert_true(button.get_global_rect().position.y >= previous.get_global_rect().end.y, "unter dem vorigen Knopf")
		previous = button
	assert_almost(panel.get_global_rect().end.y, screen.y - SquadPanel.MARGIN, 1.0, "unten am Rand")
	assert_false(panel.get_global_rect().intersects(_bar().get_global_rect()), "überdeckt die Befehlsleiste nicht")
	for filler in extra:
		panel.remove_child(filler)
		filler.free()


# --- Icons über den Trupps ---------------------------------------------------------

func _icon_of(squad: Squad) -> SquadIcon:
	var layer := pc._selection_box.get_parent().get_node("SquadIcons") as SquadIconLayer
	return layer._icons[squad] as SquadIcon


## Vorgabe vom 22.12.2026: Auswahl zeigt sich nur an der weißen Umrandung.
func test_selecting_a_squad_outlines_its_map_icon() -> void:
	var icon := _icon_of(s1)
	assert_eq(icon.get_outline_width(), 0.0, "nicht ausgewählt: keine Umrandung")
	pc.get_selection().select_only(s1)
	assert_eq(icon.get_outline_width(), SquadIcon.OUTLINE_FULL, "Trupp ausgewählt: kräftige Umrandung")
	pc.get_selection().select_soldier_only(s1.alive_soldiers()[0])
	assert_eq(icon.get_outline_width(), SquadIcon.OUTLINE_PARTIAL, "nur ein Soldat ausgewählt: dünne Umrandung")
	pc.get_selection().clear()
	assert_eq(icon.get_outline_width(), 0.0, "abgewählt: keine Umrandung")
