extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für FogOfWar (Nebel des Krieges) und den Klickschutz des UnitPicker.
##
## Spezifikation (HANDOFF.md „Sichtsystem“; docs/ARCHITEKTUR.md „Sicht“ Punkt 6; Doc-Kommentar
## in scripts/vision/fog_of_war.gd): Der Nebel schaltet `visible` am Soldaten-Knoten der
## Gegner um. Gegner, die gerade kein Spieler-Trupp sieht, werden ausgeblendet und lassen
## sich nicht anklicken. Gefallene behalten ihren letzten Zustand. Im Debug-Build schaltet
## F8 den Nebel aus und ein.

var fog: FogOfWar


func _add_fog(viewer: Faction.Id = Faction.Id.GERMAN) -> FogOfWar:
	fog = FogOfWar.new(viewer)
	sandbox.add_child(fog)
	return fog


func _f8(pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F8
	event.keycode = KEY_F8
	event.pressed = pressed
	return event


# ---------------------------------------------------------------- Ausblenden und Aufdecken

func test_fog_node_basics() -> void:
	_add_fog()
	assert_eq(String(fog.name), "FogOfWar", "Knotenname")
	assert_true(fog.is_enabled(), "Nebel ist anfangs aktiv")


func test_unseen_enemy_is_hidden() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	assert_true(enemy.visible, "Vorbedingung: ohne Nebel sichtbar")
	_add_fog()
	await wait_frames(5)
	assert_false(enemy.visible, "ungesehener Gegner ist ausgeblendet")
	assert_true(own.visible, "eigener Soldat bleibt sichtbar")
	await wait_seconds(1.5)
	assert_false(enemy.visible, "bleibt ausgeblendet, solange ihn niemand sieht")
	assert_true(own.visible, "eigener Soldat weiterhin sichtbar")


func test_spotted_enemy_is_shown() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	_add_fog()
	assert_true(await wait_seen(own, enemy), "Vorbedingung: Gegner entdeckt")
	await wait_frames(2)
	assert_true(enemy.visible, "entdeckter Gegner ist sichtbar")
	assert_true(own.visible, "eigener Soldat sichtbar")


func test_enemy_is_hidden_again_after_contact_is_lost() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	_add_fog()
	await wait_seen(own, enemy)
	await wait_frames(2)
	assert_true(enemy.visible, "Vorbedingung: sichtbar")
	wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	await wait_seconds(1.5)
	assert_false(sees(own, enemy), "Vorbedingung: Kontakt verloren")
	assert_false(enemy.visible, "ohne Kontakt wieder ausgeblendet")


func test_hidden_enemy_appears_when_spotted_later() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	var blocker := wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	_add_fog()
	await wait_seconds(0.5)
	assert_false(enemy.visible, "Vorbedingung: ausgeblendet")
	blocker.free()
	await wait_seen(own, enemy)
	await wait_frames(2)
	assert_true(enemy.visible, "nach dem Entdecken eingeblendet")


func test_own_soldiers_stay_visible_even_if_enemy_cannot_see_them() -> void:
	var own := german(Vector3(0, 0, 100), Stance.Id.PRONE)
	var enemy := soviet(Vector3(0, 0, -100), Stance.Id.PRONE)  # 200 m, beide liegend: keiner sieht den anderen
	_add_fog()
	await wait_seconds(1.0)
	assert_false(sees(enemy, own), "Vorbedingung: Gegner sieht den eigenen Soldaten nicht")
	assert_true(own.visible, "eigene Soldaten sind immer sichtbar")
	assert_false(enemy.visible, "der ungesehene Gegner nicht")


func test_only_seen_members_of_a_squad_are_shown() -> void:
	var own := german(Vector3(0, 0, 60))
	var soviets := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	var members := soviets.alive_soldiers()
	wall(Vector3(-30, 0, 20), Vector3(40, 6, 1))  # verdeckt x < -10
	for i in members.size():
		sandbox.place(members[i], Vector3(-25.0 if i < 4 else 15.0 + i, 0, 0))
	_add_fog()
	await wait_seconds(1.0)
	for i in members.size():
		if i < 4:
			assert_false(members[i].visible, "Soldat %d hinter der Wand ausgeblendet" % i)
		else:
			assert_true(members[i].visible, "Soldat %d im Freien sichtbar" % i)
	assert_true(own.visible, "eigener Soldat sichtbar")


func test_enemy_squad_spawned_later_is_hidden_too() -> void:
	german(Vector3(0, 0, 50))
	wall(Vector3(0, 0, 0), Vector3(60, 6, 1))
	_add_fog()
	await wait_frames(5)
	var late := sandbox.spawn_squad("Nachzügler", Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK)
	await wait_frames(5)
	for soldier in late.alive_soldiers():
		assert_false(soldier.visible, "später aufgestellter Gegner %s ausgeblendet" % soldier.name)


func test_fog_from_soviet_point_of_view() -> void:
	var german_soldier := german(Vector3(0, 0, 50))
	var soviet_soldier := soviet(Vector3(0, 0, -50))
	wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	_add_fog(Faction.Id.SOVIET)
	await wait_frames(5)
	assert_false(german_soldier.visible, "aus sowjetischer Sicht ist der Deutsche ausgeblendet")
	assert_true(soviet_soldier.visible, "der Sowjet bleibt sichtbar")


func test_fog_is_display_only() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	_add_fog()
	await wait_frames(5)
	assert_false(enemy.visible, "Vorbedingung: ausgeblendet")
	assert_true(enemy.is_alive(), "ausgeblendeter Gegner lebt weiter")
	assert_true(enemy.is_physics_processing(), "und handelt weiter")
	assert_has(enemy.get_squad().alive_soldiers(), enemy, "und zählt weiter zu seinem Trupp")
	assert_true(own.visible, "eigener Soldat sichtbar")


# ---------------------------------------------------------------- Gefallene

func test_enemy_killed_while_seen_stays_visible() -> void:
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	_add_fog()
	await wait_seen(own, enemy)
	await wait_frames(2)
	kill(enemy)
	await wait_seconds(2.0)
	assert_true(enemy.visible, "wer gesehen fällt, bleibt als Gefallener sichtbar")


func test_enemy_killed_unseen_stays_hidden() -> void:
	german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	var blocker := wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	_add_fog()
	await wait_frames(5)
	assert_false(enemy.visible, "Vorbedingung: ausgeblendet")
	kill(enemy)
	blocker.free()
	await wait_seconds(1.5)
	assert_false(enemy.visible, "wer ungesehen fällt, bleibt verborgen")


# ---------------------------------------------------------------- F8 (Debug)

func test_f8_toggles_fog() -> void:
	if not OS.is_debug_build():
		skip("F8 gibt es nur im Debug-Build")
		return
	var own := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, -50))
	wall(Vector3(0, 0, 0), Vector3(40, 6, 1))
	_add_fog()
	await wait_frames(5)
	assert_false(enemy.visible, "Vorbedingung: ausgeblendet")
	fog._unhandled_input(_f8())
	assert_false(fog.is_enabled(), "F8 schaltet den Nebel aus")
	await wait_frames(3)
	assert_true(enemy.visible, "ohne Nebel ist auch der ungesehene Gegner sichtbar")
	assert_true(own.visible, "eigener Soldat sichtbar")
	assert_false(sees(own, enemy), "die Spiellogik hängt nicht am Nebel: weiterhin unentdeckt")
	fog._unhandled_input(_f8())
	assert_true(fog.is_enabled(), "F8 schaltet den Nebel wieder ein")
	await wait_frames(3)
	assert_false(enemy.visible, "mit Nebel wieder ausgeblendet")


func test_f8_release_and_other_keys_do_not_toggle() -> void:
	_add_fog()
	fog._unhandled_input(_f8(false))
	assert_true(fog.is_enabled(), "Loslassen von F8 schaltet nicht um")
	var other := InputEventKey.new()
	other.physical_keycode = KEY_F9
	other.pressed = true
	fog._unhandled_input(other)
	assert_true(fog.is_enabled(), "F9 gehört Audio und schaltet den Nebel nicht um")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	fog._unhandled_input(mouse)
	assert_true(fog.is_enabled(), "Mausklick schaltet nicht um")


func test_f8_through_input_pipeline() -> void:
	if not OS.is_debug_build():
		skip("F8 gibt es nur im Debug-Build")
		return
	assert_true(InputMap.has_action(&"toggle_fog_of_war"), "Aktion toggle_fog_of_war registriert")
	_add_fog()
	get_viewport().push_input(_f8())
	assert_false(fog.is_enabled(), "F8 erreicht den Nebel über die echte Eingabeverarbeitung")
	get_viewport().push_input(_f8(false))
	get_viewport().push_input(_f8())
	assert_true(fog.is_enabled(), "zweites F8 schaltet wieder ein")


# ---------------------------------------------------------------- Anklicken (UnitPicker)

func test_undiscovered_enemy_cannot_be_clicked() -> void:
	add_camera(Vector3.ZERO, 120.0)
	var own_squad := sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true)
	var enemy := soviet(Vector3(0, 0, -50))
	var blocker := wall(Vector3(0, 0, 0), Vector3(60, 6, 1))
	await wait_seconds(0.5)
	var picker := UnitPicker.new(get_viewport())
	assert_null(picker.enemy_squad_at(screen_of(enemy)), "unentdeckter Gegner lässt sich nicht anklicken")
	blocker.free()
	assert_true(await wait_seen(own_squad.alive_soldiers()[0], enemy), "Vorbedingung: entdeckt")
	assert_eq(picker.enemy_squad_at(screen_of(enemy)), enemy.get_squad(), "entdeckter Gegner lässt sich anklicken")
	assert_null(picker.enemy_squad_at(screen_of(enemy) + Vector2(200, 0)), "daneben geklickt: kein Trupp")


func test_only_discovered_members_make_a_squad_clickable() -> void:
	add_camera(Vector3.ZERO, 120.0)
	sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 8, true)
	var soviets := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	var members := soviets.alive_soldiers()
	wall(Vector3(-40, 0, 20), Vector3(40, 6, 1))  # verdeckt x < -20
	for i in members.size():
		sandbox.place(members[i], Vector3(-40.0 if i < 4 else 20.0 + i * 2.0, 0, -10))
	await wait_seconds(1.0)
	var picker := UnitPicker.new(get_viewport())
	assert_null(picker.enemy_squad_at(screen_of(members[0])), "Klick auf einen verborgenen Soldaten trifft nichts")
	assert_eq(picker.enemy_squad_at(screen_of(members[6])), soviets, "Klick auf einen entdeckten Soldaten trifft den Trupp")
