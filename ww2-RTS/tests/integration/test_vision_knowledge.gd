extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für Contact und SquadKnowledge (Lagebild eines Trupps):
## Aufdecken, Verfallen nach 1 s, Erinnern für 30 s, Gefallene und freigegebene Gegner.
##
## Die Tests benutzen eigene SquadKnowledge-Objekte mit frei gewählter Spielzeit,
## damit der laufende VisionService das Ergebnis nicht beeinflusst.
##
## Spezifikation (docs/ARCHITEKTUR.md, „Sicht“ Punkt 3 und 4): Ohne neue Sichtung
## verfällt der Kontakt nach 1 s; die letzte Position merkt sich der Trupp 30 s.

const T0: float = 100.0

var knowledge: SquadKnowledge
var enemy: Soldier


func before_each() -> void:
	await super()
	knowledge = SquadKnowledge.new()
	enemy = lone_soldier(Faction.Id.SOVIET, Vector3(10, 0, -20), Vector3.BACK)
	await wait_frames(2)


# ---------------------------------------------------------------- Contact

func test_contact_remembers_enemy_time_and_position() -> void:
	var contact := Contact.new(enemy, T0)
	assert_eq(contact.get_enemy(), enemy, "Gegner gemerkt")
	assert_almost(contact.get_last_position(), enemy.global_position, 0.001, "Position der Sichtung")
	assert_true(contact.is_current(T0), "sofort aktuell")
	assert_true(contact.is_remembered(T0), "sofort gemerkt")


func test_contact_expires_after_timeout() -> void:
	var contact := Contact.new(enemy, T0)
	assert_true(contact.is_current(T0 + 0.5), "nach 0,5 s aktuell")
	assert_true(contact.is_current(T0 + 1.0), "nach genau 1 s noch aktuell (höchstens 1 s)")
	assert_false(contact.is_current(T0 + 1.01), "nach 1,01 s verfallen")
	assert_true(contact.is_remembered(T0 + 1.01), "aber noch gemerkt")


func test_contact_memory_lasts_30_seconds() -> void:
	var contact := Contact.new(enemy, T0)
	assert_true(contact.is_remembered(T0 + 29.9), "nach 29,9 s gemerkt")
	assert_true(contact.is_remembered(T0 + 30.0), "nach genau 30 s gemerkt")
	assert_false(contact.is_remembered(T0 + 30.1), "nach 30,1 s vergessen")


func test_contact_refresh_updates_time_and_position() -> void:
	var contact := Contact.new(enemy, T0)
	var first := contact.get_last_position()
	sandbox.place(enemy, Vector3(40, 0, -60))
	assert_almost(contact.get_last_position(), first, 0.001, "ohne neue Sichtung bleibt die alte Position")
	contact.refresh(T0 + 5.0)
	assert_almost(contact.get_last_position(), Vector3(40, 0, -60), 0.001, "neue Sichtung, neue Position")
	assert_true(contact.is_current(T0 + 5.5), "wieder aktuell")
	assert_false(contact.is_current(T0 + 6.5), "verfällt 1 s nach der neuen Sichtung")


func test_contact_with_dead_enemy_is_not_current() -> void:
	var contact := Contact.new(enemy, T0)
	kill(enemy)
	assert_false(contact.is_current(T0), "Gefallener ist kein aktueller Kontakt")
	assert_eq(contact.get_enemy(), enemy, "Gefallener bleibt abrufbar")


func test_contact_with_freed_enemy_is_safe() -> void:
	var squad := enemy.get_squad()
	var contact := Contact.new(enemy, T0)
	var position := contact.get_last_position()
	squad.free()
	assert_null(contact.get_enemy(), "freigegebener Gegner: null")
	assert_false(contact.is_current(T0), "freigegebener Gegner ist nicht aktuell")
	assert_almost(contact.get_last_position(), position, 0.001, "letzte Position bleibt lesbar")


# ---------------------------------------------------------------- SquadKnowledge: Aufdecken

func test_empty_knowledge() -> void:
	assert_false(knowledge.is_current(enemy, T0), "unbekannter Gegner")
	assert_eq(knowledge.current_contacts(T0).size(), 0, "keine Kontakte")
	assert_eq(knowledge.last_known_positions(T0).size(), 0, "keine gemerkten Positionen")


func test_first_sighting_is_new() -> void:
	assert_true(knowledge.report_seen(enemy, T0), "erste Sichtung ist neu")
	assert_true(knowledge.is_current(enemy, T0), "danach aktuell")
	assert_eq(knowledge.current_contacts(T0), [enemy] as Array[Soldier], "in der Liste der Kontakte")


func test_repeated_sighting_is_not_new() -> void:
	knowledge.report_seen(enemy, T0)
	assert_false(knowledge.report_seen(enemy, T0 + 0.25), "Sichtung nach 0,25 s ist nicht neu")
	assert_false(knowledge.report_seen(enemy, T0 + 1.25), "genau 1 s später noch derselbe Kontakt")
	assert_false(knowledge.report_seen(enemy, T0 + 1.25), "zweimal zur selben Zeit ist nicht neu")
	assert_eq(knowledge.current_contacts(T0 + 1.25).size(), 1, "weiterhin ein Kontakt, keine Dopplung")


func test_sighting_after_loss_is_new_again() -> void:
	knowledge.report_seen(enemy, T0)
	assert_false(knowledge.is_current(enemy, T0 + 1.5), "Vorbedingung: Kontakt verloren")
	assert_true(knowledge.report_seen(enemy, T0 + 1.5), "Wiederentdecken nach Verlust ist neu")
	assert_true(knowledge.is_current(enemy, T0 + 1.5), "wieder aktuell")
	assert_false(knowledge.report_seen(enemy, T0 + 1.6), "danach wieder nicht neu")


func test_contacts_are_tracked_per_enemy() -> void:
	var second := lone_soldier(Faction.Id.SOVIET, Vector3(-30, 0, -20), Vector3.BACK)
	assert_true(knowledge.report_seen(enemy, T0), "erster Gegner neu")
	assert_true(knowledge.report_seen(second, T0 + 0.5), "zweiter Gegner ebenfalls neu")
	var contacts := knowledge.current_contacts(T0 + 0.5)
	assert_eq(contacts.size(), 2, "zwei Kontakte")
	assert_has(contacts, enemy, "erster enthalten")
	assert_has(contacts, second, "zweiter enthalten")
	assert_eq(knowledge.current_contacts(T0 + 1.2), [second] as Array[Soldier], "nur der zuletzt gesehene ist noch aktuell")


func test_knowledge_is_not_shared_between_squads() -> void:
	var other := SquadKnowledge.new()
	knowledge.report_seen(enemy, T0)
	assert_false(other.is_current(enemy, T0), "ein anderer Trupp weiß nichts davon")


# ---------------------------------------------------------------- SquadKnowledge: Vergessen

func test_contact_expires_without_new_sighting() -> void:
	knowledge.report_seen(enemy, T0)
	assert_true(knowledge.is_current(enemy, T0 + 1.0), "nach genau 1 s aktuell")
	assert_false(knowledge.is_current(enemy, T0 + 1.05), "nach 1,05 s nicht mehr")
	assert_eq(knowledge.current_contacts(T0 + 1.05).size(), 0, "keine aktuellen Kontakte mehr")


func test_lost_contact_keeps_last_position() -> void:
	knowledge.report_seen(enemy, T0)
	var seen_at := enemy.global_position
	assert_eq(knowledge.last_known_positions(T0 + 0.5).size(), 0, "aktueller Kontakt zählt nicht als verloren")
	sandbox.place(enemy, Vector3(80, 0, 80))  # geht ungesehen weg
	var positions := knowledge.last_known_positions(T0 + 2.0)
	assert_eq(positions.size(), 1, "ein verlorener Kontakt")
	if positions.size() == 1:
		assert_almost(positions[0], seen_at, 0.001, "gemerkt wird der Ort der letzten Sichtung, nicht der jetzige")


func test_lost_contact_is_forgotten_after_30_seconds() -> void:
	knowledge.report_seen(enemy, T0)
	assert_eq(knowledge.last_known_positions(T0 + 30.0).size(), 1, "nach genau 30 s noch gemerkt")
	assert_eq(knowledge.last_known_positions(T0 + 30.1).size(), 0, "nach 30,1 s vergessen")
	assert_true(knowledge.report_seen(enemy, T0 + 31.0), "Sichtung nach dem Vergessen ist wieder neu")


func test_dead_enemy_leaves_knowledge() -> void:
	knowledge.report_seen(enemy, T0)
	kill(enemy)
	assert_false(knowledge.is_current(enemy, T0), "Gefallener wird nicht mehr gesehen")
	assert_eq(knowledge.current_contacts(T0).size(), 0, "Gefallener nicht in den Kontakten")
	assert_eq(knowledge.last_known_positions(T0 + 2.0).size(), 0, "für Gefallene wird keine Position gemerkt")


func test_freed_enemy_is_safe() -> void:
	knowledge.report_seen(enemy, T0)
	var freed: Variant = enemy
	enemy.get_squad().free()
	assert_false(knowledge.is_current(freed, T0), "freigegebener Gegner: nicht aktuell, kein Fehler")
	assert_eq(knowledge.current_contacts(T0).size(), 0, "freigegebener Gegner nicht in den Kontakten")
	assert_eq(knowledge.last_known_positions(T0 + 2.0).size(), 0, "freigegebener Gegner wird aufgeräumt")
	assert_false(knowledge.is_current(null, T0), "null ist kein Kontakt")


func test_current_contacts_only_lists_living_enemies() -> void:
	var second := lone_soldier(Faction.Id.SOVIET, Vector3(-30, 0, -20), Vector3.BACK)
	knowledge.report_seen(enemy, T0)
	knowledge.report_seen(second, T0)
	kill(second)
	assert_eq(knowledge.current_contacts(T0), [enemy] as Array[Soldier], "nur der Lebende")
