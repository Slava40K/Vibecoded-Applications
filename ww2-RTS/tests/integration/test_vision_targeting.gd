extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests: Die Zielwahl (NearestVisibleTargetSelector, SoldierCombat) nutzt nur
## Gegner, die der eigene Trupp laut Sichtsystem gerade sieht.
##
## Ergänzt tests/integration/test_target_selection.gd (Reichweite, nächster Gegner, Fokus)
## um die Abhängigkeit vom Lagebild (SquadKnowledge) und vom VisionService.
##
## Spezifikation (docs/ARCHITEKTUR.md „Kampf“): Alle 0,5 s wählt der Selector den nächsten
## Gegner, den der eigene Trupp gerade sieht, der in Waffenreichweite ist und zu dem der
## Schütze selbst eine Sichtlinie hat; der befohlene Zieltrupp hat Vorrang.

var selector: NearestVisibleTargetSelector


func before_each() -> void:
	await super()
	selector = NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))


## Trägt [param enemy] als gerade gesehen in das Lagebild des Trupps von [param member] ein.
func _report(member: Soldier, enemy: Soldier, age: float = 0.0) -> void:
	member.get_squad().get_knowledge().report_seen(enemy, VisionService.now() - age)


# ---------------------------------------------------------------- Selector und Lagebild

func test_enemy_in_plain_sight_but_unknown_is_no_target() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, 0))
	await wait_seconds(0.5)
	var los := LineOfSight.new(sandbox.get_world_3d().direct_space_state)
	assert_true(los.can_see(shooter, enemy), "Vorbedingung: freie Sichtlinie")
	assert_null(selector.select(shooter, null), "nicht entdeckter Gegner ist kein Ziel")
	_report(shooter, enemy)
	assert_eq(selector.select(shooter, null), enemy, "sobald der Trupp ihn sieht, ist er Ziel")


func test_expired_contact_is_no_target() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, 0))
	await wait_seconds(2.0)
	_report(shooter, enemy, 0.9)
	assert_eq(selector.select(shooter, null), enemy, "0,9 s alte Sichtung gilt noch")
	_report(shooter, enemy, 0.9)
	await wait_seconds(0.5)
	assert_null(selector.select(shooter, null), "1,4 s alte Sichtung ist verfallen")


func test_only_known_enemies_are_candidates() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 80))
	var near_unknown := soviet(Vector3(0, 0, 50))   # 30 m, nicht entdeckt
	var far_known := soviet(Vector3(10, 0, 0))      # 80 m, entdeckt
	await wait_frames(3)
	_report(shooter, far_known)
	assert_eq(selector.select(shooter, null), far_known, "der nähere, aber unentdeckte Gegner wird übergangen")
	_report(shooter, near_unknown)
	assert_eq(selector.select(shooter, null), near_unknown, "nach dem Entdecken ist der nähere das Ziel")


func test_knowledge_of_another_squad_does_not_count() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 50))
	var neighbour := german(Vector3(20, 0, 50))
	var enemy := soviet(Vector3(0, 0, 0))
	await wait_frames(3)
	_report(neighbour, enemy)
	assert_null(selector.select(shooter, null), "was nur der Nachbartrupp sieht, ist für diesen Trupp kein Ziel")
	assert_eq(selector.select(neighbour, null), enemy, "der Nachbartrupp selbst wählt ihn")


func test_shared_knowledge_still_needs_own_line_of_sight() -> void:
	blind_vision()
	var squad := sandbox.spawn_squad("Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var enemy := soviet(Vector3(0, 0, 0))
	var members := squad.alive_soldiers()
	var hidden := members[2]
	var scout := members[3]
	wall(Vector3(0, 0, 30), Vector3(20, 6, 1))  # x von -10 bis 10
	sandbox.place(hidden, Vector3(0, 0, 60))
	sandbox.place(scout, Vector3(60, 0, 60))
	await wait_frames(3)
	_report(scout, enemy)
	assert_true(squad.get_knowledge().is_current(enemy, VisionService.now()), "Vorbedingung: Trupp kennt den Gegner")
	assert_eq(selector.select(scout, null), enemy, "wer freie Sicht hat, wählt ihn")
	assert_null(selector.select(hidden, null), "wer hinter der Wand steht, wählt ihn trotz Lagebild nicht")


func test_dead_contact_is_no_target() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 50))
	var enemy := soviet(Vector3(0, 0, 0))
	await wait_frames(3)
	_report(shooter, enemy)
	kill(enemy)
	assert_null(selector.select(shooter, null), "gefallener Kontakt ist kein Ziel")


func test_focus_squad_only_counts_when_discovered() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 100))
	var other := soviet(Vector3(0, 0, 60))          # 40 m
	var focus_member := soviet(Vector3(20, 0, 20))  # 82 m
	await wait_frames(3)
	_report(shooter, other)
	assert_eq(selector.select(shooter, focus_member.get_squad()), other,
			"unentdeckter Zieltrupp: der nächste entdeckte Gegner wird gewählt")
	_report(shooter, focus_member)
	assert_eq(selector.select(shooter, focus_member.get_squad()), focus_member,
			"entdeckter Zieltrupp hat Vorrang vor dem näheren Gegner")


func test_soldier_without_squad_knowledge_gets_null() -> void:
	blind_vision()
	var shooter := german(Vector3(0, 0, 50))
	soviet(Vector3(0, 0, 0))
	await wait_frames(3)
	assert_eq(shooter.get_squad().get_knowledge().current_contacts(VisionService.now()).size(), 0, "Vorbedingung: leeres Lagebild")
	assert_null(selector.select(shooter, null), "leeres Lagebild: kein Ziel")


# ---------------------------------------------------------------- Ende zu Ende mit VisionService

func test_soldier_engages_only_after_detection() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 2, false)  # Feuer frei
	var enemy := soviet(Vector3(0, 0, 0), Stance.Id.PRONE)  # liegend auf 100 m: nicht zu entdecken
	var shots := watch(GameEvents.shot_fired)
	var targeted := false
	for i in 150:
		await get_tree().physics_frame
		if shooter.get_combat().get_target() != null:
			targeted = true
	assert_false(shooter.is_holding_fire(), "Vorbedingung: Feuer frei")
	assert_false(targeted, "solange der Gegner unentdeckt ist, hat der Schütze kein Ziel")
	assert_eq(shots["count"], 0, "und schießt nicht")
	enemy.set_stance_override(Stance.Id.STAND)
	var got_target := await wait_until(func() -> bool: return shooter.get_combat().get_target() == enemy, 1.5)
	assert_true(got_target, "steht der Gegner auf, wird er entdeckt und binnen 1,5 s zum Ziel")


func test_soldier_does_not_engage_enemy_behind_wall() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 2, false)
	soviet(Vector3(0, 0, 0))
	wall(Vector3(0, 0, 25), Vector3(30, 6, 1))
	var shots := watch(GameEvents.shot_fired)
	var targeted := false
	for i in 150:
		await get_tree().physics_frame
		if shooter.get_combat().get_target() != null:
			targeted = true
	assert_false(targeted, "Gegner hinter der Wand wird nie Ziel")
	assert_eq(shots["count"], 0, "kein Schuss")


func test_muzzle_flash_makes_hidden_enemy_a_target() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 2, false)
	var enemy := soviet(Vector3(0, 0, 0), Stance.Id.PRONE)  # 150 m liegend
	await wait_seconds(1.0)
	assert_null(shooter.get_combat().get_target(), "Vorbedingung: kein Ziel")
	enemy.get_combat()._since_fired = 0.0
	var got_target := await wait_until(func() -> bool: return shooter.get_combat().get_target() == enemy, 1.5)
	assert_true(got_target, "wer schießt, verrät sich und wird zum Ziel")


func test_target_is_dropped_when_contact_is_lost() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 2, false)
	var enemy := soviet(Vector3(0, 0, 0), Stance.Id.PRONE)
	enemy.get_combat()._since_fired = 0.0
	assert_true(await wait_until(func() -> bool: return shooter.get_combat().get_target() == enemy, 1.5), "Vorbedingung: Ziel erfasst")
	# Die Wand steht, bevor der Schütze fertig gezielt hat (mindestens 0,7 s): kein Treffer möglich.
	wall(Vector3(0, 0, 75), Vector3(30, 6, 1))
	await wait_seconds(2.5)
	assert_true(enemy.is_alive(), "Vorbedingung: der Gegner lebt (Ziel ging nicht durch Tod verloren)")
	assert_null(shooter.get_combat().get_target(), "ohne Sicht und ohne Kontakt kein Ziel mehr")
