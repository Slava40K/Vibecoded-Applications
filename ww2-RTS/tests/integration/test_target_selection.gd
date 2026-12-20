extends "res://tests/framework/integration_case.gd"
## Integrationstests für NearestVisibleTargetSelector (Zielwahl).
##
## Angepasst in Runde 4 an das Sichtsystem: Die Zielwahl kennt keine eigenen Sichtweiten mehr
## (früher 250 m × 0,45/0,75 je Haltung × 0,7 in Deckung × 1,6 beim Schießen). Sie wählt nur
## noch Gegner, die der eigene Trupp laut [SquadKnowledge] gerade sieht; wer das ist,
## entscheidet das Sichtsystem mit den Werten aus [VisionConfig] (Runde 5: stehend 85 m,
## hockend 40 m, liegend 17 m, × 1,25 laufend, × 0,6 in Deckung, Mündungsfeuer 4 s bis
## 120 m). Die Entfernungen in diesen Tests werden daraus berechnet.
## Wo ein Test nur die Auswahl prüft, trägt [method reveal_to] den Gegner direkt ins Lagebild
## ein; wo er die Sichtweiten prüft, läuft das echte Sichtsystem.

var sel: NearestVisibleTargetSelector


func _r(stance: Stance.Id) -> float:
	return minf(VisionConfig.DETECTION_RANGE[stance], VisionConfig.MAX_SIGHT_RANGE)


## Sicher entdeckt (90 % der Grenze „sicher“).
func _sure(stance: Stance.Id) -> float:
	return _r(stance) * VisionConfig.SURE_DETECTION_FRACTION * 0.9


func before_each() -> void:
	await super()
	sel = NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))


func test_picks_nearest_enemy_and_ignores_allies_and_dead() -> void:
	var d := _sure(Stance.Id.STAND)  # beide lebenden Gegner sicher in Sicht
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var ally := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d * 0.9))
	var dead_enemy := lone_soldier(Faction.Id.SOVIET, Vector3(2, 0, d * 0.8))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(-3, 0, d * 0.4))
	var far := lone_soldier(Faction.Id.SOVIET, Vector3(3, 0, 0))
	reveal_to(me, dead_enemy)
	kill(dead_enemy)
	await let_vision_run()
	assert_true(knows(me, near) and knows(me, far), "Vorbedingung: beide lebenden Gegner entdeckt")
	assert_eq(sel.select(me, null), near, "nächster lebender Gegner")
	assert_ne(sel.select(me, null), ally, "nie ein Kamerad")


func test_unknown_enemy_is_not_selected() -> void:
	# Neu seit dem Sichtsystem: Ohne Eintrag im Lagebild des Trupps gibt es kein Ziel, auch
	# wenn der Gegner nah ist und die Sichtlinie frei wäre.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	assert_null(sel.select(me, null), "unentdeckter Gegner ist kein Ziel")
	reveal_to(me, enemy)
	assert_eq(sel.select(me, null), enemy, "entdeckt → Ziel")


func test_weapon_range_limits() -> void:
	var smg := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 0)  # MP 40, 120 m
	var rifle := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, 150), Vector3.FORWARD, 2)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await wait_frames(3)
	reveal_to(smg, enemy)
	reveal_to(rifle, enemy)
	assert_null(sel.select(smg, null), "MP: Gegner 150 m außer Reichweite")
	assert_eq(sel.select(rifle, null), enemy, "Gewehr: in Reichweite")


func test_visibility_by_stance() -> void:
	# Sichtweiten je Haltung des Ziels laut VisionConfig (bis 30 % davon wird sicher entdeckt).
	var d := (_r(Stance.Id.PRONE) + _sure(Stance.Id.STAND)) / 2.0
	if _r(Stance.Id.PRONE) + 2.0 >= _sure(Stance.Id.STAND):
		skip("Werte erlauben keinen Abstand zwischen Reichweite liegend und sicher stehend")
		return
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	enemy.set_stance_override(Stance.Id.PRONE)  # gilt sofort: nie stehend gesehen
	await let_vision_run(1.0)
	assert_null(sel.select(me, null), "Liegender auf %.0f m unentdeckt (Reichweite %.0f m)" % [d, _r(Stance.Id.PRONE)])
	await set_stance(enemy, Stance.Id.STAND)
	await let_vision_run()
	assert_eq(sel.select(me, null), enemy, "Stehender auf %.0f m entdeckt" % d)
	# Hockend: erst außer Verfolgungsreichweite verlieren, dann knapp jenseits der
	# Entdeckungsreichweite neu prüfen.
	var crouch := _r(Stance.Id.CROUCH)
	var track := minf(crouch * VisionConfig.TRACKING_FACTOR, VisionConfig.MAX_SIGHT_RANGE)
	await set_stance(enemy, Stance.Id.CROUCH)
	sandbox.place(me, Vector3(0, 0, track + 5.0))
	await let_vision_run(1.6)
	assert_null(sel.select(me, null), "Hockender jenseits von %.0f m verloren" % track)
	sandbox.place(me, Vector3(0, 0, crouch + 5.0))
	await let_vision_run(1.0)
	assert_null(sel.select(me, null), "Hockender auf %.0f m unentdeckt (Reichweite %.0f m)" % [crouch + 5.0, crouch])


func test_firing_reveals_position() -> void:
	var d := minf(VisionConfig.FIRING_REVEAL_RANGE, VisionConfig.MAX_SIGHT_RANGE) * 0.8
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	enemy.set_stance_override(Stance.Id.PRONE)
	await let_vision_run(1.0)
	assert_null(sel.select(me, null), "Liegender auf %.0f m unentdeckt" % d)
	enemy.get_combat()._since_fired = 0.0
	await let_vision_run()
	assert_eq(sel.select(me, null), enemy, "nach eigenem Schuss entdeckt (Mündungsfeuer)")
	enemy.get_combat()._since_fired = VisionConfig.FIRING_REVEAL_TIME + 0.01
	await let_vision_run(1.6)  # liegt jenseits der Verfolgungsreichweite auf Liegende
	assert_null(sel.select(me, null), "nach 4 s wieder unentdeckt")


func test_visibility_range_values() -> void:
	var model := RealisticDetection.new()
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await set_stance(enemy, Stance.Id.STAND)
	assert_almost(model.max_reach(enemy), _r(Stance.Id.STAND), 0.01, "offen stehend")
	put_in_cover(enemy, sandbox.add_cover(Vector3.ZERO, Vector3.BACK))
	await set_stance(enemy, Stance.Id.PRONE)
	assert_almost(model.max_reach(enemy), VisionConfig.DETECTION_RANGE[Stance.Id.PRONE] * VisionConfig.COVER_FACTOR, 0.01, "liegend in Deckung")


func test_wall_hides_target() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var hidden := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var visible := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, -20))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	# Der Trupp kennt beide (z. B. von einem Kameraden gemeldet); der Schütze braucht
	# trotzdem eine eigene Sichtlinie.
	reveal_to(me, hidden)
	reveal_to(me, visible)
	assert_eq(sel.select(me, null), visible, "verdeckter näherer Gegner wird übersprungen")


func test_focus_squad_preferred() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, 0))
	await wait_frames(3)
	reveal_to(me, near)
	reveal_to(me, focus_member)
	assert_eq(sel.select(me, focus_member.get_squad()), focus_member, "Zieltrupp hat Vorrang")


func test_focus_squad_unknown_falls_back_to_known_enemy() -> void:
	# Neu: Vom befohlenen Zieltrupp ist niemand entdeckt → nächster entdeckter Gegner.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, 0))
	reveal_to(me, near)
	assert_eq(sel.select(me, focus_member.get_squad()), near, "unentdeckter Zieltrupp → anderer entdeckter Gegner")


func test_focus_not_visible_falls_back() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(30, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	reveal_to(me, near)
	reveal_to(me, focus_member)
	assert_eq(sel.select(me, focus_member.get_squad()), near, "Zieltrupp verdeckt → nächster sichtbarer")


func test_focus_on_own_or_allied_squad_never_targets_friends() -> void:
	# Edge-Case/Bug-Verdacht: Der Fokus-Pfad prüft die Partei nicht. Ein AttackCommand auf einen
	# eigenen/verbündeten Trupp (z. B. durch künftige KI oder enemy_squad_at, das nur
	# „nicht Spieler“ statt „Gegner“ prüft) würde Freunde – oder den Schützen selbst – wählen.
	var squad := sandbox.spawn_squad("Eigene", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD)
	var ally_squad := sandbox.spawn_squad("Verbündete", Faction.Id.GERMAN, Vector3(20, 0, 100), Vector3.FORWARD)
	var me: Soldier = squad.alive_soldiers()[2]
	await wait_frames(3)
	# Seit dem Sichtsystem verschärft: Selbst wenn Kameraden fälschlich im Lagebild stehen,
	# dürfen sie nie Ziel werden.
	for friend in squad.alive_soldiers() + ally_squad.alive_soldiers():
		reveal_to(me, friend)
	var t1 := sel.select(me, squad)
	assert_true(t1 == null or t1.get_faction() != me.get_faction(), "Fokus auf eigenen Trupp wählt keinen Kameraden (gewählt: %s)" % (t1.name if t1 else "null"))
	var t2 := sel.select(me, ally_squad)
	assert_true(t2 == null or t2.get_faction() != me.get_faction(), "Fokus auf verbündeten Trupp wählt keinen Verbündeten")
	var t3 := sel.select(me, null)
	assert_true(t3 == null, "auch ohne Fokus kein Kamerad als Ziel")


func test_focus_freed_squad_is_safe() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var other := sandbox.spawn_squad("Weg", Faction.Id.SOVIET, Vector3(50, 0, 0), Vector3.BACK)
	reveal_to(me, other.alive_soldiers()[0])
	other.free()
	await wait_frames(2)
	reveal_to(me, enemy)
	assert_eq(sel.select(me, null), enemy, "nach Löschen eines Trupps weiter normal")


func test_no_enemies_returns_null() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	await wait_frames(2)
	assert_null(sel.select(me, null), "keine Gegner → null")


# --- Runde 6: Zielwahl in Bewegung (WeaponData.moving_range) ------------------------------

## Schütze mit [param role] (2 = Gewehr, 1 = MG), der nach Westen geht.
func _walker(role: int, position: Vector3) -> Soldier:
	var s := lone_soldier(Faction.Id.GERMAN, position, Vector3.FORWARD, role)
	s.move_to(position + Vector3(-80, 0, 0), Vector3.FORWARD)
	await wait_frames(5)
	return s


func test_walking_rifleman_ignores_targets_beyond_moving_range() -> void:
	var probe := Weapons.get_weapon(&"kar98k").moving_range
	var me := await _walker(2, Vector3(60, 0, probe + 10.0))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, 0))
	assert_true(me.is_moving(), "Vorbedingung: Schütze geht")
	reveal_to(me, enemy)
	assert_null(sel.select(me, null), "%.0f m: jenseits der Reichweite in Bewegung (%.0f m)" % [probe + 10.0, probe])
	sandbox.place(enemy, Vector3(me.global_position.x, 0, me.global_position.z - (probe - 10.0)))
	reveal_to(me, enemy)
	assert_eq(sel.select(me, null), enemy, "%.0f m: in Reichweite" % (probe - 10.0))


func test_standing_rifleman_uses_full_range() -> void:
	var probe := Weapons.get_weapon(&"kar98k").moving_range
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, probe + 10.0))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	reveal_to(me, enemy)
	assert_eq(sel.select(me, null), enemy, "im Stand bis zur größten Reichweite")


func test_walking_machine_gunner_selects_nothing() -> void:
	var me := await _walker(1, Vector3(60, 0, 10))
	assert_eq(me.get_weapon().kind, &"mg", "Vorbedingung: MG-Schütze")
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, 0))
	reveal_to(me, enemy)
	assert_null(sel.select(me, null), "MG wählt in Bewegung kein Ziel")
