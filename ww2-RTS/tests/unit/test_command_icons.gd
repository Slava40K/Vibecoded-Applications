extends "res://tests/framework/test_case.gd"
## Piktogramme der Befehls- und Truppleiste ([CommandIcons]).


func test_every_icon_renders_at_requested_size() -> void:
	for id: StringName in CommandIcons.ids():
		var tex := CommandIcons.texture(id, 32)
		assert_not_null(tex, "Piktogramm „%s“ wird erzeugt" % id)
		if tex:
			assert_eq(tex.get_size(), Vector2(32, 32), "Größe von „%s“" % id)


func test_default_size() -> void:
	var tex := CommandIcons.texture(&"move")
	assert_eq(tex.get_size(), Vector2(CommandIcons.DEFAULT_SIZE, CommandIcons.DEFAULT_SIZE), "Standardgröße")


func test_icons_are_not_empty() -> void:
	for id: StringName in CommandIcons.ids():
		var image := CommandIcons.texture(id, 24).get_image()
		var visible := 0
		for y in image.get_height():
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.5:
					visible += 1
		assert_between(visible, 20, 24 * 24 - 20, "„%s“ zeigt ein Zeichen und füllt nicht alles" % id)


func test_icons_are_white_for_tinting() -> void:
	var image := CommandIcons.texture(&"attack", 24).get_image()
	var c := image.get_pixel(12, 12)
	assert_true(c.r > 0.9 and c.g > 0.9 and c.b > 0.9, "weiß, damit der Knopf einfärben kann: %s" % c)


func test_textures_are_shared() -> void:
	assert_true(CommandIcons.texture(&"stop", 20) == CommandIcons.texture(&"stop", 20), "gleiche Textur je Kennung und Größe")
	assert_false(CommandIcons.texture(&"stop", 20) == CommandIcons.texture(&"stop", 21), "andere Größe, andere Textur")


func test_unknown_id() -> void:
	assert_false(CommandIcons.has_icon(&"gibt_es_nicht"), "unbekannt")
	assert_null(CommandIcons.texture(&"gibt_es_nicht"), "keine Textur")
	assert_eq(CommandIcons.svg_for(&"gibt_es_nicht"), "", "kein SVG")


func test_every_command_and_squad_status_has_an_icon() -> void:
	for id: StringName in CommandBar.BUTTON_NAMES:
		assert_true(CommandIcons.has_icon(id), "Befehl „%s“ hat ein Piktogramm" % CommandBar.BUTTON_NAMES[id])
	for id: StringName in [&"hold_fire", &"attack", &"rejoin"]:
		assert_true(CommandIcons.has_icon(id), "Truppzustand „%s“ hat ein Piktogramm" % id)
