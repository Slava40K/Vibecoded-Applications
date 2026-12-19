extends Node
## Basisklasse aller Test-Suiten (xUnit-Stil, angelehnt an GUT/GdUnit4).
##
## Eine Suite ist eine Datei [code]test_*.gd[/code], die von dieser Klasse erbt
## ([code]extends "res://tests/framework/test_case.gd"[/code]). Jede Methode, deren
## Name mit [code]test_[/code] beginnt, ist ein Testfall. Testfälle dürfen
## [code]await[/code] benutzen (z. B. [method wait_frames]).[br][br]
## Ablauf je Suite: [method before_all], dann je Test [method before_each] →
## Test → [method after_each], zum Schluss [method after_all].[br][br]
## Zusicherungen sind „weich“: ein Fehlschlag wird notiert, der Test läuft weiter,
## damit ein Lauf möglichst viele Probleme auf einmal zeigt. Jeder Laufzeitfehler
## der Engine während eines Tests zählt ebenfalls als Fehlschlag (siehe
## [method allow_errors] für erwartete Fehler).

## Fehlschläge des laufenden Tests.
var _failures: PackedStringArray = PackedStringArray()
## Anzahl ausgewerteter Zusicherungen des laufenden Tests.
var _assert_count: int = 0
## Grund, falls der laufende Test übersprungen wurde.
var _skip_reason: String = ""
## Anzahl erwarteter Engine-Fehler im laufenden Test (-1 = beliebig viele).
var _allowed_errors: int = 0
## Name des laufenden Tests.
var _current_test: String = ""


# ================================================================ Lebenszyklus (überschreibbar)

## Einmal vor allen Tests der Suite.
func before_all() -> void:
	pass


## Vor jedem Test.
func before_each() -> void:
	pass


## Nach jedem Test (auch nach Fehlschlägen).
func after_each() -> void:
	pass


## Einmal nach allen Tests der Suite.
func after_all() -> void:
	pass


## Maximale Laufzeit eines Tests dieser Suite in Sekunden Spielzeit.
func get_timeout_seconds() -> float:
	return 30.0


# ================================================================ Vom Runner genutzt

## Setzt den Zustand für einen neuen Test zurück.
func _begin_test(test_name: String) -> void:
	_current_test = test_name
	_failures = PackedStringArray()
	_assert_count = 0
	_skip_reason = ""
	_allowed_errors = 0


# ================================================================ Zusicherungen

## Notiert einen Fehlschlag mit Meldung.
func fail(message: String) -> void:
	_failures.append(message)


## Markiert den Test als übersprungen (zählt nicht als Fehlschlag).
func skip(reason: String) -> void:
	_skip_reason = reason


## Erlaubt im laufenden Test [param count] Engine-Fehler (-1 = beliebig viele),
## z. B. wenn ein Test absichtlich eine ungültige Eingabe prüft.
func allow_errors(count: int = -1) -> void:
	_allowed_errors = count


## Zusicherung: Bedingung ist wahr.
func assert_true(condition: bool, message: String = "") -> void:
	_assert_count += 1
	if not condition:
		fail("erwartet wahr: " + message)


## Zusicherung: Bedingung ist falsch.
func assert_false(condition: bool, message: String = "") -> void:
	_assert_count += 1
	if condition:
		fail("erwartet falsch: " + message)


## Zusicherung: [param actual] == [param expected].
func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assert_count += 1
	if not _equal(actual, expected):
		fail("%s: erwartet <%s>, erhalten <%s>" % [message, str(expected), str(actual)])


## Zusicherung: [param actual] != [param unexpected].
func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	_assert_count += 1
	if _equal(actual, unexpected):
		fail("%s: Wert sollte nicht <%s> sein" % [message, str(unexpected)])


## Zusicherung: Zahlen oder Vektoren sind bis auf [param epsilon] gleich.
func assert_almost(actual: Variant, expected: Variant, epsilon: float = 0.0001, message: String = "") -> void:
	_assert_count += 1
	var ok := false
	if actual is float or actual is int:
		ok = absf(float(actual) - float(expected)) <= epsilon
	elif actual is Vector3 or actual is Vector2:
		ok = actual.distance_to(expected) <= epsilon
	if not ok:
		fail("%s: erwartet ≈<%s> (±%s), erhalten <%s>" % [message, str(expected), str(epsilon), str(actual)])


## Zusicherung: [param low] <= [param value] <= [param high].
func assert_between(value: float, low: float, high: float, message: String = "") -> void:
	_assert_count += 1
	if value < low or value > high:
		fail("%s: erwartet zwischen %s und %s, erhalten %s" % [message, str(low), str(high), str(value)])


## Zusicherung: Wert ist null (bzw. freigegebenes Objekt).
func assert_null(value: Variant, message: String = "") -> void:
	_assert_count += 1
	if value != null and not (value is Object and not is_instance_valid(value)):
		fail("erwartet null: %s (erhalten <%s>)" % [message, str(value)])


## Zusicherung: Wert ist nicht null.
func assert_not_null(value: Variant, message: String = "") -> void:
	_assert_count += 1
	if value == null or (value is Object and not is_instance_valid(value)):
		fail("erwartet nicht null: " + message)


## Zusicherung: Sammlung enthält Element.
func assert_has(collection: Variant, element: Variant, message: String = "") -> void:
	_assert_count += 1
	if not collection.has(element):
		fail("%s: <%s> fehlt in <%s>" % [message, str(element), str(collection)])


## Zusicherung: Sammlung enthält Element nicht.
func assert_not_has(collection: Variant, element: Variant, message: String = "") -> void:
	_assert_count += 1
	if collection.has(element):
		fail("%s: <%s> sollte nicht enthalten sein" % [message, str(element)])


## Zusicherung: Vektor enthält kein NaN/INF.
func assert_finite(v: Vector3, message: String = "") -> void:
	_assert_count += 1
	if not v.is_finite():
		fail("%s: Vektor nicht endlich: %s" % [message, str(v)])


# ================================================================ Signale beobachten

## Beobachtet ein Signal und liefert einen [SignalWatcher]-ähnlichen Zähler:
## ein Dictionary mit [code]count[/code] und [code]args[/code] (Liste der Argumentlisten).
func watch(sig: Signal) -> Dictionary:
	var record := {"count": 0, "args": []}
	var argc := _signal_arg_count(sig)
	var cb: Callable
	match argc:
		0: cb = func() -> void: _record(record, [])
		1: cb = func(a: Variant) -> void: _record(record, [a])
		2: cb = func(a: Variant, b: Variant) -> void: _record(record, [a, b])
		3: cb = func(a: Variant, b: Variant, c: Variant) -> void: _record(record, [a, b, c])
		_: cb = func(a: Variant, b: Variant, c: Variant, d: Variant) -> void: _record(record, [a, b, c, d])
	sig.connect(cb)
	record["signal"] = sig
	record["callable"] = cb
	_watchers.append(record)
	return record

var _watchers: Array[Dictionary] = []


## Trennt alle Beobachter (der Runner ruft das nach jedem Test auf).
func _disconnect_watchers() -> void:
	for record in _watchers:
		var sig: Signal = record["signal"]
		if is_instance_id_valid(sig.get_object_id()) and sig.is_connected(record["callable"]):
			sig.disconnect(record["callable"])
	_watchers.clear()


func _record(record: Dictionary, args: Array) -> void:
	record["count"] += 1
	record["args"].append(args)


func _signal_arg_count(sig: Signal) -> int:
	var obj := sig.get_object()
	for info in obj.get_signal_list():
		if info["name"] == sig.get_name():
			return (info["args"] as Array).size()
	return 0


# ================================================================ Zeit

## Wartet [param n] Physik-Bilder.
func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Wartet [param seconds] Sekunden Spielzeit (bei --fixed-fps 60: 60 Bilder je Sekunde).
func wait_seconds(seconds: float) -> void:
	await wait_frames(int(ceil(seconds * Engine.physics_ticks_per_second)))


## Wartet, bis [param condition] wahr wird, höchstens [param timeout] Sekunden.
## Liefert, ob die Bedingung erfüllt wurde.
func wait_until(condition: Callable, timeout: float) -> bool:
	var frames := int(ceil(timeout * Engine.physics_ticks_per_second))
	for i in frames:
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


# ================================================================ Hilfen

func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		if (a is int or a is float) and (b is int or b is float):
			return float(a) == float(b)
		if (a is String or a is StringName) and (b is String or b is StringName):
			return String(a) == String(b)
		return false
	return a == b
