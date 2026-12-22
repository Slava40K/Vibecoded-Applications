extends "res://tests/framework/test_case.gd"
## Basisklasse für Integrationstests: baut vor jedem Test eine frische [Sandbox]
## und räumt sie danach wieder ab (Trupps melden sich dabei im SquadRegistry ab).

const Sandbox := preload("res://tests/framework/sandbox.gd")

var sandbox: Sandbox


func before_each() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps aus anderen Tests übrig")
	sandbox = Sandbox.new()
	add_child(sandbox)
	await sandbox.ready_for_tests()


func after_each() -> void:
	if is_instance_valid(sandbox):
		sandbox.free()
	await get_tree().physics_frame


## Erster Soldat eines neuen Einzel-Trupps an genau dieser Stelle; übrige Soldaten des
## Trupps werden weit weg geparkt und getötet, damit sie nicht stören.
func lone_soldier(faction: Faction.Id, position: Vector3, enemy_dir: Vector3 = Vector3.FORWARD,
		role_index: int = 2, hold_fire: bool = true) -> Soldier:
	var squad := sandbox.spawn_squad("Einzel%d" % randi(), faction, position, enemy_dir, 8, false, hold_fire)
	var chosen: Soldier = squad._soldiers[role_index]
	for s in squad._soldiers:
		if s != chosen:
			sandbox.place(s, Vector3(150, 0, 150 + randf() * 10))
			s.receive_blast(Vector3.FORWARD, true)
	sandbox.place(chosen, position)
	return chosen


## Tötet einen Soldaten sicher und sofort (Kugeln verwunden manchmal nur schwer).
func kill(soldier: Soldier) -> void:
	soldier.receive_blast(Vector3.FORWARD, true)


## Trifft einen gesunden Soldaten mit einer Kugel, die ihn sicher schwer
## verwundet (Zufallsgenerator des Soldaten passend gesetzt).
func bring_down(soldier: Soldier, direction: Vector3 = Vector3.FORWARD) -> void:
	var rng: RandomNumberGenerator = soldier._rng
	for candidate in 1000:
		rng.seed = candidate
		if rng.randf() < SoldierHealth.LETHAL_CHANCE and rng.randf() < SoldierHealth.DOWNED_CHANCE:
			rng.seed = candidate
			soldier.receive_hit(direction)
			return


## Verwundet einen Soldaten deterministisch.
func wound(soldier: Soldier) -> void:
	soldier._health.apply_hit(0.99)
	soldier.wounded.emit()


## Trägt [param target] als gerade gesehen in das Lagebild des Trupps von
## [param viewer] ein (als hätte ihn ein Kamerad gemeldet). Gilt
## [constant VisionConfig.CONTACT_TIMEOUT] lang; danach muss ihn das Sichtsystem
## selbst sehen. Für Tests, die die Zielwahl unabhängig vom Entdeckungswurf prüfen.
func reveal_to(viewer: Soldier, target: Soldier) -> bool:
	return viewer.get_squad().get_knowledge().report_seen(target, VisionService.now())


## Lässt das Sichtsystem lange genug laufen, dass jeder Soldat mindestens zweimal
## geprüft hat (4 Prüfungen je Soldat und Sekunde).
func let_vision_run(seconds: float = 0.6) -> void:
	await wait_seconds(seconds)


## Liefert, ob der Trupp von [param viewer] den Soldaten [param target] gerade sieht.
func knows(viewer: Soldier, target: Soldier) -> bool:
	return viewer.get_squad().get_knowledge().is_current(target, VisionService.now())


## Setzt eine Haltung per Befehl und wartet, bis sie wirkt.
func set_stance(soldier: Soldier, stance: int) -> void:
	soldier.set_stance_override(stance)
	await wait_frames(2)


## Setzt einen Soldaten in einen Deckungspunkt (Reservierung + Besetzung + Zustand).
func put_in_cover(soldier: Soldier, cover: CoverPoint) -> void:
	sandbox.place(soldier, cover.global_position)
	soldier.get_cover_reservation().reserve(cover)
	soldier.get_cover_reservation().occupy()
	soldier.change_state(SoldierInCoverState.new(soldier, cover))
