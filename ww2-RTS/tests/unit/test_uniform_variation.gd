extends "res://tests/framework/test_case.gd"
## Uniform-Variation, Helm M35/M38, Mützen sowie Fallschirmjäger und sowjetischer
## Sturmtrupp (Graphics-Modelling, 22.12.2026).
## Spezifikation: HANDOFF.md (Zuständigkeiten Graphics-Modelling), Kopfkommentare von
## [method SoldierModel.uniform_for], [method SoldierModel.style_for] und
## [method SoldierModel.gear_kit], [method GermanFactory.loadout_for].

const GERMAN := 0
const SOVIET := 1

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _model(faction: int, weapon: StringName, variation_seed: int, squad_type: StringName = &"") -> SoldierModel:
	var model := SoldierModel.new()
	add_child(model)
	_nodes.append(model)
	model.build(faction, weapon, variation_seed, squad_type)
	return model


# --- Uniform-Wörterbuch --------------------------------------------------------------------

func test_same_look_gives_the_same_uniform() -> void:
	for faction: int in [GERMAN, SOVIET]:
		for look in SoldierModel.BODY_LOOKS:
			var a := SoldierModel.uniform_for(faction, &"kar98k", look, look)
			var b := SoldierModel.uniform_for(faction, &"kar98k", look, look)
			assert_eq(a, b, "gleiche Eingaben, gleiche Uniform: Partei %d, Ausprägung %d" % [faction, look])


func test_uniform_does_not_change_the_base_table() -> void:
	var before: Dictionary = (SoldierModel.UNIFORMS[GERMAN] as Dictionary).duplicate()
	SoldierModel.uniform_for(GERMAN, &"mp40", 3, 2, &"elite")
	SoldierModel.uniform_for(GERMAN, &"mp40", 4, SoldierModel.HEAD_LOOKS)
	assert_eq(SoldierModel.UNIFORMS[GERMAN], before, "UNIFORMS bleibt unverändert (Kopie je Soldat)")


func test_body_looks_vary_tunic_and_trousers() -> void:
	for faction: int in [GERMAN, SOVIET]:
		var tunics := {}
		var trousers := {}
		for look in SoldierModel.BODY_LOOKS:
			var u := SoldierModel.uniform_for(faction, &"kar98k", look, 0)
			tunics[u["tunic"]] = true
			trousers[u["trousers"]] = true
		assert_true(tunics.size() >= 2, "mehrere Rockfarben je Partei %d: %d" % [faction, tunics.size()])
		assert_true(trousers.size() >= 2, "mehrere Hosenfarben je Partei %d: %d" % [faction, trousers.size()])


func test_head_looks_vary_helmet_colour_and_keep_the_helmet() -> void:
	for faction: int in [GERMAN, SOVIET]:
		var helmets := {}
		for look in SoldierModel.HEAD_LOOKS:
			var u := SoldierModel.uniform_for(faction, &"kar98k", 0, look)
			helmets[u["helmet"]] = true
			assert_false(u.has("headgear"), "Kopf-Ausprägung %d unter HEAD_LOOKS trägt Helm (Partei %d)" % [look, faction])
		assert_true(helmets.size() >= 2, "mehrere Helmfarben je Partei %d: %d" % [faction, helmets.size()])


func test_cap_looks_replace_the_helmet() -> void:
	for faction: int in [GERMAN, SOVIET]:
		for k in SoldierModel.CAP_LOOKS:
			var u := SoldierModel.uniform_for(faction, &"kar98k", 1, SoldierModel.HEAD_LOOKS + k)
			assert_eq(u["headgear"], &"cap_m43" if faction == GERMAN else &"pilotka", "Mütze je Partei %d" % faction)
			assert_true(u.has("cap"), "Mützenfarbe gesetzt")
			assert_false(u.has("helmet_band"), "kein Tarnband an der Mütze")


func test_cap_and_helmet_build_different_heads() -> void:
	var helmet := SoldierModel.uniform_for(GERMAN, &"kar98k", 0, 0)
	var cap := SoldierModel.uniform_for(GERMAN, &"kar98k", 0, SoldierModel.HEAD_LOOKS)
	var a := SoldierMeshes.part(GERMAN, &"head", helmet)
	var b := SoldierMeshes.part(GERMAN, &"head", cap)
	assert_ne(a, b, "Kopf mit Mütze ist ein eigenes Mesh")
	assert_true(b.get_aabb().size.y < a.get_aabb().size.y + 0.001, "Mütze nicht höher als der Helm")


func test_pouches_follow_the_weapon() -> void:
	var expected := {&"kar98k": &"rifle", &"mosin": &"rifle", &"g43": &"rifle", &"mp40": &"smg", &"ppsh41": &"smg",
		&"pps43": &"smg", &"stg44": &"smg", &"fg42": &"smg", &"mg34": &"mg", &"mg42": &"mg", &"dp28": &"mg",
		&"gibt_es_nicht": &"rifle"}
	for weapon: StringName in expected:
		assert_eq(SoldierModel.gear_kit(weapon), expected[weapon], "Taschen für %s" % weapon)
		assert_eq(SoldierModel.uniform_for(GERMAN, weapon, 0, 0)["kit"], expected[weapon], "kit im Wörterbuch für %s" % weapon)


func test_pouches_change_the_torso_mesh() -> void:
	var rifle := SoldierMeshes.part(GERMAN, &"torso", SoldierModel.uniform_for(GERMAN, &"kar98k", 2, 0))
	var smg := SoldierMeshes.part(GERMAN, &"torso", SoldierModel.uniform_for(GERMAN, &"mp40", 2, 0))
	assert_ne(rifle, smg, "Patronentaschen und Magazintaschen ergeben verschiedene Oberkörper")


# --- Ausstattung nach Trupptyp ------------------------------------------------------------

func test_style_for_squad_types() -> void:
	assert_eq(SoldierModel.style_for(GERMAN, &"elite"), &"fj", "deutsche Elite = Fallschirmjäger")
	assert_eq(SoldierModel.style_for(SOVIET, &"assault"), &"sturm", "sowjetischer Sturmtrupp")
	assert_eq(SoldierModel.style_for(SOVIET, &"elite"), &"sturm", "Gardesturmtrupp")
	for t: StringName in [&"", &"rifle", &"assault", &"pioneer", &"mg", &"recon"]:
		assert_eq(SoldierModel.style_for(GERMAN, t), &"line", "deutsch %s = Linie" % t)
	for t: StringName in [&"", &"rifle", &"pioneer", &"mg", &"recon"]:
		assert_eq(SoldierModel.style_for(SOVIET, t), &"line", "sowjetisch %s = Linie" % t)


func test_paratrooper_uniform() -> void:
	var camos := {}
	for body in SoldierModel.BODY_LOOKS:
		for head in SoldierModel.HEAD_LOOKS:
			var u := SoldierModel.uniform_for(GERMAN, &"fg42", body, head, &"elite")
			assert_eq(u["style"], &"fj", "Stil fj")
			assert_eq(u["headgear"], &"m38", "Helm M38")
			assert_eq(u["boot_style"], "jump", "Springerstiefel")
			assert_false(u["zeltbahn"], "keine Zeltbahn")
			assert_false(u["gaiters"], "keine Gamaschen")
			assert_has([0, 1], u["camo"], "Knochensack in Splitter- oder Sumpftarn")
			assert_eq(u["tunic"], SoldierMeshes.CAMO[u["camo"]][0], "Knochensack in Tarnfarbe")
			camos[u["camo"]] = true
	assert_eq(camos.size(), 2, "beide Tarnmuster kommen vor")


func test_paratroopers_never_wear_caps() -> void:
	for s in 120:
		var model := _model(GERMAN, &"fg42", s, &"elite")
		assert_eq(model.get_uniform()["headgear"], &"m38", "Fallschirmjäger %d mit Helm M38" % s)
		model.free()
	_nodes.clear()


func test_some_line_soldiers_wear_caps() -> void:
	var caps := 0
	const N := 300
	for s in N:
		var model := _model(GERMAN, &"kar98k", s)
		if model.get_uniform().get("headgear", &"") == &"cap_m43":
			caps += 1
		model.free()
	_nodes.clear()
	var share := float(caps) / N
	assert_between(share, SoldierModel.CAP_CHANCE * 0.4, SoldierModel.CAP_CHANCE * 2.0,
			"etwa %d %% mit Feldmütze (gemessen %.1f %%)" % [roundi(SoldierModel.CAP_CHANCE * 100.0), share * 100.0])


func test_paratrooper_helmet_differs_from_m35() -> void:
	var m35 := SoldierMeshes.part(GERMAN, &"head", SoldierModel.uniform_for(GERMAN, &"kar98k", 0, 0))
	var m38 := SoldierMeshes.part(GERMAN, &"head", SoldierModel.uniform_for(GERMAN, &"fg42", 0, 0, &"elite"))
	assert_ne(m35, m38, "Helm M38 ist ein eigenes Kopf-Mesh")


func test_soviet_assault_uniform() -> void:
	for body in SoldierModel.BODY_LOOKS:
		for t: StringName in [&"assault", &"elite"]:
			var u := SoldierModel.uniform_for(SOVIET, &"ppsh41", body, 0, t)
			assert_eq(u["style"], &"sturm", "Stil sturm (%s)" % t)
			assert_eq(u["boot_style"], "march", "Kirsa-Stiefel statt Wickelgamaschen")
			assert_eq(u["boots"], SoldierModel.STURM_BOOTS, "Stiefelfarbe")
			assert_true(u["roll_on"], "immer mit Mantelrolle")
			assert_true(u["gasmask"], "Gasmaskentasche")


func test_soviet_assault_shins_differ_from_line() -> void:
	var line := SoldierMeshes.part(SOVIET, &"shin", SoldierModel.uniform_for(SOVIET, &"ppsh41", 0, 0))
	var sturm := SoldierMeshes.part(SOVIET, &"shin", SoldierModel.uniform_for(SOVIET, &"ppsh41", 0, 0, &"assault"))
	assert_ne(line, sturm, "Stiefel statt Wickelgamaschen ergeben andere Unterschenkel")


func test_paratrooper_loadout_five_fg42_three_mp40() -> void:
	var loadout: Array = FactionFactory.for_faction(Faction.Id.GERMAN).loadout_for(&"elite")
	var count := {}
	for entry: Array in loadout:
		count[entry[1]] = int(count.get(entry[1], 0)) + 1
	assert_eq(loadout.size(), 8, "acht Mann")
	assert_eq(count.get(&"fg42", 0), 5, "fünf FG 42 (mit Truppführer)")
	assert_eq(count.get(&"mp40", 0), 3, "drei MP 40")
	assert_eq(loadout[0][1], &"fg42", "Truppführer mit FG 42")


# --- Soldaten im Trupp --------------------------------------------------------------------

func test_squad_type_reaches_the_model() -> void:
	var cases := [[Faction.Id.GERMAN, &"elite", &"fj"], [Faction.Id.SOVIET, &"assault", &"sturm"],
		[Faction.Id.SOVIET, &"elite", &"sturm"], [Faction.Id.GERMAN, &"rifle", &"line"]]
	for c: Array in cases:
		var squad := SquadBuilder.new().named("Trupp").of_faction(c[0]).of_type(SquadTypes.get_type(c[1])) \
			.facing(Vector3.FORWARD).at(Vector3.ZERO).build(self)
		_nodes.append(squad)
		for soldier: Soldier in squad.alive_soldiers():
			var model: SoldierModel = soldier._model
			assert_eq(model.get_uniform()["style"], c[2], "%s/%s trägt Stil %s" % [c[0], c[1], c[2]])
			assert_eq(model.get_uniform()["kit"], SoldierModel.gear_kit(soldier.get_weapon().id), "Taschen passen zur Waffe")
		squad.free()
	_nodes.clear()
	await wait_frames(1)
