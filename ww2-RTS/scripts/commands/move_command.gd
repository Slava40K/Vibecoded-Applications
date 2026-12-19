class_name MoveCommand
extends UnitCommand
## Befehl "Gehe zu" bzw. "Renne zu": Ziel, Blickrichtung, ob Deckung gesucht
## wird und ob gerannt wird.

## Zielpunkt in Weltkoordinaten.
var target: Vector3:
	get:
		return _target

## Blickrichtung am Ziel; [constant Vector3.ZERO] = Standardrichtung des Empfängers.
var facing: Vector3:
	get:
		return _facing

## [code]true[/code] = freie Deckung nahe dem Ziel automatisch besetzen.
var use_cover: bool:
	get:
		return _use_cover

## [code]true[/code] = rennen statt gehen.
var run: bool:
	get:
		return _run

var _target: Vector3
var _facing: Vector3
var _use_cover: bool
var _run: bool


## Erzeugt den Befehl.
func _init(p_target: Vector3, p_facing: Vector3 = Vector3.ZERO, p_use_cover: bool = true, p_run: bool = false) -> void:
	_target = p_target
	_facing = p_facing
	_use_cover = p_use_cover
	_run = p_run


## Bewegt den Empfänger; ohne Blickrichtung gilt dessen Standardrichtung.
func execute(receiver: OrderReceiver) -> void:
	var direction := _facing if _facing.length_squared() > 0.001 else receiver.get_default_facing()
	receiver.receive_move(_target, direction, _use_cover, _run)


## Liefert [code]&"move"[/code] oder beim Rennen [code]&"run"[/code].
func get_order_kind() -> StringName:
	return &"run" if _run else &"move"


## Ort des Befehls ist das Ziel.
func get_order_position(_receiver: OrderReceiver) -> Vector3:
	return _target


## Liefert z. B. "Bewegen nach (10, 0, -80) mit Deckung".
func describe() -> String:
	return "%s nach %s %s" % ["Rennen" if _run else "Bewegen", _target.round(), "mit Deckung" if _use_cover else "in Formation"]
