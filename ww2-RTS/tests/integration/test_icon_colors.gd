extends "res://tests/framework/integration_case.gd"
## Icon-Farben nach Seite: eigene Einheiten immer blass blau, Feinde immer
## blass rot, Auswahl als weiße Umrandung (Vorgabe des Nutzers vom 22.12.2026).
## Ob Auswahl und Klicks beim richtigen Icon ankommen, prüfen
## system/test_controls_and_hud und system/test_tank_map_icons.

## Kennungen der Seite in den Dateinamen der Grafiken.
const SIDES: Array[String] = ["friendly", "hostile"]


func test_side_colors_are_pale_blue_and_pale_red() -> void:
	var own := SquadIcon.side_color(false)
	var enemy := SquadIcon.side_color(true)
	assert_true(own.b > own.g and own.g > own.r, "eigene Icons blau")
	assert_true(enemy.r > enemy.g and enemy.r > enemy.b, "gegnerische Icons rot")
	for color: Color in [own, enemy]:
		assert_between(color.s, 0.2, 0.6, "blass, aber klar farbig")
		assert_true(color.a >= 0.9, "gut sichtbar statt halb durchsichtig")


func test_outline_is_opaque_white_and_partial_is_thinner() -> void:
	assert_eq(SquadIcon.COLOR_OUTLINE, Color.WHITE, "Umrandung rein weiß und deckend")
	assert_true(SquadIcon.OUTLINE_FULL >= 3.0, "ganzer Trupp: kräftige Umrandung")
	assert_between(SquadIcon.OUTLINE_PARTIAL, 0.5, SquadIcon.OUTLINE_FULL - 1.0, "einzelne Soldaten: deutlich dünner")


## Die Grafiken werden nur eingefärbt. Nur mit weißen Grafiken kommt die Farbe
## der Seite unverfälscht an, für jeden Trupptyp (auch Sanitäter) und Panzertyp.
func test_every_icon_texture_is_white_and_specific_to_its_type() -> void:
	var paths: Array[String] = []
	for side in SIDES:
		for type_id in SquadTypes.ORDER:
			paths.append(SquadIcon.TEXTURE_PATTERN % [type_id, side])
		for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
			for type in TankTypes.all_for(faction):
				paths.append(TankIcon.TEXTURE_PATTERN % [type.id, side])
	for path in paths:
		assert_true(ResourceLoader.exists(path), "Grafik vorhanden: %s" % path)
		if not ResourceLoader.exists(path):
			continue
		var image := (load(path) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		var tinted := 0
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y)
				if pixel.a > 0.5 and pixel.s > 0.05:
					tinted += 1
		assert_eq(tinted, 0, "Grafik ohne Eigenfarbe: %s" % path)


func test_outline_width_follows_selection_state() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD, 6, true)
	var icon := SquadIcon.new(squad, null, false)
	assert_eq(icon.get_outline_width(), 0.0, "nicht ausgewählt: keine Umrandung")
	icon.set_highlight(SquadIcon.Highlight.PARTIAL)
	assert_eq(icon.get_outline_width(), SquadIcon.OUTLINE_PARTIAL, "einzelne Soldaten: dünn")
	icon.set_highlight(SquadIcon.Highlight.FULL)
	assert_eq(icon.get_outline_width(), SquadIcon.OUTLINE_FULL, "ganzer Trupp: kräftig")
	icon.free()
	var single := SoldierIcon.new(squad.alive_soldiers()[0], null)
	assert_eq(single.get_outline_width(), 0.0, "Soldat nicht ausgewählt")
	single.set_selected(true)
	assert_eq(single.get_outline_width(), SoldierIcon.OUTLINE_SELECTED, "Soldat ausgewählt: Umrandung")
	single.free()


func test_squad_bar_shows_its_sign_in_the_side_color() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD, 6, true)
	var button := SquadButton.new(squad, 1)
	add_child(button)
	for state: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color"]:
		assert_eq(button.get_theme_color(state), SquadIcon.side_color(false), "Truppleiste blass blau: %s" % state)
	button.free()
