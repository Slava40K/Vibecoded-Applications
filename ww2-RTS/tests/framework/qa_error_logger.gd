extends Logger
## Fängt alle Fehlermeldungen der Engine und der Skripte ab, damit der Test-Runner
## jeden Laufzeitfehler (z. B. Zugriff auf null, ungültiger Index) dem gerade
## laufenden Test als Fehlschlag zuordnen kann.
##
## Wird mit [method OS.add_logger] angemeldet. Godot kann den Logger aus mehreren
## Threads aufrufen, daher schützt ein [Mutex] die Liste.

var _mutex: Mutex = Mutex.new()
var _errors: PackedStringArray = PackedStringArray()
var _warnings: PackedStringArray = PackedStringArray()


## Wird von der Engine bei jedem Fehler und jeder Warnung aufgerufen.
func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	var text := "%s (%s:%d in %s)" % [rationale if not rationale.is_empty() else code, file, line, function]
	_mutex.lock()
	if error_type == ERROR_TYPE_WARNING:
		_warnings.append(text)
	else:
		_errors.append(text)
	_mutex.unlock()


## Normale Ausgaben werden nicht ausgewertet.
func _log_message(_message: String, _error: bool) -> void:
	pass


## Liefert alle seit dem letzten Aufruf gesammelten Fehler und leert die Liste.
func take_errors() -> PackedStringArray:
	_mutex.lock()
	var result := _errors
	_errors = PackedStringArray()
	_mutex.unlock()
	return result


## Liefert alle seit dem letzten Aufruf gesammelten Warnungen und leert die Liste.
func take_warnings() -> PackedStringArray:
	_mutex.lock()
	var result := _warnings
	_warnings = PackedStringArray()
	_mutex.unlock()
	return result
