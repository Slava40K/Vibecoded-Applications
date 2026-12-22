@abstract
class_name ObjectiveZone
extends Node3D
## Gemeinsame Schnittstelle aller Ziele, die durch Anwesenheit eingenommen
## werden: die Flagge ([CapturePoint]) und das Feldquartier ([FieldHQ]).
##
## Wer ein Ziel nur ansteuert oder anzeigt (Gegner-KI, HUD), programmiert
## gegen diese Klasse und muss nicht wissen, ob es eine Flagge oder ein
## Feldquartier ist. Die Regeln der Einnahme legt jede Unterklasse selbst
## fest; gemeinsam sind der Einnahmebereich ([member radius]) und die Zählung
## der Anwesenden ([CaptureCounter]).

## Radius des Einnahmebereichs in Metern.
@export var radius: float = 15.0
## Anzeigename (HUD, Meldungen).
@export var display_name: String = "Ziel"

## Zählt die Soldaten je Partei im Einnahmebereich.
var _counter: CaptureCounter = CaptureCounter.new()


## Liefert [code]true[/code], wenn [param point] im Einnahmebereich liegt.
func contains(point: Vector3) -> bool:
	return CaptureCounter.is_inside(global_position, radius, point)


## Liefert die Zahl der Anwesenden von [param faction] bei der letzten Zählung.
func get_present(faction: Faction.Id) -> int:
	return _counter.get_present(faction)


## Liefert [code]true[/code], wenn beide Parteien im Einnahmebereich sind.
@abstract func is_contested() -> bool


## Liefert [code]true[/code], wenn [param faction] hier nichts mehr tun muss:
## Das Ziel gehört ihr und wird nicht bedrängt. Die Gegner-KI greift an bzw.
## verteidigt, solange das nicht gilt.
@abstract func is_secure_for(faction: Faction.Id) -> bool


## Zählt die lebenden Soldaten je Partei im Einnahmebereich neu.
func _count_present() -> void:
	_counter.count(get_tree(), global_position, radius)
