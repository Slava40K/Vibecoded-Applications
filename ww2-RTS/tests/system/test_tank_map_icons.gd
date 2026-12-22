extends "res://tests/framework/map_case.gd"
## Panzer-Icons auf der Karte (21.12.2026): Über jedem Panzer, eigen
## (Rechteck) wie feindlich (Raute), steht wie über den Trupps ein Icon mit dem
## Zeichen seines Typs. Ein Klick auf das eigene Icon wählt den Panzer, ein
## zerstörter Panzer verliert sein Icon.
## Spezifikation: Rückmeldung des Nutzers vom 21.12.2026 („das Icon über dem
## Panzer wird aktuell noch nicht angezeigt“).


func _setup() -> GameSetup:
	return scene.get_node(^"GameSetup") as GameSetup


func _layer() -> SquadIconLayer:
	return player_controller()._selection_box.get_parent().get_node("SquadIcons") as SquadIconLayer


## Fordert einen Panzer für [param faction] an, lässt ihn sofort eintreffen und
## liefert ihn (oder [code]null[/code]).
func _arrive_tank(faction: Faction.Id) -> Tank:
	var manager := _setup().get_node_or_null(^"Reinforcements") as ReinforcementManager
	var type := TankTypes.all_for(faction)[0]
	manager.add_points(faction, type.cost)
	var arrived := watch(manager.tank_arrived)
	if not manager.request(faction, type.id):
		return null
	manager._physics_process(manager.tank_delivery_time + 0.1)
	await wait_frames(5)
	return arrived["args"][0][0] if int(arrived["count"]) > 0 else null


func _look_at(tank: Tank) -> void:
	var rig := camera().get_parent().get_parent() as Node3D
	rig.global_position = Vector3(tank.global_position.x, rig.global_position.y, tank.global_position.z)
	await wait_frames(3)


func _assert_icon_above(icon: TankIcon, tank: Tank) -> void:
	var expected := camera().unproject_position(tank.global_position + Vector3.UP * SquadIconLayer.TANK_ICON_HEIGHT)
	assert_almost((icon.position + icon.size / 2.0).distance_to(expected), 0.0, 2.0, "Icon sitzt über dem Panzer")
	assert_true(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(icon.position + icon.size / 2.0), "Icon im Bild")


func test_player_tank_shows_a_friendly_icon_above_it() -> void:
	var tank: Tank = await _arrive_tank(_setup().player_faction)
	if tank == null:
		fail("kein Panzer eingetroffen")
		return
	await _look_at(tank)
	var icon := _layer().get_tank_icon(tank)
	assert_not_null(icon, "Icon für den eigenen Panzer")
	if icon == null:
		return
	assert_false(icon.is_hostile(), "eigener Panzer: Rechteck")
	assert_true(icon.visible, "Icon sichtbar")
	_assert_icon_above(icon, tank)
	var expected := TankIcon.texture_for(tank.get_blueprint().id, false)
	assert_not_null(expected, "Zeichen des Panzertyps vorhanden")
	assert_true(icon._texture == expected, "Icon zeigt das Zeichen des Panzertyps")


func test_enemy_tank_shows_a_hostile_icon_above_it() -> void:
	var faction := Faction.opponent_of(_setup().player_faction)
	var tank: Tank = await _arrive_tank(faction)
	if tank == null:
		fail("kein feindlicher Panzer eingetroffen")
		return
	await _look_at(tank)
	var icon := _layer().get_tank_icon(tank)
	assert_not_null(icon, "Icon für den feindlichen Panzer")
	if icon == null:
		return
	assert_true(icon.is_hostile(), "feindlicher Panzer: Raute")
	assert_eq(icon.visible, tank.is_visible_in_tree(), "Icon folgt der Sichtbarkeit des Panzers")
	if icon.visible:
		_assert_icon_above(icon, tank)


func test_clicking_the_own_icon_selects_the_tank_and_highlights_it() -> void:
	var tank: Tank = await _arrive_tank(_setup().player_faction)
	if tank == null:
		fail("kein Panzer eingetroffen")
		return
	await _look_at(tank)
	var icon := _layer().get_tank_icon(tank)
	if icon == null:
		fail("kein Icon")
		return
	var pc := player_controller()
	pc.get_selection().select_only(player_squads()[0])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	icon._gui_input(click)
	await wait_frames(2)
	assert_true(tank.is_selected(), "Panzer ausgewählt")
	assert_true(pc.get_selection().is_empty(), "Trupp-Auswahl aufgehoben")
	assert_true(icon.is_highlighted(), "Icon hervorgehoben")
	assert_eq(icon.get_outline_width(), SquadIcon.OUTLINE_FULL, "weiße Umrandung wie bei den Trupps")
	(get_tree().get_first_node_in_group(TankController.GROUP) as TankController).get_selection().clear()
	await wait_frames(2)
	assert_false(icon.is_highlighted(), "nach Abwahl nicht mehr hervorgehoben")
	assert_eq(icon.get_outline_width(), 0.0, "nach Abwahl keine Umrandung")


func test_destroyed_tank_loses_its_icon() -> void:
	var tank: Tank = await _arrive_tank(_setup().player_faction)
	if tank == null:
		fail("kein Panzer eingetroffen")
		return
	await wait_frames(2)
	assert_not_null(_layer().get_tank_icon(tank), "Icon vorhanden")
	tank.destroy()
	await wait_frames(2)
	assert_null(_layer().get_tank_icon(tank), "Icon nach Zerstörung entfernt")
