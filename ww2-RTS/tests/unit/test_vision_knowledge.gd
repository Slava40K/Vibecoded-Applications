extends "res://tests/framework/test_case.gd"
## Unit-Tests für Contact und SquadKnowledge (Block A, Lagebild eines Trupps).
##
## Vorgabe (docs/ARCHITEKTUR.md, „Sicht“): Ohne neue Sichtung verfällt der Kontakt nach 1 s;
## die letzte Position merkt sich der Trupp 30 s. Neue Sichtungen werden gemeldet.

var root: Node3D
var knowledge: SquadKnowledge


func before_each() -> void:
	root = Node3D.new()
	add_child(root)
	knowledge = SquadKnowledge.new()


func after_each() -> void:
	if is_instance_valid(root):
		root.free()


## Eingefrorener Soldat ohne Trupp an [param position].
func _enemy(position: Vector3 = Vector3.ZERO) -> Soldier:
	var s := FactionFactory.for_faction(Faction.Id.SOVIET).create_soldier(SoldierRole.Id.RIFLEMAN, null)
	root.add_child(s)
	s.set_physics_process(false)
	s.global_position = position
	return s


func _kill(s: Soldier) -> void:
	s.receive_hit(Vector3.FORWARD)
	s.receive_hit(Vector3.FORWARD)


# ---------------------------------------------------------------- Contact

func test_contact_is_current_for_one_second() -> void:
	var contact := Contact.new(_enemy(), 10.0)
	assert_true(contact.is_current(10.0), "sofort aktuell")
	assert_true(contact.is_current(10.5), "nach 0,5 s")
	assert_true(contact.is_current(11.0), "nach genau 1 s noch aktuell")
	assert_false(contact.is_current(11.01), "nach 1,01 s verfallen")


func test_contact_position_remembered_30_seconds() -> void:
	var enemy := _enemy(Vector3(5, 0, -7))
	var contact := Contact.new(enemy, 10.0)
	enemy.global_position = Vector3(50, 0, 50)
	assert_eq(contact.get_last_position(), Vector3(5, 0, -7), "Position der Sichtung, nicht die aktuelle")
	assert_true(contact.is_remembered(40.0), "nach 30 s noch gemerkt")
	assert_false(contact.is_remembered(40.01), "nach 30,01 s vergessen")


func test_contact_refresh() -> void:
	var enemy := _enemy(Vector3(1, 0, 1))
	var contact := Contact.new(enemy, 10.0)
	enemy.global_position = Vector3(2, 0, 2)
	contact.refresh(15.0)
	assert_eq(contact.get_last_position(), Vector3(2, 0, 2), "neue Position")
	assert_true(contact.is_current(16.0), "Frist läuft neu")
	assert_eq(contact.get_enemy(), enemy, "derselbe Gegner")


func test_contact_dead_enemy_is_not_current() -> void:
	var enemy := _enemy()
	var contact := Contact.new(enemy, 10.0)
	_kill(enemy)
	assert_false(contact.is_current(10.0), "Gefallener ist kein aktueller Kontakt")
	assert_eq(contact.get_enemy(), enemy, "Gegner existiert noch")
	assert_true(contact.is_remembered(10.0), "Position bleibt gemerkt")


func test_contact_freed_enemy_is_safe() -> void:
	var enemy := _enemy(Vector3(3, 0, 4))
	var contact := Contact.new(enemy, 10.0)
	enemy.free()
	assert_null(contact.get_enemy(), "freigegebener Gegner → null")
	assert_false(contact.is_current(10.0), "nicht aktuell")
	assert_eq(contact.get_last_position(), Vector3(3, 0, 4), "letzte Position bleibt lesbar")


# ---------------------------------------------------------------- SquadKnowledge

func test_report_seen_only_new_sighting_is_new() -> void:
	var enemy := _enemy()
	assert_true(knowledge.report_seen(enemy, 1.0), "erste Sichtung ist neu")
	assert_false(knowledge.report_seen(enemy, 1.25), "zweite Sichtung nicht")
	assert_false(knowledge.report_seen(enemy, 2.25), "nach genau 1 s Pause noch derselbe Kontakt")
	assert_true(knowledge.is_current(enemy, 2.25), "aktuell")


func test_report_seen_after_loss_is_new_again() -> void:
	var enemy := _enemy()
	knowledge.report_seen(enemy, 1.0)
	assert_false(knowledge.is_current(enemy, 2.5), "nach 1,5 s verloren")
	assert_true(knowledge.report_seen(enemy, 2.5), "Wiederentdeckung ist wieder neu")
	assert_false(knowledge.report_seen(enemy, 2.6), "danach nicht mehr")


func test_report_seen_separate_enemies() -> void:
	var a := _enemy(Vector3(1, 0, 0))
	var b := _enemy(Vector3(2, 0, 0))
	assert_true(knowledge.report_seen(a, 1.0), "A neu")
	assert_true(knowledge.report_seen(b, 1.0), "B neu")
	assert_false(knowledge.report_seen(a, 1.1), "A bekannt")
	assert_eq(knowledge.current_contacts(1.1).size(), 2, "zwei Kontakte")


func test_unknown_enemy_is_not_current() -> void:
	assert_false(knowledge.is_current(_enemy(), 0.0), "nie gesehen")
	assert_false(knowledge.is_current(null, 0.0), "null")
	assert_eq(knowledge.current_contacts(0.0).size(), 0, "keine Kontakte")
	assert_eq(knowledge.last_known_positions(0.0).size(), 0, "keine Positionen")


func test_current_contacts_lists_only_current_and_alive() -> void:
	var seen := _enemy(Vector3(1, 0, 0))
	var lost := _enemy(Vector3(2, 0, 0))
	var dead := _enemy(Vector3(3, 0, 0))
	knowledge.report_seen(lost, 1.0)
	knowledge.report_seen(seen, 5.0)
	knowledge.report_seen(dead, 5.0)
	_kill(dead)
	var current := knowledge.current_contacts(5.5)
	assert_eq(current, [seen] as Array[Soldier], "nur der gerade Gesehene")


func test_last_known_positions_after_loss() -> void:
	var enemy := _enemy(Vector3(10, 0, 20))
	knowledge.report_seen(enemy, 1.0)
	assert_eq(knowledge.last_known_positions(1.5).size(), 0, "aktueller Kontakt ist kein verlorener")
	enemy.global_position = Vector3(99, 0, 99)
	assert_eq(knowledge.last_known_positions(3.0), [Vector3(10, 0, 20)] as Array[Vector3], "verloren: letzte gesehene Position")
	assert_eq(knowledge.last_known_positions(31.0).size(), 1, "nach 30 s noch gemerkt")
	assert_eq(knowledge.last_known_positions(31.01).size(), 0, "nach 30,01 s vergessen")
	assert_true(knowledge.report_seen(enemy, 40.0), "vergessener Kontakt ist bei neuer Sichtung wieder neu")


func test_fallen_enemy_is_dropped() -> void:
	var enemy := _enemy(Vector3(10, 0, 20))
	knowledge.report_seen(enemy, 1.0)
	_kill(enemy)
	assert_false(knowledge.is_current(enemy, 1.0), "Gefallener nicht aktuell")
	assert_eq(knowledge.current_contacts(1.0).size(), 0, "nicht in der Liste")
	assert_eq(knowledge.last_known_positions(3.0).size(), 0, "keine Position eines Gefallenen")


func test_freed_enemy_is_safe() -> void:
	var enemy := _enemy(Vector3(10, 0, 20))
	var other := _enemy(Vector3(1, 0, 1))
	knowledge.report_seen(enemy, 1.0)
	knowledge.report_seen(other, 1.0)
	var freed: Variant = enemy
	enemy.free()
	assert_false(knowledge.is_current(freed, 1.0), "freigegebener Gegner nicht aktuell (kein Fehler)")
	assert_eq(knowledge.current_contacts(1.0), [other] as Array[Soldier], "Liste ohne den Freigegebenen")
	assert_eq(knowledge.last_known_positions(3.0), [Vector3(1, 0, 1)] as Array[Vector3], "Position nur vom verbliebenen")
	assert_eq(knowledge._contacts.size(), 1, "freigegebener Kontakt aufgeräumt")


func test_whole_world_freed_is_safe() -> void:
	var enemy := _enemy()
	knowledge.report_seen(enemy, 1.0)
	root.free()
	assert_eq(knowledge.current_contacts(1.0).size(), 0, "keine Kontakte nach Szenenwechsel")
	assert_eq(knowledge.last_known_positions(5.0).size(), 0, "keine Positionen")
