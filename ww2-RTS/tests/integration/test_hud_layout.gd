extends "res://tests/framework/integration_case.gd"
## Lage der Bildschirmanzeigen: [ObjectiveHud] (oben in der Mitte) und
## [ReinforcementPanel] (oben rechts) müssen ganz im Bild liegen.
## Regression: beide setzten nach dem Verankern [member Control.position]
## mit negativen Werten; das zählt ab der linken Bildkante, daher war die
## Flaggenanzeige links abgeschnitten und das Verstärkungsmenü ganz
## außerhalb des Bildes. Aufbau wie im Spiel (GameSetup hängt beide an den
## CanvasLayer "HUD").

var _layer: CanvasLayer
var _rules: ConquestRules
var _manager: ReinforcementManager
var _flags: Array[CapturePoint] = []


func before_each() -> void:
	await super.before_each()
	_layer = CanvasLayer.new()
	add_child(_layer)


func after_each() -> void:
	get_tree().paused = false
	if is_instance_valid(_layer):
		_layer.free()
	for node: Node in [_rules, _manager]:
		if is_instance_valid(node):
			node.free()
	for flag in _flags:
		if is_instance_valid(flag):
			flag.free()
	_flags.clear()
	_layer = null
	_rules = null
	_manager = null
	await super.after_each()


## Drei Flaggen A, B, C wie auf der Karte (zählen nicht selbst).
func _three_flags() -> Array[CapturePoint]:
	for i in 3:
		var flag := CapturePoint.new()
		flag.display_name = "Flagge %s" % String.chr(65 + i)
		sandbox.add_child(flag)
		flag.global_position = Vector3(-50.0 + 50.0 * i, 0, 0)
		flag.set_physics_process(false)
		_flags.append(flag)
	return _flags


func _new_hud() -> ObjectiveHud:
	_rules = ConquestRules.new()
	sandbox.add_child(_rules)
	var hud := ObjectiveHud.new(_three_flags(), _rules, Faction.Id.GERMAN)
	_layer.add_child(hud)
	return hud


func _new_panel() -> ReinforcementPanel:
	_manager = ReinforcementManager.new()
	_manager.setup(sandbox, Faction.Id.GERMAN)
	_manager.set_physics_process(false)
	sandbox.add_child(_manager)
	var panel := ReinforcementPanel.new(_manager, Faction.Id.GERMAN)
	_layer.add_child(panel)
	return panel


## Prüft, dass [param control] ganz im sichtbaren Bild liegt.
func _assert_on_screen(control: Control, what: String) -> void:
	var screen := control.get_viewport_rect()
	var rect := control.get_global_rect()
	assert_true(rect.size.x > 0.0 and rect.size.y > 0.0, "%s hat eine Größe: %s" % [what, rect])
	assert_true(rect.position.x >= 0.0, "%s nicht links abgeschnitten: %s im Bild %s" % [what, rect, screen])
	assert_true(rect.position.y >= 0.0, "%s nicht oben abgeschnitten: %s" % [what, rect])
	assert_true(rect.end.x <= screen.size.x, "%s nicht rechts abgeschnitten: %s im Bild %s" % [what, rect, screen])
	assert_true(rect.end.y <= screen.size.y, "%s nicht unten abgeschnitten: %s im Bild %s" % [what, rect, screen])


func test_objective_hud_is_fully_visible_and_centered() -> void:
	var hud := _new_hud()
	await wait_frames(2)
	_assert_on_screen(hud, "Flaggenanzeige")
	var screen := hud.get_viewport_rect()
	var rect := hud.get_global_rect()
	assert_almost(rect.get_center().x, screen.size.x / 2.0, 1.0, "oben in der Mitte: %s im Bild %s" % [rect, screen])
	assert_between(rect.position.y, 0.0, 20.0, "am oberen Rand")
	for row: Dictionary in hud._flag_rows:
		var label: Label = row["label"]
		assert_true(label.get_global_rect().position.x >= 0.0, "Flaggentext im Bild: %s" % label.text)


func test_reinforcement_panel_is_fully_visible_top_right() -> void:
	var panel := _new_panel()
	await wait_frames(2)
	assert_true(panel.is_visible_in_tree(), "Verstärkungsmenü sichtbar")
	_assert_on_screen(panel, "Verstärkungsmenü")
	var screen := panel.get_viewport_rect()
	var rect := panel.get_global_rect()
	assert_almost(rect.end.x, screen.size.x - ReinforcementPanel.MARGIN, 1.0, "rechter Rand: %s im Bild %s" % [rect, screen])
	assert_almost(rect.position.y, ReinforcementPanel.MARGIN, 1.0, "oberer Rand")


func test_hud_and_panel_do_not_overlap() -> void:
	var hud := _new_hud()
	var panel := _new_panel()
	await wait_frames(2)
	assert_false(hud.get_global_rect().intersects(panel.get_global_rect()),
		"Flaggenanzeige %s und Verstärkungsmenü %s überdecken sich nicht" % [hud.get_global_rect(), panel.get_global_rect()])


## Regression (22.12.2026): Mit dem neunten Trupptyp ragte das Menü über die
## Befehlsleiste. Es muss auch mit einigen Anforderungen darüber enden.
func test_panel_ends_above_the_command_bar() -> void:
	var panel := _new_panel()
	panel._queue_label.text = "a\nb\nc"
	panel._queue_label.show()
	panel.set_process(false)
	await wait_frames(2)
	var bar_height := 3 * (CommandBar.BUTTON_SIZE + CommandBar.SPACING) + CommandBar.SELECTION_ICON_SIZE.y
	var bar_top := float(ProjectSettings.get_setting("display/window/size/viewport_height")) - CommandBar.MARGIN - bar_height
	assert_true(panel.get_global_rect().end.y <= bar_top, "Menü endet bei %.0f, Leiste beginnt bei %.0f" % [panel.get_global_rect().end.y, bar_top])


func test_layout_follows_a_window_resize() -> void:
	var hud := _new_hud()
	var panel := _new_panel()
	await wait_frames(2)
	var window := get_window()
	var old_size := window.size
	window.size = Vector2i(1600, 900)
	await wait_frames(2)
	_assert_on_screen(hud, "Flaggenanzeige nach Größenänderung")
	_assert_on_screen(panel, "Verstärkungsmenü nach Größenänderung")
	var screen := panel.get_viewport_rect()
	assert_almost(panel.get_global_rect().end.x, screen.size.x - ReinforcementPanel.MARGIN, 1.0, "bleibt am rechten Rand")
	assert_almost(hud.get_global_rect().get_center().x, screen.size.x / 2.0, 1.0, "bleibt in der Mitte")
	window.size = old_size
	await wait_frames(1)
