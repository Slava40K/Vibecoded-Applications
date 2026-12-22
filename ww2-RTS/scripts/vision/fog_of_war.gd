class_name FogOfWar
extends Node
## Nebel des Krieges: blendet Gegner aus, die gerade kein Trupp des Spielers
## sieht.
##
## Reine Darstellung (Observer des Lagebilds über [VisionSystem]); die
## Spiellogik hängt nicht davon ab. Gefallene behalten ihren letzten Zustand:
## Wer ungesehen fällt, bleibt verborgen.
## Im Debug-Build schaltet F8 den Nebel aus und wieder ein.

## Partei, aus deren Sicht ausgeblendet wird.
var _viewer_faction: Faction.Id
## Nebel aktiv?
var _enabled: bool = true


## Erzeugt den Nebel aus Sicht der Partei [param viewer_faction].
func _init(viewer_faction: Faction.Id) -> void:
	_viewer_faction = viewer_faction
	name = "FogOfWar"


## Aktualisiert die Sichtbarkeit aller lebenden Gegner.
func _process(_delta: float) -> void:
	var knowledge := VisionService.knowledge_of_faction(_viewer_faction)
	for squad in SquadRegistry.get_squads_of(Faction.opponent_of(_viewer_faction)):
		for soldier in squad.alive_soldiers():
			soldier.visible = not _enabled or VisionService.is_known_in(soldier, knowledge)


## F8 (nur Debug-Build): Nebel umschalten.
func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event.is_action_pressed(&"toggle_fog_of_war"):
		_enabled = not _enabled
		get_viewport().set_input_as_handled()


## Liefert [code]true[/code], wenn der Nebel aktiv ist.
func is_enabled() -> bool:
	return _enabled


## Schaltet den Nebel ein oder aus (z. B. Testmap: zu Beginn aus).
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
