extends "res://tests/framework/test_case.gd"
## Runde 6: Der Hilfetext ([constant HelpPanel.HELP_TEXT]) nennt Spielwerte.
## Diese Tests halten ihn mit dem Code in Einklang: Ändert jemand einen Wert,
## wird auch der Text angepasst.


func _help() -> String:
	return HelpPanel.HELP_TEXT


func test_help_names_flag_radius_and_score() -> void:
	var point := CapturePoint.new()
	assert_true(_help().contains("Umkreis von %d m" % int(point.radius)), "Radius %d m" % int(point.radius))
	point.free()
	var rules := ConquestRules.new()
	assert_true(_help().contains("%d Siegpunkte gewinnen" % int(rules.score_to_win)), "%d Punkte" % int(rules.score_to_win))
	assert_true(_help().contains("Je Flagge und Sekunde %d Siegpunkt" % int(rules.points_per_second)), "Punkte je Sekunde")
	rules.free()
	# Seit den drei Flaggen (21.12.2026): 500 statt 300 Siegpunkte.
	var setup := GameSetup.new()
	assert_eq(setup.score_to_win, 500.0, "GameSetup: 500 Siegpunkte")
	setup.free()


## Seit dem Verstärkungssystem nennt die Hilfe Nachschub, Lieferzeit, Höchstzahl
## und die Pionierbefehle mit den Werten aus dem Code.
func test_help_names_reinforcement_values() -> void:
	var manager := ReinforcementManager.new()
	assert_true(_help().contains("Nachschubpunkte: %s je Sekunde" % _de(manager.base_points_per_second)), "Grundnachschub")
	assert_true(_help().contains("dazu %s je gehaltener Flagge" % _de(manager.points_per_flag)), "Nachschub je Flagge")
	assert_true(_help().contains("nach %d s" % int(manager.delivery_time)), "Lieferzeit")
	assert_true(_help().contains("Höchstens %d Trupps" % manager.max_squads), "Höchstzahl der Trupps")
	manager.free()
	assert_true(_help().contains("höchstens %d)" % Squad.MAX_FORTIFICATIONS), "höchstens %d Feldstellungen" % Squad.MAX_FORTIFICATIONS)
	assert_true(_help().contains("(%d s," % int(FortificationSite.BUILD_TIME)), "Bauzeit %d s" % int(FortificationSite.BUILD_TIME))
	var setup := GameSetup.new()
	assert_true(_help().contains("Beide Seiten beginnen mit einem %s" % SquadTypes.get_type(setup.start_squad_type).display_name), "Starttrupp")
	setup.free()
	var words := ["keine", "eine", "zwei", "drei", "vier"]
	assert_true(_help().contains("Sturmtrupp %s" % words[SquadTypes.get_type(&"assault").grenades_per_soldier]), "Granaten Sturmtrupp")
	assert_eq(SquadTypes.get_type(&"pioneer").grenades_per_soldier, SquadTypes.get_type(&"elite").grenades_per_soldier,
		"Pioniere und Elite gleich viele Granaten (Hilfe nennt sie zusammen)")
	assert_true(_help().contains("Pioniere und Elite %s" % words[SquadTypes.get_type(&"elite").grenades_per_soldier]), "Granaten Pioniere und Elite")
	assert_true(_help().contains("Jeder Soldat hat %s" % words[SquadTypes.get_type(&"rifle").grenades_per_soldier]), "Granaten Schützentrupp")


func test_help_names_vision_ranges() -> void:
	assert_true(_help().contains("Sicht höchstens %d m" % int(VisionConfig.MAX_SIGHT_RANGE)), "größte Sichtweite")
	assert_true(_help().contains("ab ca. %d m" % int(VisionConfig.DETECTION_RANGE[Stance.Id.STAND])), "stehend")
	assert_true(_help().contains("Hockende %d m" % int(VisionConfig.DETECTION_RANGE[Stance.Id.CROUCH])), "hockend")
	assert_true(_help().contains("Liegende %d m" % int(VisionConfig.DETECTION_RANGE[Stance.Id.PRONE])), "liegend")


func test_help_names_rifle_reach_on_the_move() -> void:
	var reach := Weapons.get_weapon(&"kar98k").moving_range
	assert_true(_help().contains("ca. 100 m"), "Text nennt ca. 100 m")
	assert_between(reach, 90.0, 110.0, "Gewehr in Bewegung %.0f m passt zu ca. 100 m" % reach)


func test_help_names_grenade_range() -> void:
	var longest := 0.0
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		longest = maxf(longest, Grenades.for_faction(faction).max_throw_range)
	assert_true(_help().contains("bis %d m" % int(longest)), "größte Wurfweite %d m" % int(longest))


func test_help_lists_the_player_keys() -> void:
	# Taste aus InputSetup -> so steht sie im Hilfetext.
	var keys := {&"toggle_help": "F1", &"toggle_fog_of_war": "F8", &"select_squad_1": "1 bis 6",
		&"stance_stand": "V / C / X", &"hold_fire": "H:", &"cancel_order": "Esc", &"rejoin_squad": "R:"}
	for action: StringName in keys:
		assert_true(InputMap.has_action(action), "Aktion %s" % action)
		assert_true(_help().contains(keys[action]), "Hilfe nennt %s (%s)" % [keys[action], action])
	# Pioniere (seit den Trupptypen): B baut, N räumt.
	for action: StringName in [&"build_fortification", &"clear_obstacles"]:
		assert_true(InputMap.has_action(action), "Aktion %s" % action)
	assert_true(_help().contains("B = Feldstellung bauen"), "Hilfe nennt B")
	assert_true(_help().contains("N = Bäume/Zäune räumen"), "Hilfe nennt N")


## Zahl im deutschen Format (0,5 statt 0.5).
static func _de(value: float) -> String:
	return str(value).replace(".", ",")

