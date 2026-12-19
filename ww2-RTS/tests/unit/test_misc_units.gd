extends "res://tests/framework/test_case.gd"
## Unit-Tests für Surface, DragGesture, FactionFactory, SquadBuilder (ohne Baum) und SquadRegistry.

var root: Node3D


func before_each() -> void:
	root = Node3D.new()
	add_child(root)


func after_each() -> void:
	root.free()


# ---------------------------------------------------------------- Surface

func _node_in(group: StringName, parent: Node = root) -> Node3D:
	var n := Node3D.new()
	if not group.is_empty():
		n.add_to_group(group)
	parent.add_child(n)
	return n


func test_surface_groups() -> void:
	var expected := {&"trees": Surface.WOOD, &"fences": Surface.WOOD, &"buildings": Surface.STONE,
		&"trenches": Surface.EARTH, &"sandbags": Surface.EARTH, &"ground": Surface.GROUND}
	for g: StringName in expected:
		assert_eq(Surface.of(_node_in(g)), expected[g], "Gruppe %s" % g)


func test_surface_inherited_from_parent() -> void:
	var house := _node_in(&"buildings")
	var wall := _node_in(&"", house)
	assert_eq(Surface.of(wall), Surface.STONE, "Kind eines Hauses = Stein")


func test_surface_meta_has_priority() -> void:
	var house := _node_in(&"buildings")
	house.set_meta(&"surface", "metal")
	assert_eq(Surface.of(house), Surface.METAL, "Metadaten schlagen Gruppe")
	var child := _node_in(&"", house)
	assert_eq(Surface.of(child), Surface.METAL, "Metadaten der Eltern gelten")
	var own := _node_in(&"trees", house)
	assert_eq(Surface.of(own), Surface.WOOD, "nächster Knoten zuerst (eigene Gruppe vor Eltern-Meta)")


func test_surface_fallbacks() -> void:
	assert_eq(Surface.of(null), Surface.GROUND, "null → Boden")
	assert_eq(Surface.of(_node_in(&"")), Surface.GROUND, "unbekannt → Boden")
	var obj := RefCounted.new()
	assert_eq(Surface.of(obj), Surface.GROUND, "kein Node → Boden")


func test_surface_soldier_is_flesh() -> void:
	var s := FactionFactory.for_faction(Faction.Id.GERMAN).create_soldier(SoldierRole.Id.RIFLEMAN, null)
	assert_eq(Surface.of(s), Surface.FLESH, "Soldat = Fleisch")
	s.free()


# ---------------------------------------------------------------- DragGesture

func test_drag_threshold() -> void:
	var d := DragGesture.new()
	d.begin(Vector2(100, 100))
	assert_true(d.is_active(), "aktiv")
	assert_false(d.is_drag(Vector2(105, 100)), "5 px = Klick")
	assert_true(d.is_drag(Vector2(106, 100)), "6 px = Ziehen")
	assert_eq(d.get_start(), Vector2(100, 100), "Start")


func test_drag_rect_normalized() -> void:
	var d := DragGesture.new()
	d.begin(Vector2(100, 100))
	assert_eq(d.rect_to(Vector2(50, 20)), Rect2(50, 20, 50, 80), "Rechteck nach links oben")
	assert_eq(d.rect_to(Vector2(150, 120)), Rect2(100, 100, 50, 20), "Rechteck nach rechts unten")


func test_drag_end_and_cancel() -> void:
	var d := DragGesture.new()
	assert_false(d.end(), "ohne Beginn")
	d.begin(Vector2.ZERO)
	assert_true(d.end(), "beendet")
	assert_false(d.end(), "zweites Ende")
	d.begin(Vector2.ZERO)
	d.cancel()
	assert_false(d.is_active(), "abgebrochen")
	assert_false(d.end(), "nach Abbruch")


# ---------------------------------------------------------------- FactionFactory

func test_factory_singletons_per_faction() -> void:
	assert_true(FactionFactory.for_faction(Faction.Id.GERMAN) == FactionFactory.for_faction(Faction.Id.GERMAN), "deutsch einmalig")
	assert_true(FactionFactory.for_faction(Faction.Id.SOVIET) is SovietFactory, "sowjetische Fabrik")
	assert_true(FactionFactory.for_faction(Faction.Id.GERMAN) is GermanFactory, "deutsche Fabrik")


func test_factory_loadouts() -> void:
	var expected := {
		Faction.Id.GERMAN: {SoldierRole.Id.RIFLEMAN: &"kar98k", SoldierRole.Id.LEADER: &"mp40", SoldierRole.Id.MACHINE_GUNNER: &"mg34"},
		Faction.Id.SOVIET: {SoldierRole.Id.RIFLEMAN: &"mosin", SoldierRole.Id.LEADER: &"ppsh41", SoldierRole.Id.MACHINE_GUNNER: &"dp28"},
	}
	for f: Faction.Id in expected:
		var fac := FactionFactory.for_faction(f)
		assert_eq(fac.get_faction(), f, "Partei")
		for role: SoldierRole.Id in expected[f]:
			assert_eq(fac.weapon_id_for(role), expected[f][role], "Waffe %s/%s" % [f, role])
			assert_true(fac.create_weapon(role) == Weapons.get_weapon(expected[f][role]), "Flyweight geteilt")


func test_factory_creates_configured_soldier() -> void:
	var s := FactionFactory.for_faction(Faction.Id.SOVIET).create_soldier(SoldierRole.Id.MACHINE_GUNNER, null)
	assert_eq(s.get_faction(), Faction.Id.SOVIET, "Partei")
	assert_eq(s.get_role(), SoldierRole.Id.MACHINE_GUNNER, "Rolle")
	assert_eq(s.get_weapon().id, &"dp28", "Waffe")
	assert_false(s.is_inside_tree(), "noch nicht im Baum")
	s.free()


# ---------------------------------------------------------------- SquadBuilder

func test_builder_roles() -> void:
	assert_eq(SquadBuilder.role_for_index(0), SoldierRole.Id.LEADER, "0 Truppführer")
	assert_eq(SquadBuilder.role_for_index(1), SoldierRole.Id.MACHINE_GUNNER, "1 MG")
	for i in range(2, 12):
		assert_eq(SquadBuilder.role_for_index(i), SoldierRole.Id.RIFLEMAN, "%d Schütze" % i)


func test_builder_size_clamped() -> void:
	assert_eq(SquadBuilder.new().with_size(0)._size, SquadBuilder.MIN_SIZE, "0 → 8")
	assert_eq(SquadBuilder.new().with_size(-5)._size, SquadBuilder.MIN_SIZE, "negativ → 8")
	assert_eq(SquadBuilder.new().with_size(99)._size, SquadBuilder.MAX_SIZE, "99 → 12")
	assert_eq(SquadBuilder.new().with_size(10)._size, 10, "10 bleibt")


func test_builder_fluent_returns_self() -> void:
	var b := SquadBuilder.new()
	assert_true(b.named("x") == b and b.of_faction(Faction.Id.SOVIET) == b and b.player_controlled(true) == b \
		and b.facing(Vector3.BACK) == b and b.at(Vector3.ONE) == b and b.with_size(9) == b \
		and b.with_formation(LineFormation.new()) == b and b.with_cover_selection(ScoredCoverSelection.new()) == b, "Fluent Interface")


func test_squad_configure_name_and_direction() -> void:
	var sq := Squad.new()
	sq.configure("1. Trupp", Faction.Id.SOVIET, true, Vector3(0, 5, -10))
	assert_false(String(sq.name).contains(".") or String(sq.name).contains(" "), "Knotenname bereinigt (%s)" % sq.name)
	assert_eq(sq.get_display_name(), "1. Trupp", "Anzeigename")
	assert_almost(sq.get_enemy_direction(), Vector3(0, 0, -1), 0.0001, "Feindrichtung flach und normiert")
	assert_eq(sq.get_faction(), Faction.Id.SOVIET, "Partei")
	assert_true(sq.is_player_controlled(), "Spieler")
	sq.free()


func test_squad_zero_enemy_direction_gets_fallback() -> void:
	# Edge-Case: facing(Vector3.ZERO) oder senkrecht → Feindrichtung (0,0,0). Dann fallen bei
	# Bewegung ohne Blickrichtung alle Formationsplätze auf einen Punkt.
	var sq := Squad.new()
	sq.configure("X", Faction.Id.GERMAN, false, Vector3.UP)
	assert_true(sq.get_enemy_direction().length() > 0.9, "Feindrichtung bleibt gültig (erhalten %s)" % sq.get_enemy_direction())
	sq.free()


func test_squad_names_unique_for_similar_display_names() -> void:
	# „1. Trupp“ und „1 Trupp“ ergeben beide „1_Trupp“ – Godot benennt den zweiten Knoten dann
	# automatisch um. Nur ein Hinweis: Knotennamen dürfen nicht als Schlüssel dienen.
	var a := Squad.new()
	a.configure("1. Trupp", Faction.Id.GERMAN, false, Vector3.FORWARD)
	var b := Squad.new()
	b.configure("1 Trupp", Faction.Id.GERMAN, false, Vector3.FORWARD)
	root.add_child(a)
	root.add_child(b)
	assert_ne(String(a.name), String(b.name), "Knotennamen eindeutig")


# ---------------------------------------------------------------- SquadRegistry

func test_registry_tracks_tree_membership() -> void:
	var reg := watch(SquadRegistry.squad_registered)
	var unreg := watch(SquadRegistry.squad_unregistered)
	var before := SquadRegistry.get_all().size()
	var sq := Squad.new()
	sq.configure("Reg", Faction.Id.SOVIET, false, Vector3.FORWARD)
	root.add_child(sq)
	assert_eq(SquadRegistry.get_all().size(), before + 1, "angemeldet beim Betreten")
	assert_eq(reg["count"], 1, "Signal registered")
	SquadRegistry.register(sq)
	assert_eq(SquadRegistry.get_all().size(), before + 1, "doppelt anmelden ignoriert")
	assert_has(SquadRegistry.get_squads_of(Faction.Id.SOVIET), sq, "Filter Partei")
	assert_not_has(SquadRegistry.get_player_squads(), sq, "kein Spieler-Trupp")
	sq.free()
	assert_eq(SquadRegistry.get_all().size(), before, "abgemeldet beim Löschen")
	assert_eq(unreg["count"], 1, "Signal unregistered")


func test_registry_unregister_unknown_is_noop() -> void:
	var unreg := watch(SquadRegistry.squad_unregistered)
	var sq := Squad.new()
	SquadRegistry.unregister(sq)
	assert_eq(unreg["count"], 0, "kein Signal")
	sq.free()


func test_registry_get_all_is_copy() -> void:
	var list := SquadRegistry.get_all()
	list.append(Squad.new())
	assert_eq(SquadRegistry.get_all().size(), list.size() - 1, "Kopie")
	list.back().free()


func test_registry_survives_reparenting() -> void:
	# Edge-Case: Trupp wird umgehängt (remove_child/add_child) → kurz ab- und wieder angemeldet.
	var sq := Squad.new()
	root.add_child(sq)
	var other := Node3D.new()
	root.add_child(other)
	sq.reparent(other)
	assert_has(SquadRegistry.get_all(), sq, "nach Umhängen wieder angemeldet")
	assert_eq(SquadRegistry.get_all().count(sq), 1, "genau einmal")
