extends "res://tests/framework/test_case.gd"
## Unit-Tests für GameEventSoundMapper (Observer auf GameEvents).
##
## Spezifikation: HANDOFF.md, Abschnitt "Verträge" → Audio (Signale von
## GameEvents, order_kind inkl. run/stop/rejoin, enemy_spotted, "Fehlende
## Signale überspringt Audio ohne Fehler") und Doc-Kommentare des Mappers.
##
## Der Mapper bekommt eine Attrappe der Fassade, die jeden Abspielwunsch
## aufzeichnet. Die Signale werden am echten Autoload GameEvents gesendet, damit
## Name, Anzahl und Typ der Argumente dem Vertrag entsprechen.

const FENCE_SCENE: String = "res://scenes/environment/fence.tscn"
const TREE_SCENE: String = "res://scenes/environment/tree.tscn"
const CONTRACT_SIGNALS: Array[StringName] = [&"shot_fired", &"bullet_path", &"bullet_impact", &"soldier_hit",
	&"soldier_died", &"soldier_suppressed", &"order_issued", &"tree_or_fence_fallen"]


## Attrappe der Fassade: zeichnet auf, statt zu spielen.
class SpyService extends AudioFacade:
	## Aufgezeichnete Wünsche: {kind, id, far, position}.
	var calls: Array[Dictionary] = []
	## Position des Ohrs.
	var ear: Vector3 = Vector3.ZERO

	func play_at(id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append({"kind": "at", "id": id, "position": position})

	func play_layered(near_id: StringName, far_id: StringName, position: Vector3) -> void:
		calls.append({"kind": "layered", "id": near_id, "far": far_id, "position": position})

	func play_ui(id: StringName) -> void:
		calls.append({"kind": "ui", "id": id})

	func has_sound(id: StringName) -> bool:
		return AudioService.has_sound(id)

	func get_listener_position() -> Vector3:
		return ear


var spy: SpyService
var mapper: GameEventSoundMapper
var _nodes: Array[Node] = []


func before_each() -> void:
	seed(20261219)
	spy = SpyService.new()
	mapper = GameEventSoundMapper.new(spy)
	mapper.bind(GameEvents)
	_nodes.clear()


func after_each() -> void:
	_unbind(GameEvents)
	mapper = null
	if is_instance_valid(spy):
		spy.free()
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	randomize()


## Trennt alle Verbindungen von [param events] zu Mappern dieser Suite.
func _unbind(events: Object) -> void:
	for info in events.get_signal_list():
		for connection in events.get_signal_connection_list(info["name"]):
			var callable: Callable = connection["callable"]
			if callable.get_object() is GameEventSoundMapper and callable.get_object() != _real_mapper():
				events.disconnect(info["name"], callable)


func _real_mapper() -> GameEventSoundMapper:
	return AudioService._mapper


func _soldier(faction: Faction.Id) -> Soldier:
	var soldier := Soldier.new()
	soldier.configure(faction, SoldierRole.Id.RIFLEMAN, Weapons.get_weapon(&"kar98k" if faction == Faction.Id.GERMAN else &"mosin"), null)
	_nodes.append(soldier)
	return soldier


func _destructible(scene_path: String, position: Vector3) -> Destructible:
	var object := (load(scene_path) as PackedScene).instantiate() as Destructible
	add_child(object)
	object.global_position = position
	_nodes.append(object)
	return object


## Ein Objekt mit nur den genannten Signalen (ältere oder unvollständige Spiellogik).
func _fake_bus(signals: Array[StringName]) -> Node:
	var bus := Node.new()
	for signal_name in signals:
		bus.add_user_signal(signal_name)
	_nodes.append(bus)
	return bus


func _ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for c in spy.calls:
		result.append(c["id"])
	return result


# ================================================================ Anmelden

func test_bind_reports_all_contract_signals() -> void:
	_unbind(GameEvents)
	var connected := GameEventSoundMapper.new(spy).bind(GameEvents)
	for signal_name in CONTRACT_SIGNALS:
		assert_true(GameEvents.has_signal(signal_name), "GameEvents bietet '%s' an" % signal_name)
		assert_has(connected, String(signal_name), "Mapper meldet sich an '%s' an" % signal_name)


func test_real_audio_service_listens_to_all_contract_signals() -> void:
	for signal_name in CONTRACT_SIGNALS:
		var found := false
		for connection in GameEvents.get_signal_connection_list(signal_name):
			if (connection["callable"] as Callable).get_object() == _real_mapper():
				found = true
		assert_true(found, "Autoload AudioService hört auf GameEvents.%s" % signal_name)


func test_missing_signals_are_skipped_without_error() -> void:
	var bus := _fake_bus([&"shot_fired", &"order_issued"])
	var other := SpyService.new()
	_nodes.append(other)
	var partial := GameEventSoundMapper.new(other)
	var connected := partial.bind(bus)
	assert_eq(connected.size(), 2, "nur die vorhandenen Signale verbunden")
	assert_has(connected, "shot_fired", "shot_fired verbunden")
	assert_has(connected, "order_issued", "order_issued verbunden")
	bus.emit_signal(&"shot_fired", &"mp40", Vector3(1, 2, 3), Vector3.FORWARD, Faction.Id.GERMAN)
	bus.emit_signal(&"order_issued", &"move", Faction.Id.SOVIET, Vector3(4, 0, 5))
	assert_eq(other.calls.size(), 2, "vorhandene Signale wirken trotz fehlender anderer")
	if other.calls.size() == 2:
		assert_eq(other.calls[0]["id"], &"weapons/mp40/near", "Schuss über den unvollständigen Bus")
		assert_eq(other.calls[1]["id"], &"voices/ru/move", "Befehl über den unvollständigen Bus")


func test_bus_without_any_signal() -> void:
	var bus := _fake_bus([])
	var other := SpyService.new()
	_nodes.append(other)
	var connected := GameEventSoundMapper.new(other).bind(bus)
	assert_eq(connected.size(), 0, "nichts verbunden, kein Fehler (Dienst läuft auch ohne Spiellogik)")


func test_language_of_faction() -> void:
	assert_eq(GameEventSoundMapper.language_of(Faction.Id.GERMAN), "de", "deutsch")
	assert_eq(GameEventSoundMapper.language_of(Faction.Id.SOVIET), "ru", "sowjetisch")


# ================================================================ Schüsse

func test_shot_fired_plays_near_and_far_layer_of_each_weapon() -> void:
	for weapon: StringName in [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]:
		spy.calls.clear()
		var muzzle := Vector3(10, 1.4, -20)
		GameEvents.shot_fired.emit(weapon, muzzle, Vector3.FORWARD, Faction.Id.GERMAN)
		assert_eq(spy.calls.size(), 1, "ein Abspielwunsch je Schuss (%s)" % weapon)
		if spy.calls.size() != 1:
			continue
		var c := spy.calls[0]
		assert_eq(c["kind"], "layered", "%s: nahe und ferne Schicht" % weapon)
		assert_eq(c["id"], StringName("weapons/%s/near" % weapon), "%s: nahe Schicht" % weapon)
		assert_eq(c["far"], StringName("weapons/%s/far" % weapon), "%s: ferne Schicht" % weapon)
		assert_eq(c["position"], muzzle, "%s: an der Mündung" % weapon)
		assert_true(AudioService.has_sound(c["id"]), "%s: Klang der nahen Schicht existiert" % weapon)
		assert_true(AudioService.has_sound(c["far"]), "%s: Klang der fernen Schicht existiert" % weapon)


func test_shot_sound_does_not_depend_on_faction() -> void:
	GameEvents.shot_fired.emit(&"kar98k", Vector3.ZERO, Vector3.FORWARD, Faction.Id.GERMAN)
	GameEvents.shot_fired.emit(&"kar98k", Vector3.ZERO, Vector3.FORWARD, Faction.Id.SOVIET)
	assert_eq(spy.calls.size(), 2, "zwei Schüsse")
	if spy.calls.size() == 2:
		assert_eq(spy.calls[0]["id"], spy.calls[1]["id"], "eine erbeutete Waffe klingt gleich")


func test_unknown_weapon_does_not_crash() -> void:
	GameEvents.shot_fired.emit(&"stg44", Vector3.ZERO, Vector3.FORWARD, Faction.Id.GERMAN)
	assert_eq(spy.calls.size(), 1, "Wunsch wird an die Fassade gegeben (die unbekannte Kennungen ignoriert)")
	if spy.calls.size() == 1:
		assert_eq(spy.calls[0]["id"], &"weapons/stg44/near", "Kennung aus der Waffen-ID")


# ================================================================ Vorbeiflug

func test_bullet_passing_close_plays_flyby_at_closest_point() -> void:
	spy.ear = Vector3(0, 1, 0)
	GameEvents.bullet_path.emit(Vector3(-100, 1, 5), Vector3(100, 1, 5), &"kar98k", false)
	assert_eq(spy.calls.size(), 1, "Vorbeiflug in 5 m Abstand ist zu hören")
	if spy.calls.size() == 1:
		assert_eq(spy.calls[0]["id"], GameEventSoundMapper.FLYBY_ID, "Zischen")
		assert_almost(spy.calls[0]["position"], Vector3(0, 1, 5), 0.01, "am Punkt der Bahn, der dem Ohr am nächsten liegt")
		assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Klang 'flyby' existiert")


func test_bullet_passing_far_away_is_silent() -> void:
	spy.ear = Vector3.ZERO
	GameEvents.bullet_path.emit(Vector3(-100, 0, 40), Vector3(100, 0, 40), &"kar98k", false)
	assert_eq(spy.calls.size(), 0, "Vorbeiflug in 40 m Abstand ist nicht zu hören")


func test_flyby_radius_boundary() -> void:
	spy.ear = Vector3.ZERO
	var inside := GameEventSoundMapper.FLYBY_RADIUS - 0.5
	var outside := GameEventSoundMapper.FLYBY_RADIUS + 0.5
	GameEvents.bullet_path.emit(Vector3(-100, 0, inside), Vector3(100, 0, inside), &"mp40", false)
	assert_eq(spy.calls.size(), 1, "knapp innerhalb des Radius: zu hören")
	GameEvents.bullet_path.emit(Vector3(-100, 0, outside), Vector3(100, 0, outside), &"mp40", false)
	assert_eq(spy.calls.size(), 1, "knapp außerhalb des Radius: nicht zu hören")


func test_no_flyby_when_shot_is_fired_next_to_the_ear() -> void:
	spy.ear = Vector3.ZERO
	GameEvents.bullet_path.emit(Vector3(3, 0, 0), Vector3(3, 0, -300), &"kar98k", true)
	assert_eq(spy.calls.size(), 0, "Mündung näher als FLYBY_MIN_FROM_MUZZLE: man hört den Schuss, nicht den Vorbeiflug")


func test_no_flyby_for_bullet_flying_away_from_distant_ear() -> void:
	spy.ear = Vector3(0, 0, 200)
	GameEvents.bullet_path.emit(Vector3(0, 0, 0), Vector3(0, 0, -300), &"kar98k", false)
	assert_eq(spy.calls.size(), 0, "Kugel fliegt vom 200 m entfernten Ohr weg")


func test_flyby_for_bullet_ending_near_ear() -> void:
	spy.ear = Vector3(2, 0, 0)
	GameEvents.bullet_path.emit(Vector3(0, 0, -200), Vector3(0, 0, -3), &"mosin", false)
	assert_eq(spy.calls.size(), 1, "Kugel schlägt 3 m vor dem Ohr ein: Zischen")
	if spy.calls.size() == 1:
		assert_almost(spy.calls[0]["position"], Vector3(0, 0, -3), 0.01, "am Ende der Bahn")


# ================================================================ Einschläge

func test_bullet_impact_plays_sound_of_each_surface() -> void:
	for surface: StringName in [&"ground", &"earth", &"wood", &"stone", &"metal", &"water", &"flesh"]:
		spy.calls.clear()
		var position := Vector3(5, 0.2, -7)
		GameEvents.bullet_impact.emit(position, surface)
		assert_eq(spy.calls.size(), 1, "ein Klang je Einschlag (%s)" % surface)
		if spy.calls.size() != 1:
			continue
		assert_eq(spy.calls[0]["kind"], "at", "%s: Klang an einer Position" % surface)
		assert_eq(spy.calls[0]["id"], StringName("impacts/%s" % surface), "%s: eigener Klang der Oberfläche" % surface)
		assert_eq(spy.calls[0]["position"], position, "%s: am Einschlagpunkt" % surface)
		assert_true(AudioService.has_sound(spy.calls[0]["id"]), "%s: Klang existiert" % surface)


func test_surface_constants_of_game_logic_have_sounds() -> void:
	for surface: StringName in [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.FLESH]:
		spy.calls.clear()
		GameEvents.bullet_impact.emit(Vector3.ZERO, surface)
		assert_eq(_ids(), [StringName("impacts/%s" % surface)] as Array[StringName], "Oberfläche '%s' der Spiellogik" % surface)


func test_unknown_surface_falls_back_to_ground() -> void:
	for surface: StringName in [&"glass", &"", &"Wood"]:
		spy.calls.clear()
		GameEvents.bullet_impact.emit(Vector3(1, 0, 1), surface)
		assert_eq(_ids(), [&"impacts/ground"] as Array[StringName], "unbekannte Oberfläche '%s' klingt wie Erdboden" % surface)


# ================================================================ Stimmen nach Partei

func test_soldier_hit_cries_in_own_language() -> void:
	GameEvents.soldier_hit.emit(_soldier(Faction.Id.GERMAN), Vector3(1, 0, 2))
	GameEvents.soldier_hit.emit(_soldier(Faction.Id.SOVIET), Vector3(3, 0, 4))
	assert_eq(_ids(), [&"voices/de/hit", &"voices/ru/hit"] as Array[StringName], "Schmerzensruf nach Partei getrennt")
	if spy.calls.size() == 2:
		assert_eq(spy.calls[0]["position"], Vector3(1, 0, 2), "am deutschen Soldaten")
		assert_eq(spy.calls[1]["position"], Vector3(3, 0, 4), "am sowjetischen Soldaten")
		for c in spy.calls:
			assert_true(AudioService.has_sound(c["id"]), "Klang '%s' existiert" % c["id"])


func test_soldier_suppressed_calls_in_own_language() -> void:
	GameEvents.soldier_suppressed.emit(_soldier(Faction.Id.GERMAN), Vector3(1, 0, 2))
	GameEvents.soldier_suppressed.emit(_soldier(Faction.Id.SOVIET), Vector3(3, 0, 4))
	assert_eq(_ids(), [&"voices/de/suppressed", &"voices/ru/suppressed"] as Array[StringName], "Ruf nach Partei getrennt")
	for c in spy.calls:
		assert_true(AudioService.has_sound(c["id"]), "Klang '%s' existiert" % c["id"])
	if spy.calls.size() == 2:
		assert_eq(spy.calls[1]["position"], Vector3(3, 0, 4), "am Soldaten")


func test_soldier_died_cries_with_configured_chance() -> void:
	var german := _soldier(Faction.Id.GERMAN)
	var soviet := _soldier(Faction.Id.SOVIET)
	var n := 400
	for i in n:
		GameEvents.soldier_died.emit(german, Vector3(i, 0, 0))
	var german_cries := spy.calls.size()
	for c in spy.calls:
		assert_eq(c["id"], &"voices/de/death", "deutscher Todesschrei")
	spy.calls.clear()
	for i in n:
		GameEvents.soldier_died.emit(soviet, Vector3(i, 0, 0))
	var soviet_cries := spy.calls.size()
	for c in spy.calls:
		assert_eq(c["id"], &"voices/ru/death", "sowjetischer Todesschrei")
	assert_almost(GameEventSoundMapper.DEATH_CRY_CHANCE, 0.6, 0.0001, "60 % schreien")
	# Erwartung 240 von 400, Streuung etwa 10: Grenzen bei rund ±4 Streuungen.
	assert_between(float(german_cries), 200.0, 280.0, "Anteil deutscher Todesschreie von %d" % n)
	assert_between(float(soviet_cries), 200.0, 280.0, "Anteil sowjetischer Todesschreie von %d" % n)
	assert_true(AudioService.has_sound(&"voices/de/death") and AudioService.has_sound(&"voices/ru/death"), "Todesschreie existieren")


func test_soldier_died_never_plays_more_than_one_sound() -> void:
	var german := _soldier(Faction.Id.GERMAN)
	for i in 50:
		spy.calls.clear()
		GameEvents.soldier_died.emit(german, Vector3(9, 0, 9))
		assert_true(spy.calls.size() <= 1, "höchstens ein Schrei je Tod")
		if spy.calls.size() == 1:
			assert_eq(spy.calls[0]["position"], Vector3(9, 0, 9), "am Ort des Todes")


# ================================================================ Befehle

func test_order_issued_agreed_kinds_in_both_languages() -> void:
	for kind: StringName in [&"move", &"stance", &"attack", &"hold_fire", &"fire_at_will", &"retreat"]:
		for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
			spy.calls.clear()
			var position := Vector3(-3, 0, 60)
			GameEvents.order_issued.emit(kind, faction, position)
			var lang := "de" if faction == Faction.Id.GERMAN else "ru"
			assert_eq(_ids(), [StringName("voices/%s/%s" % [lang, kind])] as Array[StringName], "Befehl '%s' (%s)" % [kind, lang])
			if spy.calls.size() == 1:
				assert_eq(spy.calls[0]["position"], position, "Befehl '%s' am Ort des Befehls" % kind)
				assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Klang '%s' existiert" % spy.calls[0]["id"])


func test_order_issued_new_kinds_run_stop_rejoin_are_answered() -> void:
	# HANDOFF (19.12.2026 abends): order_issued kennt zusätzlich run, stop, rejoin.
	for kind: StringName in [&"run", &"stop", &"rejoin"]:
		for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
			spy.calls.clear()
			GameEvents.order_issued.emit(kind, faction, Vector3(1, 0, 1))
			var lang := "de" if faction == Faction.Id.GERMAN else "ru"
			assert_eq(spy.calls.size(), 1, "Befehl '%s' (%s) wird beantwortet" % [kind, lang])
			if spy.calls.size() == 1:
				assert_true(String(spy.calls[0]["id"]).begins_with("voices/%s/" % lang), "Befehl '%s' in der Sprache '%s' (Kennung %s)" % [kind, lang, spy.calls[0]["id"]])
				assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Befehl '%s' (%s): Klang '%s' existiert, der Befehl bleibt nicht stumm" % [kind, lang, spy.calls[0]["id"]])


func test_order_kinds_of_all_commands_are_known() -> void:
	# Die Befehlsarten, die die Spiellogik tatsächlich sendet (UnitCommand.get_order_kind).
	var kinds: Array[StringName] = [
		MoveCommand.new(Vector3.ZERO).get_order_kind(),
		MoveCommand.new(Vector3.ZERO, Vector3.ZERO, true, true).get_order_kind(),
		StopCommand.new().get_order_kind(),
		RejoinCommand.new().get_order_kind(),
	]
	for kind in kinds:
		assert_has([&"move", &"run", &"stop", &"rejoin", &"stance", &"attack", &"hold_fire", &"fire_at_will", &"retreat"], kind,
			"Befehlsart '%s' steht im Vertrag" % kind)


# ================================================================ Bäume und Zäune

func test_fence_falling_plays_fence_break() -> void:
	var fence := _destructible(FENCE_SCENE, Vector3(4, 0, 9))
	GameEvents.tree_or_fence_fallen.emit(fence)
	assert_eq(_ids(), [&"world/fence_break"] as Array[StringName], "Zaun bricht")
	if spy.calls.size() == 1:
		assert_almost(spy.calls[0]["position"], Vector3(4, 0, 9), 0.001, "am Zaun")
		assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Klang existiert")


func test_tree_falling_plays_tree_fall() -> void:
	var tree := _destructible(TREE_SCENE, Vector3(-40, 0, 12))
	GameEvents.tree_or_fence_fallen.emit(tree)
	assert_eq(_ids(), [&"world/tree_fall"] as Array[StringName], "Baum fällt")
	if spy.calls.size() == 1:
		assert_almost(spy.calls[0]["position"], Vector3(-40, 0, 12), 0.001, "am Baum")
		assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Klang existiert")


func test_knock_down_of_real_fence_triggers_sound_once() -> void:
	var fence := _destructible(FENCE_SCENE, Vector3(1, 0, 1))
	fence.knock_down(Vector3.FORWARD)
	fence.knock_down(Vector3.FORWARD)
	assert_eq(_ids(), [&"world/fence_break"] as Array[StringName], "genau ein Klang beim Umwerfen, auch bei doppeltem Aufruf")


# ================================================================ Sichtung

func test_enemy_spotted_triggers_a_call_in_the_spotters_language() -> void:
	# HANDOFF: "Neues Signal für Audio: GameEvents.enemy_spotted(spotter_squad, enemy,
	# position) bei neuer Sichtung (z. B. Zuruf 'Feind gesichtet'); Partei über
	# spotter_squad.get_faction()."
	assert_true(GameEvents.has_signal(&"enemy_spotted"), "GameEvents bietet enemy_spotted an")
	var connected := false
	for connection in GameEvents.get_signal_connection_list(&"enemy_spotted"):
		if (connection["callable"] as Callable).get_object() == mapper:
			connected = true
	assert_true(connected, "Mapper meldet sich an enemy_spotted an")
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		spy.calls.clear()
		var squad := Squad.new()
		squad.configure("Späher", faction, false, Vector3.FORWARD)
		_nodes.append(squad)
		GameEvents.enemy_spotted.emit(squad, _soldier(Faction.opponent_of(faction)), Vector3(0, 0, -50))
		var lang := "de" if faction == Faction.Id.GERMAN else "ru"
		assert_eq(spy.calls.size(), 1, "Sichtung löst einen Zuruf aus (%s)" % lang)
		if spy.calls.size() == 1:
			assert_true(String(spy.calls[0]["id"]).begins_with("voices/%s/" % lang), "Zuruf in der Sprache des sichtenden Trupps (%s)" % lang)
			assert_true(AudioService.has_sound(spy.calls[0]["id"]), "Klang '%s' existiert" % spy.calls[0]["id"])


# ================================================================ Aufräumen

func test_freed_mapper_no_longer_reacts() -> void:
	_unbind(GameEvents)
	mapper = null
	GameEvents.bullet_impact.emit(Vector3.ZERO, &"wood")
	assert_eq(spy.calls.size(), 0, "nach dem Abmelden kommt nichts mehr an")
