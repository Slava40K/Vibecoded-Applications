class_name SquadButton
extends Button
## Knopf für einen Spieler-Trupp in der Trupp-Leiste.
##
## Entwurfsmuster: [b]Observer[/b]. Der Knopf hört auf
## [signal Squad.roster_changed] und [signal Squad.selection_changed] und
## aktualisiert sich nur, wenn sich wirklich etwas ändert (kein Abfragen
## in jedem Bild).

## Der Spieler möchte diesen Trupp auswählen.
signal squad_chosen(squad: Squad)

## Dargestellter Trupp.
var _squad: Squad
## Schnelltaste (1-basiert), die im Text angezeigt wird.
var _hotkey: int


## Erzeugt den Knopf für [param squad] mit der Schnelltaste [param hotkey].
func _init(squad: Squad, hotkey: int) -> void:
	_squad = squad
	_hotkey = hotkey
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(170, 52)


## Verbindet die Signale und zeigt den Anfangszustand.
func _ready() -> void:
	_squad.roster_changed.connect(_refresh_text)
	_squad.fire_mode_changed.connect(_refresh_text.unbind(1))
	_squad.focus_target_changed.connect(_refresh_text.unbind(1))
	_squad.selection_changed.connect(set_pressed_no_signal)
	pressed.connect(func() -> void: squad_chosen.emit(_squad))
	_refresh_text()


## Liefert den dargestellten Trupp.
func get_squad() -> Squad:
	return _squad


## Setzt die angezeigte Zifferntaste (nach dem Wegfall eines Trupps).
func set_hotkey(hotkey: int) -> void:
	_hotkey = hotkey
	_refresh_text()


## Zeigt Schnelltaste, Name, Stärke und Feuerbefehl, z. B.
## "1  1. Trupp  (8/10)" und darunter "Feuer halten" oder "Ziel: Feind 1".
func _refresh_text() -> void:
	text = "%d  %s  (%d/%d)" % [_hotkey, _squad.get_display_name(), _squad.get_alive_strength(), _squad.get_total_strength()]
	var detached := _squad.detached_soldiers().size()
	if detached > 0:
		text += "  [%d eigenständig]" % detached
	var focus := _squad.get_focus_target()
	if _squad.is_holding_fire():
		text += "\nFeuer halten"
	elif focus:
		text += "\nZiel: %s" % focus.get_display_name()
