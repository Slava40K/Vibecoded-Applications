extends "res://tests/framework/integration_case.gd"
## Block H: kleinere Lücken mit Spielwelt (SquadOrderAdapter Halt/Eingliedern,
## austauschbare Strategien am Trupp, SquadRegistry).

## Formation: alle hintereinander in einer Reihe nach Süden, 5 m Abstand.
class ColumnFormation extends FormationStrategy:
	var calls: int = 0
	func compute_slots(center: Vector3, _facing: Vector3, count: int, _navigation_map: RID) -> Array[Vector3]:
		calls += 1
		var slots: Array[Vector3] = []
		for i in count:
			slots.append(center + Vector3(0, 0, 5.0 * i))
		return slots


## Deckungsauswahl, die immer nur den vorgegebenen Platz liefert.
class FixedCoverSelection extends CoverSelectionStrategy:
	var pick: CoverPoint
	var calls: int = 0
	func select(_candidates: Array[CoverPoint], _target: Vector3, _threat: Vector3, _max_count: int) -> Array[CoverPoint]:
		calls += 1
		var result: Array[CoverPoint] = []
		if pick and pick.is_free():
			result.append(pick)
		return result


func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


# --- SquadOrderAdapter -------------------------------------------------------------

func test_squad_adapter_stop() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	var adapter := squad.as_order_receiver()
	adapter.receive_move(Vector3(0, 0, 40), Vector3.FORWARD, false, false)
	await wait_frames(5)
	assert_true(_moving(squad.alive_soldiers()[0]), "Vorbedingung: marschiert")
	adapter.receive_stop()
	for s in squad.alive_soldiers():
		assert_false(_moving(s), "Halt über den Adapter")


func test_squad_adapter_rejoin() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	squad.set_member_detached(squad.alive_soldiers()[0], true)
	squad.set_member_detached(squad.alive_soldiers()[5], true)
	squad.as_order_receiver().receive_rejoin()
	assert_eq(squad.detached_soldiers().size(), 0, "Eingliedern über den Adapter")


func test_squad_adapter_for_freed_squad_is_safe() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var adapter := squad.as_order_receiver()
	squad.get_parent().remove_child(squad)
	squad.free()
	await wait_frames(1)
	adapter.receive_stop()
	adapter.receive_rejoin()
	adapter.receive_move(Vector3.ZERO, Vector3.FORWARD, true, true)
	assert_true(adapter.is_empty(), "Adapter eines freigegebenen Trupps ist leer")
	assert_null(adapter.get_squad(), "kein Trupp mehr")


func test_same_adapter_instance_is_reused() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	assert_eq(squad.as_order_receiver().get_squad(), squad, "Adapter kennt seinen Trupp")
	assert_eq(squad.as_order_receiver().get_faction(), Faction.Id.GERMAN, "Partei")


# --- Strategien am Trupp austauschbar ------------------------------------------------

func test_set_formation_changes_slots() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	var line := squad.compute_formation(Vector3(0, 0, 50), Vector3.FORWARD, 8, false)
	var column := ColumnFormation.new()
	squad.set_formation(column)
	var slots := squad.compute_formation(Vector3(0, 0, 50), Vector3.FORWARD, 8, false)
	assert_eq(column.calls, 1, "die neue Strategie wird benutzt")
	assert_ne(slots, line, "andere Plätze als die Linie")
	assert_eq(slots[3], Vector3(0, 0, 65), "Plätze der Kolonne")


func test_set_formation_is_used_by_move() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(2)
	squad.set_formation(ColumnFormation.new())
	squad.execute_move(Vector3(0, 0, 40), Vector3.FORWARD, false)
	var xs: Array[float] = []
	var zs: Array[float] = []
	for s in squad.alive_soldiers():
		xs.append(s.get_motor().get_destination().x)
		zs.append(s.get_motor().get_destination().z)
	zs.sort()
	assert_almost(xs.max() - xs.min(), 0.0, 0.6, "alle Ziele liegen hintereinander (Kolonne)")
	assert_almost(zs[-1] - zs[0], 35.0, 1.0, "acht Mann mit 5 m Abstand: 35 m tief")


func test_set_formation_back_to_line() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	squad.set_formation(ColumnFormation.new())
	squad.set_formation(LineFormation.new(4.0, 8))
	var slots := squad.compute_formation(Vector3(0, 0, 50), Vector3.FORWARD, 8, false)
	var xs: Array[float] = []
	for p in slots:
		xs.append(p.x)
	assert_almost(xs.max() - xs.min(), 28.0, 0.01, "Linie mit 4 m Abstand in einer Reihe: 28 m breit")


func test_set_cover_selection_is_used_by_move() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var near := sandbox.add_cover(Vector3(0, 0, 80), Vector3.FORWARD)
	var far := sandbox.add_cover(Vector3(60, 0, 80), Vector3.FORWARD)
	await wait_frames(2)
	var selection := FixedCoverSelection.new()
	selection.pick = far
	squad.set_cover_selection(selection)
	squad.execute_move(Vector3(0, 0, 80), Vector3.FORWARD, true)
	assert_true(selection.calls > 0, "die neue Strategie wird gefragt")
	assert_false(far.is_free(), "der von der Strategie gewählte (ferne) Platz ist reserviert")
	assert_true(near.is_free(), "der nahe Platz, den die Standardauswahl nähme, bleibt frei")
	var with_cover := 0
	for s in squad.alive_soldiers():
		if s.get_cover_reservation().get_reserved() == far:
			with_cover += 1
		assert_true(_moving(s), "alle marschieren (einer in Deckung, der Rest in Formation)")
	assert_eq(with_cover, 1, "genau ein Soldat hat den Platz")


func test_set_cover_selection_is_used_by_member_move() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var far := sandbox.add_cover(Vector3(60, 0, 80), Vector3.FORWARD)
	await wait_frames(2)
	var selection := FixedCoverSelection.new()
	selection.pick = far
	squad.set_cover_selection(selection)
	var s: Soldier = squad.alive_soldiers()[0]
	squad.execute_member_move(s, Vector3(0, 0, 80), Vector3.FORWARD, true, false)
	assert_eq(s.get_cover_reservation().get_reserved(), far, "Einzelbewegung nutzt die neue Strategie")


# --- SquadRegistry ---------------------------------------------------------------------

func test_registry_lists_spawned_squads() -> void:
	var before := SquadRegistry.get_all().size()
	var registered := watch(SquadRegistry.squad_registered)
	var german := sandbox.spawn_squad("Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8, true)
	var soviet := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3(0, 0, -100), Vector3.BACK, 8)
	assert_eq(SquadRegistry.get_all().size(), before + 2, "beide Trupps registriert")
	assert_eq(registered.count, 2, "squad_registered je Trupp")
	assert_has(SquadRegistry.get_player_squads(), german, "Spieler-Trupp gelistet")
	assert_not_has(SquadRegistry.get_player_squads(), soviet, "KI-Trupp ist kein Spieler-Trupp")
	assert_has(SquadRegistry.get_squads_of(Faction.Id.SOVIET), soviet, "nach Partei: Sowjets")
	assert_not_has(SquadRegistry.get_squads_of(Faction.Id.SOVIET), german, "nach Partei: keine Deutschen")
	assert_has(SquadRegistry.get_squads_of(Faction.Id.GERMAN), german, "nach Partei: Deutsche")


func test_registry_register_twice_and_unregister() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var count := SquadRegistry.get_all().size()
	var registered := watch(SquadRegistry.squad_registered)
	var unregistered := watch(SquadRegistry.squad_unregistered)
	SquadRegistry.register(squad)
	assert_eq(SquadRegistry.get_all().size(), count, "doppeltes Registrieren ändert nichts")
	assert_eq(registered.count, 0, "kein zweites Signal")
	SquadRegistry.unregister(squad)
	assert_eq(unregistered.count, 1, "squad_unregistered")
	assert_eq(unregistered.args[0][0], squad, "mit dem Trupp")
	assert_not_has(SquadRegistry.get_all(), squad, "nicht mehr gelistet")
	SquadRegistry.unregister(squad)
	assert_eq(unregistered.count, 1, "doppeltes Abmelden ändert nichts")
	SquadRegistry.register(squad)
	assert_has(SquadRegistry.get_all(), squad, "wieder angemeldet")


func test_registry_forgets_freed_squad() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var unregistered := watch(SquadRegistry.squad_unregistered)
	squad.get_parent().remove_child(squad)
	squad.free()
	await wait_frames(1)
	assert_eq(unregistered.count, 1, "Trupp meldet sich beim Verlassen ab")
	for other in SquadRegistry.get_all():
		assert_true(is_instance_valid(other), "kein ungültiger Eintrag")


func test_registry_get_all_returns_copy() -> void:
	sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	var count := SquadRegistry.get_all().size()
	SquadRegistry.get_all().clear()
	assert_eq(SquadRegistry.get_all().size(), count, "die Liste ist eine Kopie")
