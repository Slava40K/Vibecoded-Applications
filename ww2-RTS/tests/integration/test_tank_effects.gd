extends "res://tests/framework/integration_case.gd"
## Effekte der Panzer im Pixel-Look: Mündungsfeuer der Kanone
## ([TankMuzzleBlast]) mit Stichflamme, Stern und Mündungsbremse, kleines
## Mündungsfeuer der MGs und der Brand eines zerstörten Panzers ([TankFire])
## mit seinen Phasen.
## Spezifikation: PANZER_MODELLE.md, Abschnitt „Effekte".

const SCENES: Dictionary = {
	TankBlueprint.Kind.T34: "res://scenes/vehicles/tank_t34.tscn",
	TankBlueprint.Kind.PANZER_3: "res://scenes/vehicles/tank_panzer3.tscn",
	TankBlueprint.Kind.PANZER_4: "res://scenes/vehicles/tank_panzer4.tscn",
}


func get_timeout_seconds() -> float:
	return 90.0


## Hängt das Modell eines Panzers des Typs [param kind] an der Stelle
## [param at] in die Testwelt.
func _model(kind: TankBlueprint.Kind, at: Vector3 = Vector3.ZERO, wrecked: bool = false) -> TankVisual:
	var tank := (load(SCENES[kind]) as PackedScene).instantiate() as TankVisual
	tank.position = at
	tank.variant = 0
	tank.wrecked = wrecked
	sandbox.add_child(tank)
	return tank


## Stellt einen kämpfenden Panzer des Typs [param kind] an die Stelle [param at].
func _tank(kind: TankBlueprint.Kind, at: Vector3) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at
	sandbox.add_child(tank)
	return tank


## Hält [param targets] [param seconds] lang im Lagebild der Besatzung von [param tank].
func _keep_known(tank: Tank, targets: Array, seconds: float) -> void:
	for i in int(seconds * 60.0):
		for target: Soldier in targets:
			if is_instance_valid(target) and target.is_alive():
				tank.get_observer().get_knowledge().report_seen(target, VisionService.now())
		await get_tree().physics_frame


## Zählt in [param counter] unter [param key] jedes Mündungsfeuer, das an
## [param marker] gehängt wird.
func _count_flashes(marker: Node, counter: Dictionary, key: String) -> void:
	counter[key] = 0
	marker.child_entered_tree.connect(func(child: Node) -> void:
		if child is TankMuzzleBlast:
			counter[key] += 1)


# ================================================================ Mündungsfeuer der Kanone

func test_cannon_shot_shows_a_pixel_muzzle_blast() -> void:
	var lengths: Dictionary = {}
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _model(kind, Vector3(float(kind) * 14.0, 0.0, 0.0))
		var bp := tank.get_blueprint()
		assert_null(tank.get_node_or_null(^"Turret/Gun/Muzzle/MuzzleBlast"), "%s: vor dem Schuss kein Mündungsfeuer" % tank.name)
		tank.play_fire()
		var blast := tank.get_node_or_null(^"Turret/Gun/Muzzle/MuzzleBlast") as TankMuzzleBlast
		assert_not_null(blast, "%s: Mündungsfeuer hängt an der Mündungsmarke" % tank.name)
		if blast == null:
			continue
		assert_false(blast.is_small(), "%s: großes Mündungsfeuer der Kanone" % tank.name)
		assert_almost(blast.get_flash_length(), bp.caliber * TankMuzzleBlast.LENGTH_PER_CALIBER, 0.0001, "%s: Länge folgt dem Kaliber" % tank.name)
		lengths[kind] = blast.get_flash_length()
		for part: String in ["Jet", "Star"]:
			var flame := blast.get_node_or_null(part) as MeshInstance3D
			assert_not_null(flame, "%s: Flamme %s" % [tank.name, part])
			if flame:
				assert_not_null(flame.mesh, "%s: %s hat ein Mesh" % [tank.name, part])
				var material := flame.material_override as ShaderMaterial
				assert_not_null(material, "%s: %s nutzt den Pixel-Shader" % [tank.name, part])
				if material:
					assert_eq(material.shader, TankMuzzleBlast.SHADER, "%s: %s zeichnet mit pixel_muzzle_flash" % [tank.name, part])
					assert_eq(int(material.get_shader_parameter(&"frames")), TankMuzzleBlast.FRAMES, "%s: %s läuft in Einzelbildern" % [tank.name, part])
				assert_true(flame.visible, "%s: %s ist beim Schuss zu sehen" % [tank.name, part])
		assert_true(blast.get_node_or_null(^"Light") is OmniLight3D, "%s: Lichtblitz" % tank.name)
		var with_brake := kind == TankBlueprint.Kind.PANZER_4
		assert_eq(bp.muzzle_brake, with_brake, "%s: Mündungsbremse laut Bauplan" % tank.name)
		assert_eq(blast.has_muzzle_brake(), with_brake, "%s: Mündungsbremse am Mündungsfeuer" % tank.name)
		assert_eq(blast.get_node_or_null(^"BrakeLeft") != null, with_brake, "%s: Flamme links aus der Mündungsbremse" % tank.name)
		assert_eq(blast.get_node_or_null(^"BrakeRight") != null, with_brake, "%s: Flamme rechts aus der Mündungsbremse" % tank.name)
		assert_true(blast.find_children("*", "GPUParticles3D", true, false).size() >= 3, "%s: Funken, Feuerballen und Pulverqualm" % tank.name)
	assert_true(lengths[TankBlueprint.Kind.T34] > lengths[TankBlueprint.Kind.PANZER_3], "76 mm blitzen größer als 50 mm")


func test_muzzle_blast_plays_its_frames_and_removes_itself() -> void:
	var tank := _model(TankBlueprint.Kind.PANZER_4)
	tank.play_fire()
	var blast := tank.get_node(^"Turret/Gun/Muzzle/MuzzleBlast") as TankMuzzleBlast
	var finished := watch(blast.flash_finished)
	var jet := blast.get_node(^"Jet") as MeshInstance3D
	assert_almost(blast.get_progress(), 0.0, 0.0001, "beginnt beim ersten Bild")
	await wait_seconds(TankMuzzleBlast.CANNON_FLASH_TIME * 0.5)
	assert_between(blast.get_progress(), 0.2, 0.8, "läuft während der Flammenzeit")
	assert_almost(float(jet.get_instance_shader_parameter(&"progress")), blast.get_progress(), 0.0001, "die Flamme bekommt den Fortschritt")
	assert_eq(finished["count"], 0, "noch nicht erloschen")
	await wait_seconds(TankMuzzleBlast.CANNON_FLASH_TIME * 0.5 + 0.1)
	assert_eq(finished["count"], 1, "Signal flash_finished nach der Flammenzeit")
	assert_almost(blast.get_progress(), 1.0, 0.0001, "letztes Bild erreicht")
	for part: String in ["Jet", "Star", "BrakeLeft", "BrakeRight"]:
		assert_false((blast.get_node(part) as MeshInstance3D).visible, "%s ist erloschen" % part)
	assert_null(blast.get_node_or_null(^"Light"), "der Lichtblitz ist weg")
	assert_true(is_instance_valid(blast), "der Qualm zieht noch ab")
	await wait_seconds(blast.get_lifetime())
	assert_false(is_instance_valid(blast), "danach entfernt sich das Mündungsfeuer selbst")
	assert_eq((tank.get_node(^"Turret/Gun/Muzzle") as Node).get_child_count(), 0, "die Mündungsmarke ist wieder leer")


func test_muzzle_flames_share_materials_and_differ_by_seed() -> void:
	var a := _model(TankBlueprint.Kind.T34, Vector3(0, 0, 0))
	var b := _model(TankBlueprint.Kind.T34, Vector3(15, 0, 0))
	a.play_fire()
	b.play_fire()
	var jet_a := a.get_node(^"Turret/Gun/Muzzle/MuzzleBlast/Jet") as MeshInstance3D
	var jet_b := b.get_node(^"Turret/Gun/Muzzle/MuzzleBlast/Jet") as MeshInstance3D
	var star_a := a.get_node(^"Turret/Gun/Muzzle/MuzzleBlast/Star") as MeshInstance3D
	assert_eq(jet_a.material_override, jet_b.material_override, "alle Stichflammen teilen ein Material")
	assert_eq(jet_a.mesh, jet_b.mesh, "und ein Mesh")
	assert_ne(jet_a.material_override, star_a.material_override, "der Stern hat seine eigene Form")
	assert_ne(float(jet_a.get_instance_shader_parameter(&"seed")), float(jet_b.get_instance_shader_parameter(&"seed")), "jeder Schuss sieht anders aus")
	assert_almost(jet_a.scale.z, a.get_blueprint().caliber * TankMuzzleBlast.LENGTH_PER_CALIBER, 0.0001, "die Stichflamme reicht ihre Länge nach vorn")


func test_second_shot_adds_a_fresh_blast() -> void:
	var tank := _model(TankBlueprint.Kind.PANZER_3)
	var muzzle := tank.get_node(^"Turret/Gun/Muzzle") as Node
	tank.play_fire()
	await wait_seconds(0.5)
	tank.play_fire()
	assert_eq(muzzle.get_child_count(), 2, "der Qualm des ersten Schusses steht noch, der zweite blitzt neu")
	var fresh := muzzle.get_child(1) as TankMuzzleBlast
	assert_true((fresh.get_node(^"Jet") as MeshInstance3D).visible, "die neue Flamme ist zu sehen")
	assert_false(((muzzle.get_child(0) as TankMuzzleBlast).get_node(^"Jet") as MeshInstance3D).visible, "die alte ist erloschen")


# ================================================================ Mündungsfeuer der MGs

func test_machine_gun_flash_sits_at_its_marker() -> void:
	var tank := _model(TankBlueprint.Kind.PANZER_4)
	tank.play_mg_fire(true)
	tank.play_mg_fire(false)
	var coax := tank.get_node_or_null(^"Turret/Gun/CoaxMuzzle/MgFlash") as TankMuzzleBlast
	var bow := tank.get_node_or_null(^"BowMg/MgFlash") as TankMuzzleBlast
	assert_not_null(coax, "achsparalleles MG blitzt an seiner Marke")
	assert_not_null(bow, "Bug-MG blitzt an seiner Marke")
	assert_null(tank.get_node_or_null(^"Turret/Gun/Muzzle/MuzzleBlast"), "die Kanone bleibt dunkel")
	for flash: TankMuzzleBlast in [coax, bow]:
		if flash == null:
			continue
		assert_true(flash.is_small(), "kleines Mündungsfeuer")
		assert_almost(flash.get_flash_length(), TankMuzzleBlast.MG_LENGTH, 0.0001, "feste Länge")
		assert_true(flash.get_flash_length() < tank.get_blueprint().caliber * TankMuzzleBlast.LENGTH_PER_CALIBER / 3.0, "viel kleiner als das der Kanone")
		assert_not_null(flash.get_node_or_null(^"Jet"), "Stichflamme")
		assert_not_null(flash.get_node_or_null(^"Star"), "Stern")
		assert_null(flash.get_node_or_null(^"Light"), "kein eigenes Licht (den Lichtblitz zeigt der allgemeine Schusseffekt)")
		assert_eq(flash.find_children("*", "GPUParticles3D", true, false).size(), 0, "keine Teilchen je Schuss")
	await wait_seconds(0.25)
	assert_false(is_instance_valid(coax), "nach einem Wimpernschlag wieder weg")
	assert_false(is_instance_valid(bow), "nach einem Wimpernschlag wieder weg")


func test_tank_machine_guns_flash_with_every_shot() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, 40))
	var squad := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	var flashes: Dictionary = {}
	_count_flashes(tank.get_visual().get_node(^"Turret/Gun/CoaxMuzzle"), flashes, "coax")
	_count_flashes(tank.get_visual().get_node(^"BowMg"), flashes, "bow")
	_count_flashes(tank.get_visual().get_node(^"Turret/Gun/Muzzle"), flashes, "cannon")
	var fired := watch(GameEvents.shot_fired)
	await _keep_known(tank, squad.alive_soldiers(), 6.0)
	var mg_shots := 0
	var cannon_shots := 0
	for args: Array in fired["args"]:
		if args[0] == &"mg34":
			mg_shots += 1
		elif args[0] == tank.get_main_gun().get_weapon().id:
			cannon_shots += 1
	assert_true(mg_shots >= 6, "die MGs schießen (%d Schuss)" % mg_shots)
	assert_eq(int(flashes["coax"]) + int(flashes["bow"]), mg_shots, "jeder MG-Schuss zeigt sein Mündungsfeuer")
	assert_eq(int(flashes["cannon"]), cannon_shots, "jeder Kanonenschuss zeigt sein Mündungsfeuer (%d)" % cannon_shots)


func test_wreck_shows_no_muzzle_fire() -> void:
	var wreck := _model(TankBlueprint.Kind.T34, Vector3.ZERO, true)
	wreck.play_fire()
	wreck.play_mg_fire(true)
	wreck.play_mg_fire(false)
	assert_eq(wreck.find_children("*", "TankMuzzleBlast", true, false).size(), 0, "ein Wrack feuert nicht")


# ================================================================ Brennender Panzer

func test_blueprints_place_the_fire_on_the_model() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var bp := TankBlueprint.for_kind(kind)
		var bounds := bp.hull_bounds()
		assert_true(bp.engine_deck.z > bp.turret_pivot.z + 0.5, "%d: Motorabdeckung liegt hinter dem Turm" % kind)
		assert_true(bp.engine_deck.z < bounds.end.z, "%d: und noch auf der Wanne" % kind)
		assert_almost(bp.engine_deck.x, 0.0, 0.0001, "%d: mittig" % kind)
		assert_between(bp.engine_deck.y, bp.turret_pivot.y - 0.4, bp.turret_pivot.y + 0.2, "%d: auf Höhe des Wannendachs" % kind)
		assert_between(bp.turret_hatch.y, 0.3, 1.0, "%d: Turmluke auf dem Turmdach" % kind)
		assert_true(bp.turret_hatch.length() < 1.2, "%d: Turmluke nahe am Drehkranz" % kind)


func test_ignite_sets_the_tank_on_fire() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var wreck := _model(kind, Vector3(float(kind) * 16.0, 0.0, 0.0), true)
		assert_false(wreck.is_burning(), "%s: ein Wrack brennt nicht von selbst" % wreck.name)
		assert_null(wreck.get_fire(), "%s: ohne Brand kein Feuerknoten" % wreck.name)
		var fire := wreck.ignite()
		assert_not_null(fire, "%s: ignite liefert den Brand" % wreck.name)
		if fire == null:
			continue
		assert_eq(wreck.get_node_or_null(^"Fire"), fire, "%s: Knoten Fire" % wreck.name)
		assert_eq(wreck.get_fire(), fire, "%s: get_fire" % wreck.name)
		assert_true(wreck.is_burning(), "%s: brennt" % wreck.name)
		assert_eq(fire.get_phase(), TankFire.Phase.BLAZE, "%s: Phase Vollbrand" % wreck.name)
		assert_false(fire.is_in_group(&"smoke_columns"), "%s: der Brand brennt keine Häuser nieder" % wreck.name)
		var flames := fire.get_flames()
		assert_eq(flames.size(), 4, "%s: vier Brandherde" % wreck.name)
		var bp := wreck.get_blueprint()
		var bounds := bp.hull_bounds().grow(0.2)
		for i in flames.size():
			var flame := flames[i]
			assert_eq(String(flame.name), "Flame%d" % i, "%s: Name der Flamme" % wreck.name)
			var material := flame.material_override as ShaderMaterial
			assert_not_null(material, "%s: Flamme %d nutzt den Pixel-Shader" % [wreck.name, i])
			if material:
				assert_eq(material.shader, TankFire.SHADER, "%s: Flamme %d zeichnet mit pixel_flame" % [wreck.name, i])
			assert_between(flame.position.x, bounds.position.x, bounds.end.x, "%s: Flamme %d über der Wanne (x)" % [wreck.name, i])
			assert_between(flame.position.z, bounds.position.z, bounds.end.z, "%s: Flamme %d über der Wanne (z)" % [wreck.name, i])
			assert_true(flame.position.y > bp.ground_clearance + 0.5, "%s: Flamme %d sitzt oben auf dem Panzer" % [wreck.name, i])
		assert_eq(flames[0].position, bp.engine_deck, "%s: Hauptbrand über dem Motor" % wreck.name)
		assert_true(flames[3].position.y > flames[0].position.y, "%s: die letzte Flamme schlägt aus der Turmluke" % wreck.name)
		assert_true(fire.get_node_or_null(^"Light") is OmniLight3D, "%s: Feuerschein" % wreck.name)
		assert_true(fire.find_children("*", "GPUParticles3D", true, false).size() >= 3, "%s: Feuerballen, Funken und Rauch" % wreck.name)
	await wait_seconds(TankFire.FLARE_UP_TIME + 0.2)
	for node in sandbox.find_children("Fire", "TankFire", true, false):
		var fire := node as TankFire
		assert_almost(fire.get_intensity(), 1.0, 0.0001, "nach dem Auflodern volle Stärke")
		for flame in fire.get_flames():
			assert_true(flame.visible, "die Flammen sind zu sehen")
			assert_almost(float(flame.get_instance_shader_parameter(&"intensity")), 1.0, 0.0001, "und bekommen die Stärke")
		assert_true((fire.get_node(^"Light") as OmniLight3D).light_energy > 0.0, "das Licht flackert")


func test_fire_burns_down_in_phases() -> void:
	var wreck := _model(TankBlueprint.Kind.PANZER_4, Vector3.ZERO, true)
	var fire := wreck.ignite(2.0, 0.5)
	var phases := watch(fire.phase_changed)
	assert_almost(fire.burn_time, 2.0, 0.0001, "Brenndauer übernommen")
	assert_almost(fire.smolder_time, 0.5, 0.0001, "Schweldauer übernommen")
	assert_true(await wait_until(func() -> bool: return fire.get_phase() == TankFire.Phase.DYING, 3.0), "nach der Brenndauer geht das Feuer aus")
	assert_true(wreck.is_burning(), "beim Ausgehen sind noch Flammen zu sehen")
	var early := fire.get_intensity()
	await wait_seconds(TankFire.DYING_TIME * 0.5)
	assert_true(fire.get_intensity() < early - 0.3, "die Flammen werden kleiner (%.2f nach %.2f)" % [fire.get_intensity(), early])
	assert_true(await wait_until(func() -> bool: return fire.get_phase() == TankFire.Phase.SMOLDER, TankFire.DYING_TIME), "dann schwelt das Wrack")
	assert_false(wreck.is_burning(), "beim Schwelen brennt nichts mehr")
	assert_almost(fire.get_intensity(), 0.0, 0.0001, "keine Flammen")
	for flame in fire.get_flames():
		assert_false(flame.visible, "die Flammen sind verschwunden")
	assert_almost((fire.get_node(^"Light") as OmniLight3D).light_energy, 0.0, 0.0001, "der Feuerschein ist aus")
	assert_true(await wait_until(func() -> bool: return fire.get_phase() == TankFire.Phase.OUT, 2.0), "zuletzt ist der Brand aus")
	var seen: Array = []
	for args: Array in phases["args"]:
		seen.append(args[0])
	assert_eq(seen, [TankFire.Phase.DYING, TankFire.Phase.SMOLDER, TankFire.Phase.OUT], "Signal phase_changed für jede Phase")
	wreck.ignite(5.0, 5.0)
	assert_true(wreck.is_burning(), "ein erloschenes Wrack lässt sich wieder anzünden")
	assert_eq(fire.get_flames().size(), 4, "mit denselben Brandherden")


func test_short_fire_never_flares_up_while_dying() -> void:
	var wreck := _model(TankBlueprint.Kind.T34, Vector3.ZERO, true)
	var fire := wreck.ignite(TankFire.FLARE_UP_TIME * 0.5, 1.0)
	assert_true(await wait_until(func() -> bool: return fire.get_phase() == TankFire.Phase.DYING, 2.0), "der kurze Brand geht aus")
	var peak := fire.get_intensity()
	assert_between(peak, 0.3, 0.7, "er ist nur halb aufgelodert")
	await wait_seconds(1.0)
	assert_true(fire.get_intensity() < peak, "und wird beim Ausgehen nur kleiner (%.2f nach %.2f)" % [fire.get_intensity(), peak])
	assert_true(fire.get_intensity() > 0.0, "ohne schlagartig zu verlöschen")


func test_extinguish_and_burning_property() -> void:
	var wreck := (load(SCENES[TankBlueprint.Kind.T34]) as PackedScene).instantiate() as TankVisual
	wreck.wrecked = true
	wreck.burning = true
	assert_false(wreck.is_burning(), "außerhalb der Szene brennt nichts")
	sandbox.add_child(wreck)
	assert_true(wreck.is_burning(), "burning zündet das Wrack beim Einhängen")
	await wait_frames(5)
	wreck.extinguish()
	assert_false(wreck.is_burning(), "gelöscht")
	assert_eq(wreck.get_fire().get_phase(), TankFire.Phase.OUT, "Phase aus")
	for flame in wreck.get_fire().get_flames():
		assert_false(flame.visible, "keine Flammen mehr")
	wreck.burning = true
	assert_true(wreck.is_burning(), "burning zündet wieder")
	wreck.burning = false
	assert_false(wreck.is_burning(), "und löscht")


func test_fire_seats_follow_a_rebuild() -> void:
	var tank := _model(TankBlueprint.Kind.T34, Vector3.ZERO, true)
	var fire := tank.ignite()
	tank.build(TankBlueprint.Kind.PANZER_4, 0, true)
	assert_true(tank.is_burning(), "der Brand übersteht den Umbau")
	var flames := fire.get_flames()
	assert_eq(flames.size(), 4, "wieder vier Brandherde")
	assert_eq(flames[0].position, TankBlueprint.for_kind(TankBlueprint.Kind.PANZER_4).engine_deck, "am Motor des neuen Typs")
	assert_eq(String(flames[0].name), "Flame0", "die Namen bleiben")
	await wait_frames(3)
	assert_eq(fire.find_children("Flame*", "MeshInstance3D", false, false).size(), 4, "die alten Flammen sind entfernt")


func test_destroyed_tank_burns() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, 20))
	await wait_frames(3)
	assert_false(tank.get_visual().is_burning(), "ein heiler Panzer brennt nicht")
	tank.destroy()
	var visual := tank.get_visual()
	assert_true(visual.wrecked, "Wrack")
	assert_true(visual.is_burning(), "ein zerstörter Panzer brennt")
	assert_eq(visual.get_fire().get_phase(), TankFire.Phase.BLAZE, "Vollbrand")
	assert_true(visual.get_fire().burn_time >= 20.0, "er brennt eine ganze Weile")
	var decals := sandbox.find_children("*", "Decal", true, false).size()
	await wait_seconds(1.0)
	assert_true(visual.is_burning(), "und brennt weiter")
	assert_eq(sandbox.find_children("*", "Decal", true, false).size(), decals + 1, "unter dem Wrack liegt ein Brandfleck")
	visual.ignite()
	await wait_frames(3)
	assert_eq(sandbox.find_children("*", "Decal", true, false).size(), decals + 1, "erneutes Anzünden legt keinen zweiten")
	assert_eq(visual.find_children("*", "TankMuzzleBlast", true, false).size(), 0, "aber feuert nicht mehr")


# ================================================================ Vorschauszene

## Schickt der Vorschau [param preview] einen Druck auf die Taste [param keycode].
func _press(preview: TankPreview, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	preview._unhandled_key_input(event)


func test_preview_shows_fire_and_reacts_to_its_keys() -> void:
	var preview := (load("res://scenes/vehicles/tank_preview.tscn") as PackedScene).instantiate() as TankPreview
	preview.animate = false
	sandbox.add_child(preview)
	await wait_frames(5)
	var burning := preview.get_node(^"WreckPanzer4") as TankVisual
	var cold := preview.get_node(^"WreckT34") as TankVisual
	assert_true(burning.is_burning(), "das Wrack des Panzer IV brennt von Anfang an")
	assert_false(cold.is_burning(), "das Wrack des T-34 nicht")
	_press(preview, KEY_B)
	assert_false(burning.is_burning(), "B löscht das brennende Wrack")
	assert_true(cold.is_burning(), "und zündet das andere an")
	_press(preview, KEY_M)
	_press(preview, KEY_SPACE)
	for name: String in ["T34", "Panzer3", "Panzer4"]:
		var tank := preview.get_node(name) as TankVisual
		assert_not_null(tank.get_node_or_null(^"Turret/Gun/CoaxMuzzle/MgFlash"), "%s: M lässt das achsparallele MG blitzen" % name)
		assert_not_null(tank.get_node_or_null(^"BowMg/MgFlash"), "%s: und das Bug-MG" % name)
		assert_not_null(tank.get_node_or_null(^"Turret/Gun/Muzzle/MuzzleBlast"), "%s: die Leertaste feuert die Kanone" % name)
	await wait_frames(3)
