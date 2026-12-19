class_name FireModeCommand
extends UnitCommand
## Befehl "Feuer halten" bzw. "Feuer frei".

## [code]true[/code] = Feuer halten, [code]false[/code] = Feuer frei.
var hold: bool:
	get:
		return _hold

var _hold: bool


## Erzeugt den Befehl; [param p_hold] = Feuer halten.
func _init(p_hold: bool) -> void:
	_hold = p_hold


## Schaltet den Feuermodus des Empfängers.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_fire_mode(_hold)


## Liefert [code]&"hold_fire"[/code] oder [code]&"fire_at_will"[/code].
func get_order_kind() -> StringName:
	return &"hold_fire" if _hold else &"fire_at_will"


## Liefert "Feuer halten" oder "Feuer frei".
func describe() -> String:
	return "Feuer halten" if _hold else "Feuer frei"
