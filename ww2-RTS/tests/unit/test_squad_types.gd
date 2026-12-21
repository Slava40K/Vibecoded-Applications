extends "res://tests/framework/test_case.gd"
## Trupptypen (seit 21.12.2026): Katalog [SquadTypes] und [SquadType]
## (Flyweight), Ausstattung je Partei ([method FactionFactory.loadout_for]),
## Truppnamen, neue Rollen und neue Waffen.
## Spezifikation: Klassenbeschreibungen von SquadTypes, GermanFactory,
## SovietFactory, Weapons und die Tabelle "Trupps und Verstärkung" in README.md.

## Erwartete Werte je Trupptyp laut README: [Mann, Kosten, Granaten je Soldat].
const EXPECTED: Dictionary = {
	&"rifle": [10, 100, 1],
	&"assault": [6, 120, 3],
	&"recon": [4, 130, 1],
	&"mg": [4, 140, 1],
	&"sniper": [2, 150, 1],
	&"pioneer": [6, 160, 2],
	&"at": [3, 170, 1],
	&"elite": [8, 220, 2],
}
## Waffen, die nur die jeweilige Partei trägt.
const GERMAN_WEAPONS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mg42", &"stg44", &"g43", &"fg42", &"kar98k_scope", &"panzerfaust"]
const SOVIET_WEAPONS: Array[StringName] = [&"mosin", &"ppsh41", &"dp28", &"pps43", &"ptrd41", &"mosin_scope"]
## Neu seit den Trupptypen.
const NEW_WEAPONS: Array[StringName] = [&"mg42", &"stg44", &"g43", &"fg42", &"kar98k_scope", &"panzerfaust", &"pps43", &"ptrd41", &"mosin_scope"]


func _factories() -> Array[FactionFactory]:
	return [FactionFactory.for_faction(Faction.Id.GERMAN), FactionFactory.for_faction(Faction.Id.SOVIET)]


## Zählt die Waffen einer Ausstattungsliste: Kennung -> Anzahl.
static func _weapon_counts(loadout: Array) -> Dictionary:
	var counts: Dictionary = {}
	for entry: Array in loadout:
		counts[entry[1]] = int(counts.get(entry[1], 0)) + 1
	return counts


# --- Katalog -----------------------------------------------------------------------------

func test_catalogue_has_the_eight_stable_ids() -> void:
	assert_eq(SquadTypes.ORDER.size(), 8, "acht Trupptypen")
	for id: StringName in EXPECTED:
		assert_true(SquadTypes.has_type(id), "Trupptyp %s (Vertrag mit Grafik und Audio)" % id)
		assert_has(SquadTypes.ORDER, id, "%s im Menü" % id)
		assert_eq(SquadTypes.get_type(id).id, id, "Kennung %s" % id)
	assert_false(SquadTypes.has_type(&"tank"), "unbekannte Kennung")


func test_types_are_shared_flyweights() -> void:
	for id: StringName in SquadTypes.ORDER:
		assert_true(SquadTypes.get_type(id) == SquadTypes.get_type(id), "%s existiert genau einmal" % id)
	var all := SquadTypes.all()
	assert_eq(all.size(), SquadTypes.ORDER.size(), "all() liefert jeden Typ")
	for i in all.size():
		assert_eq(all[i].id, SquadTypes.ORDER[i], "Menü-Reihenfolge")
		assert_true(all[i] == SquadTypes.get_type(SquadTypes.ORDER[i]), "dasselbe Objekt wie get_type")


func test_menu_runs_from_cheap_to_expensive_with_elite_last() -> void:
	var all := SquadTypes.all()
	for i in range(1, all.size()):
		assert_true(all[i].cost >= all[i - 1].cost, "%s (%d) nicht billiger als %s (%d)" % [all[i].id, all[i].cost, all[i - 1].id, all[i - 1].cost])
	assert_eq(all[-1].id, &"elite", "Elite zuletzt")
	assert_eq(SquadTypes.cheapest_cost(), 100, "billigster Trupp 100 Punkte")
	assert_eq(SquadTypes.cheapest_cost(), SquadTypes.get_type(&"rifle").cost, "Schützentrupp ist der billigste")


func test_costs_and_grenades_match_the_description() -> void:
	for id: StringName in EXPECTED:
		var type := SquadTypes.get_type(id)
		assert_eq(type.cost, EXPECTED[id][1], "Kosten %s" % id)
		assert_eq(type.grenades_per_soldier, EXPECTED[id][2], "Granaten je Soldat %s" % id)
		assert_false(type.display_name.is_empty(), "Name %s" % id)
		assert_false(type.short_name.is_empty(), "Kurzname %s" % id)
		assert_false(type.description.is_empty(), "Beschreibung %s (Tooltip)" % id)


func test_squad_sizes_match_the_description_for_both_factions() -> void:
	for factory in _factories():
		for id: StringName in EXPECTED:
			assert_eq(factory.loadout_for(id).size(), EXPECTED[id][0], "%s: %s hat %d Mann" % [Faction.display_name(factory.get_faction()), id, EXPECTED[id][0]])
	# Der Schützentrupp ist Referenz und größte Einheit.
	for factory in _factories():
		for id: StringName in EXPECTED:
			assert_true(factory.loadout_for(id).size() <= factory.loadout_for(&"rifle").size(), "%s nicht größer als der Schützentrupp" % id)


func test_special_abilities_only_where_described() -> void:
	for id: StringName in SquadTypes.ORDER:
		var type := SquadTypes.get_type(id)
		assert_eq(type.can_build, id == &"pioneer", "nur Pioniere bauen (%s)" % id)
		assert_true(type.spotting >= 1.0, "%s sieht nicht schlechter als normal" % id)
		assert_true(type.concealment > 0.0 and type.concealment <= 1.0, "%s ist nicht auffälliger als normal" % id)
		assert_true(type.suppression_factor > 0.0 and type.suppression_factor <= 1.0, "%s lässt sich nicht leichter niederhalten" % id)
	var sniper := SquadTypes.get_type(&"sniper")
	var recon := SquadTypes.get_type(&"recon")
	var elite := SquadTypes.get_type(&"elite")
	var rifle := SquadTypes.get_type(&"rifle")
	assert_true(sniper.spotting > 1.0 and sniper.concealment < 1.0, "Scharfschützen sehen weiter und sind getarnt")
	assert_true(recon.spotting > 1.0 and recon.concealment < 1.0, "Aufklärer sehen weiter und bleiben länger unentdeckt")
	assert_true(recon.spotting >= sniper.spotting, "Aufklärer haben das Fernglas")
	assert_true(sniper.concealment <= recon.concealment, "Scharfschützen sind am besten getarnt")
	assert_true(elite.accuracy_factor > 1.0, "Elite trifft besser")
	assert_true(elite.suppression_factor < 1.0, "Elite ist schwerer niederzuhalten")
	for value in [rifle.spotting, rifle.concealment, rifle.accuracy_factor, rifle.suppression_factor]:
		assert_eq(value, 1.0, "Schützentrupp ist die Referenz (alle Faktoren 1)")
	assert_eq(rifle.grenade_interval, Squad.GRENADE_INTERVAL, "Standardabstand der Würfe")
	assert_true(SquadTypes.get_type(&"assault").grenade_interval < Squad.GRENADE_INTERVAL, "Sturmtrupp wirft öfter")


# --- Ausstattung je Partei ------------------------------------------------------------------

func test_loadouts_use_only_weapons_of_the_own_faction() -> void:
	for factory in _factories():
		var own := GERMAN_WEAPONS if factory.get_faction() == Faction.Id.GERMAN else SOVIET_WEAPONS
		for id: StringName in SquadTypes.ORDER:
			for entry: Array in factory.loadout_for(id):
				assert_eq(entry.size(), 2, "Paar [Rolle, Waffe]")
				assert_true(Weapons.has_weapon(entry[1]), "Waffe %s bekannt" % entry[1])
				assert_has(own, entry[1], "%s: %s trägt %s" % [Faction.display_name(factory.get_faction()), id, entry[1]])
				assert_true(SoldierRole.DISPLAY_NAMES.has(entry[0]), "Rolle %d hat einen Namen" % entry[0])


func test_first_soldier_leads_the_squad() -> void:
	for factory in _factories():
		for id: StringName in SquadTypes.ORDER:
			var first: int = factory.loadout_for(id)[0][0]
			if id == &"sniper":
				assert_eq(first, SoldierRole.Id.SPOTTER, "Scharfschützentrupp führt der Beobachter")
			else:
				assert_eq(first, SoldierRole.Id.LEADER, "%s: erster ist der Truppführer" % id)


func test_german_loadouts_match_the_description() -> void:
	var f := FactionFactory.for_faction(Faction.Id.GERMAN)
	assert_eq(_weapon_counts(f.loadout_for(&"rifle")), {&"mp40": 1, &"kar98k": 9}, "Schützentrupp: MP 40, 9 × Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"assault")), {&"mp40": 4, &"kar98k": 2}, "Sturmtrupp: 4 × MP 40, 2 × Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"mg")), {&"kar98k": 3, &"mg42": 1}, "MG-Trupp: MG 42, 3 × Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"at")), {&"kar98k": 2, &"panzerfaust": 1}, "Panzerabwehr: Panzerfaust, 2 × Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"sniper")), {&"kar98k": 1, &"kar98k_scope": 1}, "Scharfschützen: Zielfernrohr und Beobachter")
	assert_eq(_weapon_counts(f.loadout_for(&"pioneer")), {&"kar98k": 6}, "Pioniere: 6 × Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"elite")), {&"fg42": 3, &"mp40": 3, &"kar98k": 2}, "Fallschirmjäger: FG 42, MP 40, Kar98k")
	assert_eq(_weapon_counts(f.loadout_for(&"recon")), {&"mp40": 2, &"kar98k": 2}, "Aufklärer: Kar98k und MP 40")


func test_soviet_loadouts_match_the_description() -> void:
	var f := FactionFactory.for_faction(Faction.Id.SOVIET)
	assert_eq(_weapon_counts(f.loadout_for(&"rifle")), {&"mosin": 9, &"dp28": 1}, "Schützentrupp: DP-27, 9 × Mosin")
	assert_eq(_weapon_counts(f.loadout_for(&"assault")), {&"ppsh41": 5, &"pps43": 1}, "Sturmtrupp: 5 × PPSch-41, PPS-43")
	assert_eq(_weapon_counts(f.loadout_for(&"mg")), {&"mosin": 3, &"dp28": 1}, "MG-Trupp: DP-27, 3 × Mosin")
	assert_eq(_weapon_counts(f.loadout_for(&"at")), {&"mosin": 2, &"ptrd41": 1}, "Panzerabwehr: PTRD-41, 2 × Mosin")
	assert_eq(_weapon_counts(f.loadout_for(&"sniper")), {&"mosin": 1, &"mosin_scope": 1}, "Scharfschützen: PU-Zielfernrohr und Beobachter")
	assert_eq(_weapon_counts(f.loadout_for(&"pioneer")), {&"mosin": 6}, "Pioniere: 6 × Mosin")
	assert_eq(_weapon_counts(f.loadout_for(&"elite")), {&"ppsh41": 6, &"mosin": 2}, "Gardesturm: 6 × PPSch-41, 2 × Mosin")
	assert_eq(_weapon_counts(f.loadout_for(&"recon")), {&"ppsh41": 2, &"mosin": 2}, "Aufklärer: Mosin und PPSch-41")


func test_special_weapons_go_to_their_roles() -> void:
	for factory in _factories():
		for id: StringName in SquadTypes.ORDER:
			for entry: Array in factory.loadout_for(id):
				var weapon := Weapons.get_weapon(entry[1])
				if weapon.kind == &"mg":
					assert_eq(entry[0], SoldierRole.Id.MACHINE_GUNNER, "%s trägt der MG-Schütze" % entry[1])
				if weapon.kind == &"launcher" or entry[1] == &"ptrd41":
					assert_eq(entry[0], SoldierRole.Id.ANTI_TANK, "%s trägt der Panzerabwehrschütze" % entry[1])
				if String(entry[1]).ends_with("_scope"):
					assert_eq(entry[0], SoldierRole.Id.SNIPER, "%s trägt der Scharfschütze" % entry[1])
				if entry[0] == SoldierRole.Id.PIONEER:
					assert_eq(id, &"pioneer", "Pioniere nur im Pioniertrupp")


func test_squad_names_per_faction() -> void:
	var german := FactionFactory.for_faction(Faction.Id.GERMAN)
	var soviet := FactionFactory.for_faction(Faction.Id.SOVIET)
	assert_eq(german.squad_name_for(&"elite"), "Fallschirmjägertrupp", "deutsche Elite")
	assert_eq(soviet.squad_name_for(&"elite"), "Gardesturmtrupp", "sowjetische Elite")
	for id: StringName in SquadTypes.ORDER:
		if id == &"elite":
			continue
		assert_eq(german.squad_name_for(id), SquadTypes.get_type(id).display_name, "deutscher Name %s" % id)
		assert_eq(soviet.squad_name_for(id), SquadTypes.get_type(id).display_name, "sowjetischer Name %s" % id)


func test_classic_squad_without_type_is_unchanged() -> void:
	# Rollen 0–2 behalten ihre Zahlenwerte (Verträge), neue Rollen fallen auf das Gewehr zurück.
	assert_eq(SoldierRole.Id.RIFLEMAN, 0, "Schütze 0")
	assert_eq(SoldierRole.Id.LEADER, 1, "Truppführer 1")
	assert_eq(SoldierRole.Id.MACHINE_GUNNER, 2, "MG-Schütze 2")
	var german := FactionFactory.for_faction(Faction.Id.GERMAN)
	var soviet := FactionFactory.for_faction(Faction.Id.SOVIET)
	assert_eq(german.weapon_id_for(SoldierRole.Id.LEADER), &"mp40", "klassischer deutscher Truppführer")
	assert_eq(soviet.weapon_id_for(SoldierRole.Id.MACHINE_GUNNER), &"dp28", "klassischer sowjetischer MG-Schütze")
	for role: SoldierRole.Id in [SoldierRole.Id.SNIPER, SoldierRole.Id.SPOTTER, SoldierRole.Id.ANTI_TANK, SoldierRole.Id.PIONEER, SoldierRole.Id.SUBMACHINE_GUNNER]:
		assert_eq(german.weapon_id_for(role), &"kar98k", "deutsche Rolle %s ohne Eintrag: Kar98k" % SoldierRole.display_name(role))
		assert_eq(soviet.weapon_id_for(role), &"mosin", "sowjetische Rolle %s ohne Eintrag: Mosin" % SoldierRole.display_name(role))
		assert_false(SoldierRole.display_name(role).is_empty(), "Name der Rolle %d" % role)


func test_repeat_builds_pairs() -> void:
	var pairs := FactionFactory.repeat(3, SoldierRole.Id.PIONEER, &"kar98k")
	assert_eq(pairs, [[SoldierRole.Id.PIONEER, &"kar98k"], [SoldierRole.Id.PIONEER, &"kar98k"], [SoldierRole.Id.PIONEER, &"kar98k"]], "drei gleiche Paare")
	assert_eq(FactionFactory.repeat(0, SoldierRole.Id.PIONEER, &"kar98k"), [], "null Mal")


func test_reinforcement_panel_summarises_the_weapons() -> void:
	var german := FactionFactory.for_faction(Faction.Id.GERMAN)
	assert_eq(ReinforcementPanel.weapons_summary(german.loadout_for(&"rifle")), "1 × MP 40, 9 × Karabiner 98k", "Reihenfolge wie in der Liste")
	assert_eq(ReinforcementPanel.weapons_summary([]), "", "leere Liste")


# --- Neue Waffen ---------------------------------------------------------------------------

func test_new_weapons_have_consistent_data() -> void:
	for id: StringName in NEW_WEAPONS:
		assert_true(Weapons.has_weapon(id), "Waffe %s (Vertrag mit Grafik und Audio)" % id)
		var w := Weapons.get_weapon(id)
		assert_true(Weapons.MOVING_FIRE.has(w.kind), "%s: Gattung %s hat Werte für Feuer in Bewegung" % [id, w.kind])
		assert_true(w.effective_range > 0.0 and w.effective_range <= w.max_range, "%s: wirksame Reichweite ≤ größte" % id)
		assert_true(w.magazine_size >= 1 and w.reload_time > 0.0 and w.fire_interval > 0.0, "%s: Magazin, Nachladen, Kadenz" % id)
		assert_true(w.accuracy > 0.0 and w.accuracy <= 1.0, "%s: Genauigkeit" % id)
		assert_true(w.burst_min >= 1 and w.burst_max >= w.burst_min, "%s: Feuerstoß" % id)
		assert_eq(w.is_explosive, id == &"panzerfaust", "%s: Sprenggeschoss nur bei der Panzerfaust" % id)


func test_panzerfaust_fires_a_warhead_with_short_reach() -> void:
	var pf := Weapons.get_weapon(&"panzerfaust")
	assert_eq(pf.kind, &"launcher", "Gattung launcher")
	assert_eq(pf.blast_id, &"panzerfaust", "Sprengkopf")
	var warhead := Grenades.get_data(pf.blast_id)
	assert_not_null(warhead, "Sprengkopf in Grenades")
	assert_true(warhead.kill_radius < Grenades.get_data(&"m24").kill_radius + 0.01 or warhead.kill_radius <= 2.0,
		"gegen Infanterie nur kleine Splitterwirkung (%.1f m)" % warhead.kill_radius)
	assert_true(pf.max_range <= 60.0, "Panzerfaust reicht höchstens 60 m (%.0f m)" % pf.max_range)
	assert_eq(pf.magazine_size, 1, "ein Schuss je Ladung")
	assert_false(pf.can_fire_moving(false), "nicht im Gehen")
	assert_false(Weapons.get_weapon(&"kar98k").is_explosive, "Gewehr ohne Sprengkopf")
	assert_eq(Weapons.get_weapon(&"kar98k").blast_id, &"", "leere Kennung")


func test_scoped_rifles_and_ptrd_only_fire_from_standstill() -> void:
	for id: StringName in [&"kar98k_scope", &"mosin_scope", &"ptrd41"]:
		var w := Weapons.get_weapon(id)
		assert_false(w.can_fire_moving(false), "%s nicht im Gehen" % id)
		assert_false(w.can_fire_moving(true), "%s nicht im Rennen" % id)
	for pair in [[&"kar98k_scope", &"kar98k"], [&"mosin_scope", &"mosin"]]:
		var scoped := Weapons.get_weapon(pair[0])
		var plain := Weapons.get_weapon(pair[1])
		assert_true(scoped.accuracy > plain.accuracy, "%s genauer als %s" % [pair[0], pair[1]])
		assert_true(scoped.effective_range > plain.effective_range, "%s reicht wirksam weiter" % pair[0])


func test_mg42_fires_faster_than_mg34_and_assault_rifles_sit_between() -> void:
	assert_true(Weapons.get_weapon(&"mg42").fire_interval < Weapons.get_weapon(&"mg34").fire_interval, "MG 42 schneller als MG 34")
	var stg := Weapons.get_weapon(&"stg44")
	assert_true(stg.effective_range > Weapons.get_weapon(&"mp40").effective_range, "StG 44 reicht weiter als die MP 40")
	assert_true(stg.effective_range < Weapons.get_weapon(&"kar98k").effective_range, "aber nicht so weit wie das Gewehr")
	assert_true(stg.can_fire_moving(false), "Sturmgewehr schießt im Gehen")
	var moving := Weapons.MOVING_FIRE[&"assault_rifle"] as Dictionary
	assert_true(moving["walk_fire"] > (Weapons.MOVING_FIRE[&"rifle"] as Dictionary)["walk_fire"], "besser als ein Gewehr in Bewegung")
	assert_true(moving["walk_fire"] <= (Weapons.MOVING_FIRE[&"smg"] as Dictionary)["walk_fire"], "höchstens wie eine MP")


# --- Icons je Trupptyp (Vertrag mit Grafik) --------------------------------------------------

func test_every_type_has_its_icons() -> void:
	for id: StringName in SquadTypes.ORDER:
		for hostile in [false, true]:
			var path := SquadIcon.TEXTURE_PATTERN % [id, "hostile" if hostile else "friendly"]
			assert_true(ResourceLoader.exists(path), "Icon %s" % path)
			assert_eq(SquadIcon.texture_for(id, hostile), load(path), "Icon wird benutzt: %s" % path)
		if id != &"rifle":
			assert_true(SquadIcon.TYPE_MARKS.has(id), "Kürzel im gezeichneten Icon: %s" % id)
	assert_false(SquadIcon.TYPE_MARKS.has(&"rifle"), "Schützentrupp ohne Kürzel (Grundzeichen)")
	assert_eq(SquadIcon.texture_for(&"gibt_es_nicht", false), load(SquadIcon.TEXTURE_FRIENDLY), "unbekannter Typ: allgemeines Icon")
	assert_eq(SquadIcon.texture_for(&"gibt_es_nicht", true), load(SquadIcon.TEXTURE_HOSTILE), "unbekannter Typ: allgemeines Feind-Icon")
