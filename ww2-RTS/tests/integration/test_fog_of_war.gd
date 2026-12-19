extends "res://tests/framework/integration_case.gd"
## Block A: Nebel des Krieges (FogOfWar) in der Sandbox.
## Spezifikation: docs/ARCHITEKTUR.md, Abschnitt Sichtsystem.

var _fog: FogOfWar


func before_each() -> void:
	await super.before_each()
	_fog = FogOfWar.new(Faction.Id.GERMAN)
	sandbox.add_child(_fog)


## Sendet die Aktion „Nebel umschalten" (F8) als Eingabeereignis.
func _press_fog_key() -> void:
	var event := InputEventAction.new()
	event.action = &"toggle_fog_of_war"
	event.pressed = true
	_fog._unhandled_input(event)


func test_fog_is_enabled_by_default() -> void:
	assert_true(_fog.is_enabled(), "Nebel ist beim Start aktiv")


func test_unseen_enemy_is_hidden() -> void:
	var own := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(1.0)
	assert_false(knows(own, enemy), "Vorbedingung: Mauer verdeckt den Gegner")
	assert_false(enemy.visible, "ungesehener Gegner ist ausgeblendet")


func test_seen_enemy_is_shown() -> void:
	var own := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run(1.0)
	assert_true(knows(own, enemy), "Vorbedingung: Gegner auf 40 m entdeckt")
	assert_true(enemy.visible, "gesehener Gegner wird angezeigt")


func test_enemy_is_hidden_again_after_contact_loss() -> void:
	var own := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run(1.0)
	assert_true(enemy.visible, "Vorbedingung: sichtbar")
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(VisionConfig.CONTACT_TIMEOUT + 1.0)
	assert_false(knows(own, enemy), "Kontakt ist nach der Frist erloschen")
	assert_false(enemy.visible, "Gegner wird nach Kontaktverlust wieder ausgeblendet")


func test_own_soldiers_are_never_hidden() -> void:
	var own := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(1.0)
	assert_false(enemy.visible, "Vorbedingung: Gegner verborgen")
	assert_true(own.visible, "eigene Soldaten bleiben immer sichtbar")


func test_unseen_fallen_stays_hidden() -> void:
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(0.6)
	assert_false(enemy.visible, "Vorbedingung: verborgen")
	kill(enemy)
	await let_vision_run(0.6)
	assert_false(enemy.visible, "wer ungesehen fällt, bleibt verborgen")


func test_seen_fallen_stays_visible() -> void:
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run(1.0)
	assert_true(enemy.visible, "Vorbedingung: sichtbar")
	kill(enemy)
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(VisionConfig.CONTACT_TIMEOUT + 1.0)
	assert_true(enemy.visible, "wer gesehen fällt, bleibt sichtbar liegen")


func test_fog_key_toggles_only_in_debug_build() -> void:
	_press_fog_key()
	assert_eq(_fog.is_enabled(), not OS.is_debug_build(), "F8 schaltet nur im Debug-Build um")
	_press_fog_key()
	assert_true(_fog.is_enabled(), "zweites F8 schaltet zurück")


func test_disabled_fog_shows_unseen_enemies() -> void:
	if not OS.is_debug_build():
		skip("nur im Debug-Build umschaltbar")
		return
	lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 20), Vector3(30, 5, 1))
	await let_vision_run(0.6)
	assert_false(enemy.visible, "Vorbedingung: verborgen")
	_press_fog_key()
	await wait_frames(3)
	assert_true(enemy.visible, "abgeschalteter Nebel zeigt alle Gegner")
	_press_fog_key()
	await wait_frames(3)
	assert_false(enemy.visible, "wieder eingeschaltet: Gegner erneut verborgen")


func test_other_keys_do_not_toggle() -> void:
	var event := InputEventAction.new()
	event.action = &"hold_fire"
	event.pressed = true
	_fog._unhandled_input(event)
	assert_true(_fog.is_enabled(), "andere Aktionen schalten den Nebel nicht um")
