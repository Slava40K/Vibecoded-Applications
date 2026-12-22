extends Node
## Messlauf für die Leistung: lädt die echte Karte, stellt eine feste Lage auf
## und misst über eine feste Spielzeit, wie lange jedes Bild rechnet.
##
## Start (ohne Fenster, misst nur die Rechenzeit von Skripten, Physik und
## Wegfindung; gezeichnet wird nichts):[br]
## [code]godot --headless --fixed-fps 60 --path . res://tests/perf/perf_bench.tscn -- --scenario=battle[/code][br]
## Mit Fenster (zusätzlich Draw-Calls, Dreiecke und Grafikspeicher):[br]
## [code]godot --fixed-fps 60 --path . res://tests/perf/perf_bench.tscn -- --scenario=battle[/code][br][br]
## Optionen (nach [code]--[/code]):[br]
## [code]--scenario=idle|battle|aftermath|march|standoff|felling[/code] Lage (Vorgabe [code]battle[/code]),[br]
## [code]--seconds=60[/code] gemessene Spielzeit,[br]
## [code]--warmup=5[/code] Spielzeit vor der Messung,[br]
## [code]--out=pfad.json[/code] Ergebnis als JSON (sonst nur in der Ausgabe),[br]
## [code]--label=text[/code] Name des Laufs im Ergebnis.[br][br]
## Mit [code]--fixed-fps 60[/code] rechnet jedes Bild genau einen Physikschritt,
## ohne Fenster wartet Godot zwischen den Bildern nicht. Die Dauer eines Bilds
## ist dann die reine Rechenzeit und unabhängig vom Bildschirm.
##
## Lagen:[br]
## - [code]idle[/code]: Rundenbeginn, je Seite ein Schützentrupp und die
##   Besatzungen der Feldquartiere (36 Soldaten). Grundlast von Karte und HUD.[br]
## - [code]battle[/code]: je Seite die Höchstzahl von 6 Trupps und 2 Panzer,
##   beiderseits der Dorfkreuzung aufgestellt, die KI greift an, die Trupps
##   des Spielers rücken ins Dorf vor (104 Soldaten, 4 Panzer).[br]
## - [code]aftermath[/code]: wie [code]battle[/code], aber gemessen wird erst
##   nach [constant AFTERMATH_DELAY] Sekunden Gefecht (viele Gefallene und
##   Einschläge liegen schon).[br]
## - [code]march[/code]: dieselben Einheiten, aber ohne KI und mit "Feuer
##   halten"; beide Seiten marschieren aneinander vorbei. Kein Würfeln, also
##   kaum Streuung: misst Bewegung, Wegfindung, Ausweichen und Animation.[br]
## - [code]standoff[/code]: dieselben Einheiten stehen ohne KI mit "Feuer
##   halten" in ihren Linien. Misst die Grundlast stehender Soldaten.[br]
## - [code]felling[/code]: wie [code]standoff[/code], dazu fällt alle
##   [constant FELL_INTERVAL] Sekunden ein Baum oder Zaun nahe der
##   Dorfkreuzung um. Misst die Ruckler beim Neuberechnen der Wegfindung
##   (längstes Bild, Bilder über 33 ms).
##
## Die Würfel des Spiels sind nicht festgelegt, deshalb schwanken die Läufe.
## Vergleiche brauchen mehrere Läufe je Stand (siehe [code]tests/perf/README.md[/code]).

## Karte, auf der gemessen wird.
const MAP_PATH: String = "res://scenes/maps/test_map.tscn"
## Trupptypen, die jede Seite in der Lage [code]battle[/code] zusätzlich zum
## Starttrupp bekommt (zusammen die Höchstzahl von 6 Trupps).
const EXTRA_SQUADS: Array[StringName] = [&"rifle", &"assault", &"mg", &"elite", &"pioneer"]
## Abstand (m) der Aufstellungslinien von der Dorfkreuzung nach Norden und Süden.
const LINE_DISTANCE: float = 90.0
## Seitlicher Abstand (m) zwischen zwei Trupps einer Linie.
const SQUAD_SPACING: float = 40.0
## Sekunden Gefecht vor der Messung in der Lage [code]aftermath[/code].
const AFTERMATH_DELAY: float = 120.0
## Lagen ohne Gefecht: keine KI, alle halten das Feuer.
const QUIET_SCENARIOS: Array[String] = ["march", "standoff", "felling"]
## Sekunden zwischen zwei umstürzenden Bäumen oder Zäunen in der Lage [code]felling[/code].
const FELL_INTERVAL: float = 1.5
## Bilder, die länger rechnen (ms), zählen als Ruckler (weniger als 30 Bilder je Sekunde).
const HITCH_MS: float = 33.4
## Länge (m) des Marschs in der Lage [code]march[/code].
const MARCH_DISTANCE: float = 240.0
## Höchste Wartezeit (Bilder) auf die Wegfindung.
const NAV_TIMEOUT_FRAMES: int = 60 * 180

## Gewählte Lage.
var _scenario: String = "battle"
## Gemessene Spielzeit in Sekunden.
var _seconds: float = 60.0
## Spielzeit vor der Messung in Sekunden.
var _warmup: float = 5.0
## Pfad der Ergebnisdatei oder leer.
var _out_path: String = ""
## Name des Laufs im Ergebnis.
var _label: String = ""

## Die geladene Karte.
var _map: Node
## Dauer jedes gemessenen Bilds in Millisekunden.
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
## Summe der Zeit (ms) vom Beginn des Physikschritts bis zum Beginn des
## Bildschritts: Skripte in [code]_physics_process[/code], Physik, Wegfindung.
var _sum_physics_ms: float = 0.0
## Summe der Zeit (ms) vom Beginn des Bildschritts bis zum nächsten
## Physikschritt: Skripte in [code]_process[/code], Animation, Zeichnen.
var _sum_process_ms: float = 0.0
## Zeitpunkt (µs), an dem der laufende Physikschritt begann.
var _physics_started_usec: int = 0
## Höchstwerte der Zähler während der Messung: Name -> Wert.
var _peaks: Dictionary = {}
## Summen der Zähler während der Messung: Name -> Wert (für Mittelwerte).
var _sums: Dictionary = {}
## Zahl der Abtastungen der Zähler.
var _samples: int = 0
## Ereignisse während der Messung: Name -> Anzahl. Zeigt, ob zwei Läufe
## vergleichbar viel zu tun hatten.
var _events: Dictionary = {"shots": 0, "deaths": 0, "explosions": 0, "impacts": 0}
## [code]true[/code], solange Ereignisse gezählt werden.
var _counting: bool = false

## Zähler von Godot, die während der Messung abgetastet werden: Name -> Monitor.
const MONITORS: Dictionary = {
	"nodes": Performance.OBJECT_NODE_COUNT,
	"objects": Performance.OBJECT_COUNT,
	"orphan_nodes": Performance.OBJECT_ORPHAN_NODE_COUNT,
	"memory_static_mb": Performance.MEMORY_STATIC,
	"physics_active_objects": Performance.PHYSICS_3D_ACTIVE_OBJECTS,
	"physics_collision_pairs": Performance.PHYSICS_3D_COLLISION_PAIRS,
	"draw_calls": Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME,
	"render_objects": Performance.RENDER_TOTAL_OBJECTS_IN_FRAME,
	"primitives": Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME,
	"video_mem_mb": Performance.RENDER_VIDEO_MEM_USED,
}


## Liest die Optionen und startet den Lauf.
func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			_scenario = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--warmup="):
			_warmup = float(arg.trim_prefix("--warmup="))
		elif arg.begins_with("--out="):
			_out_path = arg.trim_prefix("--out=")
		elif arg.begins_with("--label="):
			_label = arg.trim_prefix("--label=")
	_run.call_deferred()


## Ablauf: Karte laden, auf die Wegfindung warten, Lage aufstellen, vorlaufen
## lassen, messen, Ergebnis ausgeben, beenden.
func _run() -> void:
	var result: Dictionary = {"scenario": _scenario, "label": _label,
		"headless": DisplayServer.get_name() == "headless",
		"godot": Engine.get_version_info()["string"]}
	var load_start := Time.get_ticks_usec()
	_map = (load(MAP_PATH) as PackedScene).instantiate()
	if _scenario in QUIET_SCENARIOS:
		(_map.get_node("GameSetup") as GameSetup).enemy_ai_enabled = false
	get_tree().root.add_child(_map)
	get_tree().current_scene = _map
	await get_tree().process_frame
	result["load_ms"] = (Time.get_ticks_usec() - load_start) / 1000.0
	var nav: NavRegion = _map.get_node("Navigation")
	var waited := 0
	while not nav.is_nav_ready and waited < NAV_TIMEOUT_FRAMES:
		await get_tree().physics_frame
		waited += 1
	result["nav_ready_ms"] = (Time.get_ticks_usec() - load_start) / 1000.0
	# GameSetup legt HUD und KI erst nach der Wegfindung an.
	await _wait_seconds(1.0)
	_connect_events()
	if _scenario != "idle":
		_build_battle()
	if _scenario == "aftermath":
		await _wait_seconds(AFTERMATH_DELAY)
	await _wait_seconds(_warmup)
	result["soldiers_start"] = _alive_soldiers()
	await _measure()
	result["soldiers_end"] = _alive_soldiers()
	result.merge(_summary())
	_report(result)
	get_tree().quit(0)


## Wartet [param seconds] Spielzeit (Physikschritte).
func _wait_seconds(seconds: float) -> void:
	var frames := int(round(seconds * Engine.physics_ticks_per_second))
	for i in frames:
		await get_tree().physics_frame


## Zählt die Ereignisse des Spiels mit.
func _connect_events() -> void:
	GameEvents.shot_fired.connect(func(_w: StringName, _p: Vector3, _d: Vector3, _f: int) -> void: _count("shots"))
	GameEvents.soldier_died.connect(func(_s: Soldier, _p: Vector3) -> void: _count("deaths"))
	GameEvents.explosion.connect(func(_p: Vector3, _power: float) -> void: _count("explosions"))
	GameEvents.bullet_impact.connect(func(_p: Vector3, _s: StringName) -> void: _count("impacts"))


## Zählt ein Ereignis, solange gemessen wird.
func _count(event: String) -> void:
	if _counting:
		_events[event] += 1


## Stellt die Lage [code]battle[/code] auf: je Seite fünf weitere Trupps und
## zwei Panzer in Linie beiderseits der Dorfkreuzung. Die Trupps des Spielers
## rücken ins Dorf vor, die der Gegenseite führt die KI.
func _build_battle() -> void:
	var setup: GameSetup = _map.get_node("GameSetup")
	var reinforcements: ReinforcementManager
	for child in setup.get_children():
		if child is ReinforcementManager:
			reinforcements = child
	var player := setup.player_faction
	var enemy := Faction.opponent_of(player)
	for i in EXTRA_SQUADS.size():
		var x := (float(i) - float(EXTRA_SQUADS.size() - 1) * 0.5) * SQUAD_SPACING
		var own := reinforcements.spawn_now(player, EXTRA_SQUADS[i], Vector3(x, 0.0, LINE_DISTANCE), GameSetup.NORTH)
		var other := reinforcements.spawn_now(enemy, EXTRA_SQUADS[i], Vector3(x, 0.0, -LINE_DISTANCE), GameSetup.SOUTH)
		if _scenario == "march":
			own.execute_move(Vector3(x, 0.0, LINE_DISTANCE - MARCH_DISTANCE), GameSetup.NORTH, false)
			other.execute_move(Vector3(x + SQUAD_SPACING * 0.5, 0.0, MARCH_DISTANCE - LINE_DISTANCE), GameSetup.SOUTH, false)
		elif _scenario not in QUIET_SCENARIOS:
			own.execute_move(Vector3(x * 0.6, 0.0, 20.0), GameSetup.NORTH)
	var tanks := TankTypes.all_for(player)
	var enemy_tanks := TankTypes.all_for(enemy)
	for i in 2:
		var x := -70.0 + 140.0 * float(i)
		var own_tank := reinforcements.spawn_tank_now(player, tanks[i % tanks.size()].id,
				Vector3(x, 0.0, LINE_DISTANCE + 25.0), GameSetup.NORTH)
		var other_tank := reinforcements.spawn_tank_now(enemy, enemy_tanks[i % enemy_tanks.size()].id,
				Vector3(x, 0.0, -LINE_DISTANCE - 25.0), GameSetup.SOUTH)
		if _scenario in QUIET_SCENARIOS:
			own_tank.set_hold_fire(true)
			other_tank.set_hold_fire(true)
		else:
			own_tank.order_move(Vector3(x, 0.0, 45.0))
	if _scenario in QUIET_SCENARIOS:
		for squad in SquadRegistry.get_all():
			squad.execute_fire_mode(true)
	# Kamera auf das Dorf, wie ein Spieler, der dem Gefecht zusieht.
	var camera := _map.get_node_or_null("RTSCamera") as Node3D
	if camera:
		camera.position = Vector3(0.0, 0.0, 20.0)


## Zahl der einsatzfähigen Soldaten beider Seiten.
func _alive_soldiers() -> int:
	var count := 0
	for squad in SquadRegistry.get_all():
		count += squad.get_alive_strength()
	return count


## Misst [member _seconds] Spielzeit lang jedes Bild.
func _measure() -> void:
	var frames := int(round(_seconds * Engine.physics_ticks_per_second))
	var fell_every := int(round(FELL_INTERVAL * Engine.physics_ticks_per_second))
	var to_fell := _destructibles_by_distance() if _scenario == "felling" else ([] as Array[Destructible])
	_frame_ms.resize(frames)
	_counting = true
	get_tree().physics_frame.connect(_on_physics_frame)
	await get_tree().process_frame
	var last := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		_frame_ms[i] = (now - last) / 1000.0
		# Seit dem letzten Bildschritt: erst der Rest des Bilds (bis zum
		# Physikschritt), dann der Physikschritt (bis jetzt).
		_sum_process_ms += (_physics_started_usec - last) / 1000.0
		_sum_physics_ms += (now - _physics_started_usec) / 1000.0
		last = now
		if i % 15 == 0:
			_sample_monitors()
		if i % fell_every == 0 and not to_fell.is_empty():
			to_fell.pop_front().knock_down(Vector3.RIGHT)
	_counting = false
	get_tree().physics_frame.disconnect(_on_physics_frame)


## Alle Bäume und Zäune der Karte, die der Dorfkreuzung nächsten zuerst.
func _destructibles_by_distance() -> Array[Destructible]:
	var result: Array[Destructible] = []
	for group: String in ["Trees", "Fences"]:
		for child in _map.get_node("Navigation/" + group).get_children():
			if child is Destructible:
				result.append(child)
	result.sort_custom(func(a: Destructible, b: Destructible) -> bool:
		return a.global_position.length_squared() < b.global_position.length_squared())
	return result


## Merkt sich den Beginn jedes Physikschritts.
func _on_physics_frame() -> void:
	_physics_started_usec = Time.get_ticks_usec()


## Tastet die Zähler von Godot einmal ab.
func _sample_monitors() -> void:
	_samples += 1
	for key: String in MONITORS:
		var value := Performance.get_monitor(MONITORS[key])
		if key.ends_with("_mb"):
			value /= 1048576.0
		_peaks[key] = maxf(_peaks.get(key, 0.0), value)
		_sums[key] = _sums.get(key, 0.0) + value


## Fasst die Messung zusammen (Zeiten in Millisekunden je Bild).
func _summary() -> Dictionary:
	var sorted := Array(_frame_ms)
	sorted.sort()
	var count := sorted.size()
	var total := 0.0
	var hitches := 0
	for value: float in sorted:
		total += value
		hitches += int(value > HITCH_MS)
	var summary: Dictionary = {
		"frames": count,
		"frame_ms_mean": total / count,
		"frame_ms_median": sorted[count / 2],
		"frame_ms_p95": sorted[mini(count - 1, int(count * 0.95))],
		"frame_ms_p99": sorted[mini(count - 1, int(count * 0.99))],
		"frame_ms_max": sorted[count - 1],
		"frames_over_33ms": hitches,
		"physics_step_ms_mean": _sum_physics_ms / count,
		"process_step_ms_mean": _sum_process_ms / count,
		"events": _events,
	}
	for key: String in _peaks:
		summary[key + "_max"] = _peaks[key]
		summary[key + "_mean"] = _sums[key] / maxi(_samples, 1)
	return summary


## Gibt das Ergebnis aus und schreibt es, wenn gewünscht, als JSON.
func _report(result: Dictionary) -> void:
	print("\n=== Messlauf %s %s ===" % [_scenario, _label])
	for key: String in result:
		var value: Variant = result[key]
		print("  %-28s %s" % [key, "%.3f" % value if value is float else str(value)])
	if _out_path != "":
		var file := FileAccess.open(_out_path, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(result, "  "))
			file.close()
