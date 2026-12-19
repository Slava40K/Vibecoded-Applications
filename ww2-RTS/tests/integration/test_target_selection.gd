extends "res://tests/framework/integration_case.gd"
## Integrationstests für NearestVisibleTargetSelector (Zielwahl).

var sel: NearestVisibleTargetSelector


func before_each() -> void:
	await super()
	sel = NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))


func test_picks_nearest_enemy_and_ignores_allies_and_dead() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var ally := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 90))
	var dead_enemy := lone_soldier(Faction.Id.SOVIET, Vector3(2, 0, 80))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(-5, 0, 40))
	var far := lone_soldier(Faction.Id.SOVIET, Vector3(5, 0, 0))
	kill(dead_enemy)
	await wait_frames(3)
	assert_eq(sel.select(me, null), near, "nächster lebender Gegner")


func test_weapon_range_limits() -> void:
	var smg := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 0)  # MP 40, 120 m
	var rifle := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, 150), Vector3.FORWARD, 2)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await wait_frames(3)
	assert_null(sel.select(smg, null), "MP: Gegner 150 m außer Reichweite")
	assert_eq(sel.select(rifle, null), enemy, "Gewehr: in Reichweite")


func test_visibility_by_stance() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 120))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))  # 120 m
	await set_stance(enemy, Stance.Id.PRONE)  # 250 × 0,45 = 112,5 m
	assert_null(sel.select(me, null), "Liegender auf 120 m unsichtbar")
	await set_stance(enemy, Stance.Id.STAND)
	assert_eq(sel.select(me, null), enemy, "Stehender sichtbar")
	sandbox.place(me, Vector3(0, 0, 200))
	await set_stance(enemy, Stance.Id.CROUCH)  # 187,5 m
	assert_null(sel.select(me, null), "Hockender auf 200 m unsichtbar")


func test_firing_reveals_position() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 120))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await set_stance(enemy, Stance.Id.PRONE)
	assert_null(sel.select(me, null), "unsichtbar")
	enemy.get_combat()._since_fired = 0.0
	assert_eq(sel.select(me, null), enemy, "nach eigenem Schuss sichtbar (×1,6)")
	enemy.get_combat()._since_fired = NearestVisibleTargetSelector.REVEAL_TIME + 0.01
	assert_null(sel.select(me, null), "nach 4 s wieder unsichtbar")


func test_visibility_range_values() -> void:
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await set_stance(enemy, Stance.Id.STAND)
	assert_almost(NearestVisibleTargetSelector.visibility_range_of(enemy), 250.0, 0.01, "offen stehend")
	put_in_cover(enemy, sandbox.add_cover(Vector3.ZERO, Vector3.BACK))
	await set_stance(enemy, Stance.Id.PRONE)
	assert_almost(NearestVisibleTargetSelector.visibility_range_of(enemy), 250.0 * 0.45 * 0.7, 0.01, "liegend in Deckung")


func test_wall_hides_target() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var hidden := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var visible := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, -20))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	assert_eq(sel.select(me, null), visible, "verdeckter näherer Gegner wird übersprungen")


func test_focus_squad_preferred() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, 0))
	await wait_frames(3)
	assert_eq(sel.select(me, focus_member.get_squad()), focus_member, "Zieltrupp hat Vorrang")


func test_focus_not_visible_falls_back() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(30, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	assert_eq(sel.select(me, focus_member.get_squad()), near, "Zieltrupp verdeckt → nächster sichtbarer")


func test_focus_on_own_or_allied_squad_never_targets_friends() -> void:
	# Edge-Case/Bug-Verdacht: Der Fokus-Pfad prüft die Partei nicht. Ein AttackCommand auf einen
	# eigenen/verbündeten Trupp (z. B. durch künftige KI oder enemy_squad_at, das nur
	# „nicht Spieler“ statt „Gegner“ prüft) würde Freunde – oder den Schützen selbst – wählen.
	var squad := sandbox.spawn_squad("Eigene", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD)
	var ally_squad := sandbox.spawn_squad("Verbündete", Faction.Id.GERMAN, Vector3(20, 0, 100), Vector3.FORWARD)
	var me: Soldier = squad.alive_soldiers()[2]
	await wait_frames(3)
	var t1 := sel.select(me, squad)
	assert_true(t1 == null or t1.get_faction() != me.get_faction(), "Fokus auf eigenen Trupp wählt keinen Kameraden (gewählt: %s)" % (t1.name if t1 else "null"))
	var t2 := sel.select(me, ally_squad)
	assert_true(t2 == null or t2.get_faction() != me.get_faction(), "Fokus auf verbündeten Trupp wählt keinen Verbündeten")


func test_focus_freed_squad_is_safe() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var other := sandbox.spawn_squad("Weg", Faction.Id.SOVIET, Vector3(50, 0, 0), Vector3.BACK)
	other.free()
	await wait_frames(2)
	assert_eq(sel.select(me, null), enemy, "nach Löschen eines Trupps weiter normal")


func test_no_enemies_returns_null() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	await wait_frames(2)
	assert_null(sel.select(me, null), "keine Gegner → null")
