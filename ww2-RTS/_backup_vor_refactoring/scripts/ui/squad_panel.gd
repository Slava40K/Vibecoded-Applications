class_name SquadPanel
extends HBoxContainer
## Leiste unten links mit einem Knopf pro Spieler-Trupp (Name, Stärke, Auswahl).

@export var controller_path: NodePath = ^"../../PlayerController"

@onready var controller: PlayerController = get_node(controller_path)

var _buttons: Dictionary = {}  # Squad -> Button
var _refresh_timer: float = 0.0


func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = 0.25
	var squads := controller.get_player_squads()
	for i in squads.size():
		var sq := squads[i]
		if not _buttons.has(sq):
			var btn := Button.new()
			btn.toggle_mode = true
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size = Vector2(170, 44)
			btn.pressed.connect(func() -> void: controller.select_only(sq))
			add_child(btn)
			_buttons[sq] = btn
		var b: Button = _buttons[sq]
		b.text = "%d  %s  (%d/%d)" % [i + 1, sq.squad_name, sq.alive_soldiers().size(), sq.soldiers.size()]
		b.set_pressed_no_signal(controller.selected.has(sq))
