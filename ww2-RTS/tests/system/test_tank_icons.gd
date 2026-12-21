extends "res://tests/framework/map_case.gd"
## Panzer-Zeichen im HUD auf der echten Karte (21.12.2026): Jeder Panzertyp hat
## ein eigenes Zeichen für eigene und feindliche Panzer im Stil der Trupps.
## Ein eingetroffener Panzer des Spielers bekommt einen Knopf in der
## Trupp-Leiste unten links (unter den Trupps, mit Zeichen und Kurznamen); ein
## Klick wählt ihn. Die Befehlsleiste zeigt Zeichen und Namen der ausgewählten
## Panzer und Trupps. Ein zerstörter Panzer verschwindet aus der Leiste.
## Spezifikation: Auftrag des Nutzers vom 21.12.2026 („Panzer hat noch kein Icon“).


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _manager() -> ReinforcementManager:
	return _setup().get_node_or_null(^"Reinforcements") as ReinforcementManager


func _panel() -> SquadPanel:
	return scene.get_node(^"HUD/SquadPanel") as SquadPanel


func _bar() -> CommandBar:
	var pc := player_controller()
	return pc._selection_box.get_parent().get_node("CommandBar") as CommandBar


## Fordert einen Panzer des Spielers an, lässt ihn sofort eintreffen und
## liefert ihn (oder [code]null[/code]).
func _arrive_player_tank() -> Tank:
	var manager := _manager()
	var faction := _setup().player_faction
	var type := TankTypes.all_for(faction)[0]
	manager.add_points(faction, type.cost)
	var arrived := watch(manager.tank_arrived)
	if not manager.request(faction, type.id):
		return null
	manager._physics_process(manager.tank_delivery_time + 0.1)
	await wait_frames(5)
	return arrived["args"][0][0] if int(arrived["count"]) > 0 else null


func test_every_tank_type_has_its_own_icon_for_both_sides() -> void:
	var seen: Array[String] = []
	for type in TankTypes.all():
		for hostile in [false, true]:
			var path := TankButton.TEXTURE_PATTERN % [type.id, "hostile" if hostile else "friendly"]
			assert_true(ResourceLoader.exists(path), "Zeichen %s" % path)
			var texture := TankButton.texture_for(type.id, hostile)
			assert_not_null(texture, "lädt %s" % path)
			if texture:
				assert_eq(texture.get_size(), Vector2(80, 56), "Größe wie die Trupp-Zeichen")
				assert_eq(texture.resource_path, path, "eigenes Zeichen, nicht das allgemeine")
				assert_not_has(seen, texture.resource_path, "jedes Zeichen nur einmal")
				seen.append(texture.resource_path)
	assert_not_null(TankButton.texture_for(&"unbekannt", false), "allgemeines Panzerzeichen als Rückfall")


func test_player_tank_gets_a_button_with_icon_below_the_squads() -> void:
	var tank: Tank = await _arrive_player_tank()
	assert_not_null(tank, "Panzer eingetroffen")
	if tank == null:
		return
	await wait_frames(2)
	var button := _panel().get_tank_button(tank)
	assert_not_null(button, "Knopf in der Trupp-Leiste")
	if button == null:
		return
	assert_true(button.icon == TankButton.texture_for(TankButton.type_id_of(tank), false), "Zeichen des Panzertyps")
	assert_true(button.text.begins_with(TankTypes.get_type(TankButton.type_id_of(tank)).short_name), "Kurzname: %s" % button.text)
	var last_squad := -1
	for child in _panel().get_children():
		if child is SquadButton:
			last_squad = maxi(last_squad, child.get_index())
	assert_true(button.get_index() > last_squad, "unter den Trupps")
	assert_true(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(button.get_global_rect()), "ganz im Bild")


func test_clicking_the_tank_button_selects_the_tank_and_the_bar_shows_its_icon() -> void:
	var tank: Tank = await _arrive_player_tank()
	if tank == null:
		fail("kein Panzer eingetroffen")
		return
	await wait_frames(2)
	var button := _panel().get_tank_button(tank)
	if button == null:
		fail("kein Knopf")
		return
	var pc := player_controller()
	pc.get_selection().select_only(player_squads()[0])
	button._pressed()
	await wait_frames(2)
	assert_true(tank.is_selected(), "Panzer ausgewählt")
	assert_true(pc.get_selection().is_empty(), "Trupp-Auswahl aufgehoben")
	assert_true(button.button_pressed, "Knopf zeigt die Auswahl")
	assert_true(_bar()._info.text.contains(TankButton.short_name_of(tank)), "Befehlsleiste nennt den Panzer: %s" % _bar()._info.text)
	assert_eq(_bar().get_selection_textures(), [TankButton.texture_for(TankButton.type_id_of(tank), false)] as Array[Texture2D],
		"Befehlsleiste zeigt das Zeichen des Panzers")
	pc.get_selection().select_only(player_squads()[0])
	await wait_frames(2)
	assert_eq(_bar().get_selection_textures().size(), 2, "Trupp und Panzer: zwei Zeichen")
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	controller.get_selection().clear()
	pc.get_selection().clear()
	await wait_frames(2)
	assert_false(button.button_pressed, "Knopf nach Abwahl gelöst")
	assert_eq(_bar().get_selection_textures().size(), 0, "ohne Auswahl keine Zeichen")


func test_destroyed_tank_leaves_the_bar() -> void:
	var tank: Tank = await _arrive_player_tank()
	if tank == null:
		fail("kein Panzer eingetroffen")
		return
	await wait_frames(2)
	assert_not_null(_panel().get_tank_button(tank), "Knopf vorhanden")
	tank.destroy()
	await wait_frames(2)
	assert_null(_panel().get_tank_button(tank), "Knopf nach Zerstörung entfernt")
