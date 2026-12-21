@tool
class_name PropVisual
extends MeshInstance3D
## Sichtbarer Teil eines Bausteins (Baum, Zaun, Haus, Sandsäcke), der sein
## Modell beim Start selbst wählt (Graphics-Modelling).
##
## Entwurfsmuster: [b]Template Method[/b]. [method rebuild] legt den Ablauf
## fest (Position bestimmen, Modell wählen, zuweisen, nacharbeiten);
## Unterklassen liefern nur [method _choose_mesh] und bei Bedarf
## [method _after_build]. Die Wahl hängt allein an der Weltposition, deshalb
## muss in den Kartenszenen nichts gespeichert werden: dieselbe
## [code]tree.tscn[/code] ergibt an jeder Stelle einen anderen Baum.
##
## Der Knoten ist reine Optik ohne Kollision. Kollision, Deckungspunkte und
## Skripte der Spiellogik bleiben in den Baustein-Szenen, wie sie waren.

## Wird nach jedem (Neu-)Aufbau gesendet.
signal rebuilt

## Fester Startwert statt der Weltposition (0 = Position benutzen). Für
## Vorschauen im Editor und für Tests.
@export var fixed_seed: int = 0:
	set(value):
		fixed_seed = value
		if is_inside_tree():
			rebuild()


## Baut das Modell beim Betreten der Szene.
func _ready() -> void:
	rebuild()


## Wählt das Modell neu und weist es zu (Template Method).
func rebuild() -> void:
	mesh = _choose_mesh(_seed_position())
	_after_build()
	rebuilt.emit()


## Liefert die Position, aus der die Variante abgeleitet wird: die des
## Bausteins (Elternknoten) in der Welt, oder ein Punkt aus [member fixed_seed].
func _seed_position() -> Vector3:
	if fixed_seed != 0:
		return Vector3(float(fixed_seed) * 13.7, 0.0, float(fixed_seed) * -7.3)
	var anchor := get_parent() as Node3D
	if anchor == null:
		anchor = self
	return anchor.global_position if anchor.is_inside_tree() else anchor.position


## Hook: liefert das Modell für den Baustein an [param world_position].
func _choose_mesh(_world_position: Vector3) -> Mesh:
	return null


## Hook: Nacharbeit, sobald das Modell zugewiesen ist (Standard: nichts).
func _after_build() -> void:
	pass
