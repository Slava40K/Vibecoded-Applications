extends "res://tests/framework/map_case.gd"
## Systemtests auf der echten Karte: Zeichen an Häusern, wenn ein eigener
## Trupp auf mehrere Häuser verteilt ist, Auswahl per Klick auf ein Zeichen
## und eine Zeile je Haus in der Befehlsleiste.


func before_each() -> void:
	player_controller().get_selection().clear()
	for squad in enemy_squads():
		squad.execute_fire_mode(true)
	for squad in player_squads():
		squad.execute_fire_mode(true)
		squad.execute_rejoin()
		for soldier in squad.alive_soldiers():
			soldier.get_cover_reservation().release()  # Plätze aus dem vorigen Test freigeben


## Ebene mit den Häuserzeichen.
func _layer() -> HouseMarkerLayer:
	return scene.find_child("HouseMarkers", true, false) as HouseMarkerLayer


## Befehlsleiste.
func _bar() -> CommandBar:
	return scene.find_child("CommandBar", true, false) as CommandBar


## Häuser der Karte mit Fensterplätzen (aus house.tscn), nach Name sortiert.
func _houses() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(BuildingLocator.GROUP):
		if node is Node3D and node.has_node("CoverPoints"):
			result.append(node)
	result.sort_custom(func(a: Node3D, b: Node3D) -> bool: return BuildingLocator.house_name(a) < BuildingLocator.house_name(b))
	return result


## Freie Deckungspunkte von [param house].
func _free_covers(house: Node3D) -> Array[CoverPoint]:
	var result: Array[CoverPoint] = []
	for child in house.get_node("CoverPoints").get_children():
		var cover := child as CoverPoint
		if cover and cover.is_free():
			result.append(cover)
	return result


## Setzt [param soldier] in den Deckungspunkt [param cover] (wie bei Ankunft).
func _put_in_cover(soldier: Soldier, cover: CoverPoint) -> void:
	soldier.global_position = cover.global_position
	soldier.velocity = Vector3.ZERO
	soldier.get_cover_reservation().reserve(cover)
	soldier.get_cover_reservation().occupy()
	soldier.change_state(SoldierInCoverState.new(soldier, cover))


## Verteilt die eingegliederten Soldaten des ersten Spieler-Trupps: die ersten
## [param first] in Haus [param a], den Rest in Haus [param b].
func _spread(squad: Squad, a: Node3D, b: Node3D, first: int) -> Dictionary:
	var members := squad.attached_soldiers()
	var covers_a := _free_covers(a)
	var covers_b := _free_covers(b)
	var in_a: Array[Soldier] = []
	var in_b: Array[Soldier] = []
	for i in members.size():
		if i < first:
			_put_in_cover(members[i], covers_a[i])
			in_a.append(members[i])
		else:
			_put_in_cover(members[i], covers_b[i - first])
			in_b.append(members[i])
	return {"a": in_a, "b": in_b}


func _marker_for(building: Node3D) -> HouseMarker:
	for marker in _layer().get_markers():
		if marker.get_building() == building:
			return marker
	return null


func _click(marker: HouseMarker, shift: bool = false) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.shift_pressed = shift
	marker._gui_input(down)


func test_layer_is_installed_above_squad_icons() -> void:
	var layer := _layer()
	assert_not_null(layer, "Ebene HouseMarkers im HUD")
	var icons := scene.find_child("SquadIcons", true, false)
	assert_not_null(icons)
	assert_eq(layer.get_parent(), icons.get_parent(), "gleiche HUD-Ebene")
	assert_true(layer.get_index() > icons.get_index(), "Häuserzeichen liegen über den Trupp-Icons (klickbar)")
	assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "die Ebene selbst schluckt keine Klicks")


func test_every_house_has_a_unique_name() -> void:
	var names: Dictionary = {}
	for node in get_tree().get_nodes_in_group(BuildingLocator.GROUP):
		var name := BuildingLocator.house_name(node)
		assert_true(name.begins_with("Haus "), "Name beginnt mit Haus: %s" % name)
		assert_false(names.has(name), "Name doppelt: %s" % name)
		names[name] = true
	assert_true(names.size() >= 2, "Karte hat Häuser")


func test_house_names_refer_to_flags() -> void:
	var flags := get_tree().get_nodes_in_group(&"capture_points")
	assert_true(flags.size() > 0, "Karte hat Flaggen")
	for house in _houses():
		var name := BuildingLocator.house_name(house)
		var refers := name.contains(" bei ") or name.contains(" an Flagge")
		assert_true(refers, "Name nennt eine Flagge: %s" % name)


func test_soldier_in_window_cover_is_in_that_house() -> void:
	var squad := player_squads()[0]
	var house := _houses()[0]
	var soldier := squad.attached_soldiers()[0]
	_put_in_cover(soldier, _free_covers(house)[0])
	assert_eq(BuildingLocator.building_of(soldier), house)
	soldier.get_cover_reservation().release()
	assert_eq(BuildingLocator.building_of(soldier), house, "ohne Deckungsplatz zählt der Grundriss")
	soldier.global_position = house.global_position + Vector3(40, 0, 40)
	assert_null(BuildingLocator.building_of(soldier), "draußen in keinem Haus")


func test_spread_squad_gets_one_marker_per_house_and_click_selects() -> void:
	var squad := player_squads()[0]
	var houses := _houses()
	var a := houses[0]
	var b := houses[1]
	var parts := _spread(squad, a, b, 3)
	var in_a: Array[Soldier] = parts["a"]
	var in_b: Array[Soldier] = parts["b"]
	_layer().update_markers()
	var markers := _layer().get_markers().filter(func(m: HouseMarker) -> bool: return m.get_squad() == squad)
	assert_eq(markers.size(), 2, "ein Zeichen je Haus")
	var marker_a := _marker_for(a)
	var marker_b := _marker_for(b)
	assert_not_null(marker_a)
	assert_not_null(marker_b)
	assert_eq(marker_a.get_count(), in_a.size(), "Zahl im Zeichen = Soldaten im Haus")
	assert_eq(marker_b.get_count(), in_b.size())
	assert_true(marker_a.tooltip_text.begins_with(BuildingLocator.house_name(a)), "Tooltip nennt das Haus")
	# Lage: jedes Bild über seinem Haus.
	await wait_frames(2)
	var cam := camera()
	var point := BuildingLocator.marker_point(a, HouseMarkerLayer.MARKER_HEIGHT)
	var expected := cam.unproject_position(point)
	assert_eq(marker_a.visible, not cam.is_position_behind(point), "sichtbar, solange das Haus vor der Kamera liegt")
	if marker_a.visible:
		assert_almost((marker_a.position + marker_a.size / 2.0).distance_to(expected), 0.0, 1.5, "Zeichen steht über dem Haus")
	# Klick wählt genau diese Soldaten.
	var selection := player_controller().get_selection()
	_click(marker_a)
	assert_eq(selection.get_squads().size(), 0, "kein ganzer Trupp")
	assert_eq(selection.get_soldiers().size(), in_a.size())
	for soldier in in_a:
		assert_has(selection.get_soldiers(), soldier)
	assert_true(marker_a.is_selected(), "angeklicktes Zeichen leuchtet")
	assert_false(marker_b.is_selected())
	# Shift + Klick nimmt das zweite Haus dazu, noch einmal heraus.
	_click(marker_b, true)
	assert_eq(selection.get_soldiers().size(), in_a.size() + in_b.size())
	assert_true(marker_b.is_selected())
	_click(marker_b, true)
	assert_eq(selection.get_soldiers().size(), in_a.size(), "Shift + Klick nimmt sie wieder heraus")
	# Ganzer Trupp ausgewählt: Shift + Klick nimmt nur dieses Haus heraus.
	selection.select_only(squad)
	assert_true(marker_a.is_selected() and marker_b.is_selected(), "ganzer Trupp: beide leuchten")
	_click(marker_a, true)
	assert_false(selection.has(squad), "Trupp in Einzelsoldaten aufgelöst")
	assert_eq(selection.get_soldiers().size(), in_b.size(), "nur noch die Soldaten im zweiten Haus")
	selection.clear()


func test_command_bar_lists_one_line_per_house() -> void:
	var squad := player_squads()[0]
	var houses := _houses()
	var a := houses[0]
	var b := houses[1]
	var parts := _spread(squad, a, b, 3)
	var selection := player_controller().get_selection()
	selection.select_only(squad)
	var text := _bar()._info.text
	assert_true(text.begins_with("Auswahl: "), "erste Zeile bleibt die Auswahl")
	assert_true(text.contains("%s: %d" % [BuildingLocator.house_name(a), (parts["a"] as Array).size()]), "Zeile für Haus A: " + text)
	assert_true(text.contains("%s: %d" % [BuildingLocator.house_name(b), (parts["b"] as Array).size()]), "Zeile für Haus B: " + text)
	assert_false(text.contains("Im Freien"), "alle stecken in Häusern")
	# Ein Soldat geht hinaus: Zeile "Im Freien" erscheint nach kurzer Zeit von selbst.
	var leaver: Soldier = (parts["b"] as Array)[0]
	leaver.get_cover_reservation().release()
	leaver.global_position = b.global_position + Vector3(30, 0, 30)
	await wait_seconds(CommandBar.LOCATION_INTERVAL + 0.2)
	leaver.global_position = b.global_position + Vector3(30, 0, 30)
	text = _bar()._info.text
	assert_null(BuildingLocator.building_of(leaver), "Soldat steht draußen")
	assert_true(text.contains("Im Freien: 1"), "Zeile für Draußen: " + text)
	selection.clear()
	assert_false(_bar()._info.text.contains("Haus"), "ohne Auswahl keine Häuserzeilen")


func test_no_markers_when_whole_squad_in_one_house_or_detached() -> void:
	var squad := player_squads()[0]
	var house := _houses()[2]
	var members := squad.attached_soldiers()
	var covers := _free_covers(house)
	var count := mini(members.size(), covers.size())
	for i in count:
		_put_in_cover(members[i], covers[i])
	for i in range(count, members.size()):
		squad.set_member_detached(members[i], true)  # wer keinen Platz hat, ist eigenständig
	_layer().update_markers()
	assert_eq(_layer().get_markers().filter(func(m: HouseMarker) -> bool: return m.get_squad() == squad).size(), 0,
		"ganzer (eingegliederter) Trupp in einem Haus: das Trupp-Icon reicht")
	# Zwei davon werden eigenständig und gehen in ein anderes Haus: zählt nicht mit.
	var other := _houses()[3]
	var other_covers := _free_covers(other)
	for i in 2:
		squad.set_member_detached(members[i], true)
		_put_in_cover(members[i], other_covers[i])
	_layer().update_markers()
	assert_eq(_layer().get_markers().filter(func(m: HouseMarker) -> bool: return m.get_squad() == squad).size(), 0,
		"eigenständige Soldaten haben ihr eigenes Icon")
	# Eingliedern: jetzt ist der Trupp auf zwei Häuser verteilt.
	squad.execute_rejoin()
	_layer().update_markers()
	var markers := _layer().get_markers().filter(func(m: HouseMarker) -> bool: return m.get_squad() == squad)
	assert_true(markers.size() >= 2, "nach dem Eingliedern ein Zeichen je Haus")
	var marker := _marker_for(other)
	assert_not_null(marker, "Zeichen am zweiten Haus")
	if marker:
		assert_eq(marker.get_count(), 2)
