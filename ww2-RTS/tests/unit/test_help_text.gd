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
	var setup := GameSetup.new()
	assert_eq(setup.score_to_win, rules.score_to_win, "GameSetup und Spielregeln nennen dieselbe Punktzahl")
	assert_eq(setup.score_to_win, 1000.0, "GameSetup: 1000 Punkte (21.12.2026 verdoppelt)")
	setup.free()
	rules.free()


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
	var keys := {&"toggle_help": "F1", &"toggle_fog_of_war": "F8", &"select_squad_1": "1 / 2",
		&"stance_stand": "V / C / X", &"hold_fire": "H:", &"cancel_order": "Esc", &"rejoin_squad": "R:"}
	for action: StringName in keys:
		assert_true(InputMap.has_action(action), "Aktion %s" % action)
		assert_true(_help().contains(keys[action]), "Hilfe nennt %s (%s)" % [keys[action], action])
