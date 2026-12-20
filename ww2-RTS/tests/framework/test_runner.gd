extends Node
## Test-Runner: findet alle Suiten [code]test_*.gd[/code] unter [code]res://tests/[/code]
## (unit, integration, system), führt jeden Testfall aus und gibt eine Übersicht aus.
##
## Start headless (empfohlen, Ergebnis als Rückgabewert 0 = alles grün):[br]
## [code]godot --headless --fixed-fps 60 --path . res://tests/run_tests.tscn -- [Optionen][/code][br]
## Oder im Editor: Szene [code]tests/run_tests.tscn[/code] öffnen und F6.[br][br]
## Optionen (nach [code]--[/code]):[br]
## [code]--level=unit,integration[/code] nur diese Ebenen,[br]
## [code]--filter=text[/code] nur Suiten/Tests, deren Name den Text enthält,[br]
## [code]--report=pfad.xml[/code] JUnit-Bericht schreiben (Standard: user://qa_report.xml),[br]
## [code]--verbose[/code] auch bestandene Tests einzeln anzeigen.

const LEVELS: PackedStringArray = ["unit", "integration", "system"]
const ErrorLogger := preload("res://tests/framework/qa_error_logger.gd")

var _logger: ErrorLogger
var _levels: PackedStringArray = LEVELS
var _filter: String = ""
var _report_path: String = "user://qa_report.xml"
var _verbose: bool = false
var _results: Array[Dictionary] = []


func _ready() -> void:
	_parse_args()
	_logger = ErrorLogger.new()
	OS.add_logger(_logger)
	_run.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			_levels = arg.trim_prefix("--level=").split(",")
		elif arg.begins_with("--filter="):
			_filter = arg.trim_prefix("--filter=")
		elif arg.begins_with("--report="):
			_report_path = arg.trim_prefix("--report=")
		elif arg == "--verbose":
			_verbose = true


func _run() -> void:
	var started := Time.get_ticks_msec()
	print("\n=== WW2-RTS Testlauf (Godot %s) ===" % Engine.get_version_info()["string"])
	for level in _levels:
		for path in _find_suites("res://tests/" + level):
			await _run_suite(level, path)
	_logger.take_errors()
	_print_summary(Time.get_ticks_msec() - started)
	_write_junit()
	OS.remove_logger(_logger)
	var failed := _results.filter(func(r: Dictionary) -> bool: return r["status"] in ["FAIL", "ERROR", "TIMEOUT"]).size()
	get_tree().quit(1 if failed > 0 else 0)


func _find_suites(dir_path: String) -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return result
	for sub in dir.get_directories():
		result.append_array(_find_suites(dir_path.path_join(sub)))
	for file in dir.get_files():
		if file.begins_with("test_") and file.ends_with(".gd"):
			result.append(dir_path.path_join(file))
	result.sort()
	return result


func _run_suite(level: String, path: String) -> void:
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		_add_result(level, path.get_file(), "(Laden)", "ERROR", ["Suite lässt sich nicht laden/kompilieren"], 0.0)
		print("ERROR  %s lässt sich nicht laden" % path)
		return
	var tests := PackedStringArray()
	for method in script.get_script_method_list():
		var name: String = method["name"]
		if name.begins_with("test_") and not tests.has(name):
			if _filter.is_empty() or path.get_file().contains(_filter) or name.contains(_filter):
				tests.append(name)
	if tests.is_empty():
		return
	var suite: Node = script.new()
	suite.name = path.get_file().get_basename()
	add_child(suite)
	print("\n-- %s/%s (%d Tests)" % [level, path.get_file(), tests.size()])
	_logger.take_errors()
	await _call_with_timeout(suite, &"before_all", suite.get_timeout_seconds() * 4.0)
	var setup_errors := _logger.take_errors()
	if not setup_errors.is_empty():
		print("   WARNUNG: Fehler in before_all: ", setup_errors)
	for test_name in tests:
		await _run_test(level, suite, path.get_file(), test_name)
	await _call_with_timeout(suite, &"after_all", suite.get_timeout_seconds())
	_logger.take_errors()
	suite.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _run_test(level: String, suite: Node, suite_file: String, test_name: String) -> void:
	var t0 := Time.get_ticks_usec()
	suite._begin_test(test_name)
	_reset_static_state()
	_logger.take_errors()
	await _call_with_timeout(suite, &"before_each", suite.get_timeout_seconds())
	var finished: bool = await _call_with_timeout(suite, StringName(test_name), suite.get_timeout_seconds())
	await _call_with_timeout(suite, &"after_each", suite.get_timeout_seconds())
	suite._disconnect_watchers()
	var errors := _logger.take_errors()
	var failures: PackedStringArray = suite._failures.duplicate()
	var status := "PASS"
	if not finished:
		status = "TIMEOUT"
		failures.append("Test nicht in %.0f s beendet (hängt oder brach nach einem await mit Fehler ab)" % suite.get_timeout_seconds())
	if suite._allowed_errors >= 0 and errors.size() > suite._allowed_errors:
		if status == "PASS":
			status = "ERROR"
		var seen := {}
		for e in errors:
			seen[e] = seen.get(e, 0) + 1
		for e: String in seen:
			failures.append("Laufzeitfehler%s: %s" % ["" if seen[e] == 1 else " (%d×)" % seen[e], e])
	if status == "PASS" and not failures.is_empty():
		status = "FAIL"
	if status == "PASS" and not String(suite._skip_reason).is_empty():
		status = "SKIP"
		failures.append(suite._skip_reason)
	var seconds := (Time.get_ticks_usec() - t0) / 1_000_000.0
	_add_result(level, suite_file, test_name, status, failures, seconds)
	if status != "PASS" or _verbose:
		print("   %-7s %s" % [status, test_name])
		for f in failures:
			print("           - ", f)


## Ruft eine (evtl. asynchrone) Methode auf und wartet höchstens [param timeout] Sekunden.
## Liefert true, wenn sie fertig wurde.
func _call_with_timeout(target: Object, method: StringName, timeout: float) -> bool:
	var state := {"done": false}
	var runner := func() -> void:
		await target.call(method)
		state["done"] = true
	runner.call()
	var frames := int(timeout * Engine.physics_ticks_per_second)
	var waited := 0
	while not state["done"] and waited < frames:
		await get_tree().physics_frame
		waited += 1
	return state["done"]


func _add_result(level: String, suite: String, test: String, status: String, messages: PackedStringArray, seconds: float) -> void:
	_results.append({"level": level, "suite": suite, "test": test, "status": status, "messages": messages, "time": seconds})


func _print_summary(ms: int) -> void:
	var counts := {"PASS": 0, "FAIL": 0, "ERROR": 0, "TIMEOUT": 0, "SKIP": 0}
	for r in _results:
		counts[r["status"]] += 1
	print("\n=== Ergebnis: %d Tests, %d bestanden, %d fehlgeschlagen, %d Laufzeitfehler, %d Zeitüberschreitung, %d übersprungen (%.1f s) ===" % [
		_results.size(), counts["PASS"], counts["FAIL"], counts["ERROR"], counts["TIMEOUT"], counts["SKIP"], ms / 1000.0])
	for r in _results:
		if r["status"] in ["FAIL", "ERROR", "TIMEOUT"]:
			print("  %s  %s/%s::%s" % [r["status"], r["level"], r["suite"], r["test"]])


func _write_junit() -> void:
	var file := FileAccess.open(_report_path, FileAccess.WRITE)
	if file == null:
		push_warning("JUnit-Bericht konnte nicht geschrieben werden: %s" % _report_path)
		return
	file.store_line('<?xml version="1.0" encoding="UTF-8"?>')
	file.store_line('<testsuites name="WW2-RTS">')
	var by_suite := {}
	for r in _results:
		var key := "%s.%s" % [r["level"], r["suite"]]
		if not by_suite.has(key):
			by_suite[key] = []
		by_suite[key].append(r)
	for key: String in by_suite:
		var list: Array = by_suite[key]
		var fails := list.filter(func(r: Dictionary) -> bool: return r["status"] == "FAIL").size()
		var errors := list.filter(func(r: Dictionary) -> bool: return r["status"] in ["ERROR", "TIMEOUT"]).size()
		file.store_line('  <testsuite name="%s" tests="%d" failures="%d" errors="%d">' % [key.xml_escape(), list.size(), fails, errors])
		for r: Dictionary in list:
			file.store_line('    <testcase classname="%s" name="%s" time="%.3f">' % [key.xml_escape(), String(r["test"]).xml_escape(), r["time"]])
			var text := "\n".join(r["messages"]).xml_escape()
			match r["status"]:
				"FAIL":
					file.store_line('      <failure message="fehlgeschlagen">%s</failure>' % text)
				"ERROR", "TIMEOUT":
					file.store_line('      <error message="%s">%s</error>' % [r["status"], text])
				"SKIP":
					file.store_line('      <skipped message="%s"/>' % text)
			file.store_line('    </testcase>')
		file.store_line('  </testsuite>')
	file.store_line('</testsuites>')
	print("JUnit-Bericht: ", ProjectSettings.globalize_path(_report_path))


## Testisolation: statische Zustände des Spiels zurücksetzen, die sonst Knoten
## aus der Sandbox des vorigen Tests festhalten. Der Fehler selbst (freigegebene
## Decals in PixelFX._decals) ist in integration/test_pixel_fx.gd eigens geprüft.
func _reset_static_state() -> void:
	PixelFX._decals.clear()
	SoldierModel._gibs.clear()
