class_name CloudDrift
extends RefCounted
## Wolkenzug (Graphics-Modelling): zählt mit, wie weit der Wind die Wolken
## verschoben hat.
##
## Der Himmel-Shader und die Wolkenschatten am Boden lesen beide den globalen
## Shader-Parameter [constant GLOBAL] (Meter). Weil hier die Verschiebung
## selbst gezählt wird und nicht Windgeschwindigkeit mal Uhrzeit, darf sich
## der Wind jederzeit ändern, ohne dass die Wolken springen.

## Name des globalen Shader-Parameters mit der Verschiebung in Metern.
const GLOBAL: StringName = &"cloud_drift"

## Bisherige Verschiebung in Metern (x nach Osten, y nach Süden).
var _offset: Vector2 = Vector2.ZERO


## Verschiebt die Wolken [param delta] Sekunden lang mit dem Wind
## [param wind] (Meter je Sekunde).
func advance(wind: Vector2, delta: float) -> void:
	_offset += wind * delta


## Versetzt die Wolken auf einen Schlag um [param offset] Meter, etwa damit
## jeder Kartenstart ein anderes Wolkenbild zeigt.
func shift(offset: Vector2) -> void:
	_offset += offset


## Liefert die bisherige Verschiebung in Metern.
func get_offset() -> Vector2:
	return _offset


## Gibt die Verschiebung an alle Shader weiter.
func publish() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL, _offset)
