class_name CapturePoint
extends Node3D
## Eine Flagge, die durch Anwesenheit erobert wird.
##
## Regeln (geprüft [constant TICK_RATE_HZ]-mal je Sekunde):
## - Gezählt werden lebende Soldaten im waagerechten [member radius] um die Flagge.
## - Ist nur eine Partei da, wandert die Kontrolle zu ihr; mehr Soldaten
##   erobern schneller (bis [constant MAX_CAPTURERS]). Von neutral bis ganz
##   erobert dauert es mit einem Soldaten [member capture_time] Sekunden.
## - Erst wird die Flagge des Gegners neutralisiert, dann die eigene gehisst.
## - Sind beide Parteien da, ist sie umkämpft: Die Kontrolle steht still.
## - Ist niemand da, bleibt alles, wie es ist.
##
## Die Kontrolle läuft von −1 (ganz sowjetisch) über 0 (neutral) bis +1 (ganz
## deutsch). Gehalten wird die Flagge erst bei ±1 und bleibt es, bis sie
## wieder unter 0 bzw. über 0 fällt (also neutralisiert ist).
##
## Entwurfsmuster: [b]Observer[/b]. Wer sich interessiert (Punktezähler, HUD,
## KI, Ton), hört auf die Signale und auf [signal GameEvents.flag_captured].
## Die Optik kommt von "Graphics-Modelling" ([constant VISUAL_SCENE]), sonst
## ein Platzhalter (Mast und Tuch in der Farbe des Halters).

## Der Halter hat gewechselt (−1 = niemand).
signal owner_changed(faction: int)
## Die Flagge ist umkämpft oder nicht mehr.
signal contested_changed(contested: bool)

## Kein Halter.
const NEUTRAL: int = -1
## Prüfungen je Sekunde.
const TICK_RATE_HZ: float = 4.0
## Höchstens so viele Soldaten beschleunigen die Eroberung.
const MAX_CAPTURERS: int = 4
## Zusätzliche Geschwindigkeit je weiterem Soldaten (Anteil).
const EXTRA_CAPTURER_SPEED: float = 0.25
## Größter Höhenunterschied (m) zur Flagge, um mitzuzählen.
const MAX_HEIGHT_DIFFERENCE: float = 6.0
## Optik von "Graphics-Modelling": set_owner_faction(int), set_progress(float).
const VISUAL_SCENE: String = "res://scenes/objectives/flag.tscn"
## Farben des Platzhalter-Tuchs.
const COLORS: Dictionary = { NEUTRAL: Color(0.85, 0.85, 0.85), Faction.Id.GERMAN: Color(0.35, 0.38, 0.3), Faction.Id.SOVIET: Color(0.7, 0.1, 0.08) }

## Eroberungsradius in Metern.
@export var radius: float = 15.0
## Sekunden von neutral bis ganz erobert mit einem Soldaten.
@export var capture_time: float = 20.0
## Anzeigename (HUD).
@export var display_name: String = "Flagge"

## Kontrolle von −1 (sowjetisch) bis +1 (deutsch).
var _control: float = 0.0
## Aktueller Halter.
var _owner: int = NEUTRAL
## Umkämpft?
var _contested: bool = false
## Anwesende je Partei bei der letzten Prüfung.
var _present: Dictionary = { Faction.Id.GERMAN: 0, Faction.Id.SOVIET: 0 }
## Zeit bis zur nächsten Prüfung (s).
var _tick_left: float = 0.0
## Optik (Szene von "Graphics-Modelling" oder Platzhalter).
var _visual: Node3D
## Tuch des Platzhalters (nur ohne eigene Optik).
var _cloth: MeshInstance3D


## Baut die Optik und meldet die Flagge in der Gruppe "capture_points" an.
func _ready() -> void:
	add_to_group(&"capture_points")
	_visual = _build_visual()
	add_child(_visual)
	_update_visual()


## Prüft regelmäßig die Anwesenheit und verschiebt die Kontrolle.
func _physics_process(delta: float) -> void:
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	var step := 1.0 / TICK_RATE_HZ - _tick_left
	_tick_left = 1.0 / TICK_RATE_HZ
	_count_present()
	advance(step)


## Verschiebt die Kontrolle um [param seconds] Sekunden nach der zuletzt
## gezählten Anwesenheit (siehe Klassenbeschreibung).
func advance(seconds: float) -> void:
	var germans: int = _present[Faction.Id.GERMAN]
	var soviets: int = _present[Faction.Id.SOVIET]
	_set_contested(germans > 0 and soviets > 0)
	if _contested or (germans == 0 and soviets == 0):
		return
	var count := maxi(germans, soviets)
	var direction := 1.0 if germans > 0 else -1.0
	var speed := (1.0 + EXTRA_CAPTURER_SPEED * (mini(count, MAX_CAPTURERS) - 1)) / capture_time
	_control = clampf(_control + direction * speed * seconds, -1.0, 1.0)
	_update_owner()
	_update_visual()


## Setzt die Anwesenden je Partei (für Tests und eigene Zählungen).
func set_present(germans: int, soviets: int) -> void:
	_present[Faction.Id.GERMAN] = germans
	_present[Faction.Id.SOVIET] = soviets


## Liefert den Halter ([constant NEUTRAL] = niemand).
func get_owner_faction() -> int:
	return _owner


## Liefert die Kontrolle von −1 (sowjetisch) bis +1 (deutsch).
func get_control() -> float:
	return _control


## Liefert [code]true[/code], wenn beide Parteien im Radius sind.
func is_contested() -> bool:
	return _contested


## Liefert die Zahl der Anwesenden von [param faction].
func get_present(faction: Faction.Id) -> int:
	return _present[faction]


## Liefert [code]true[/code], wenn [param point] im Eroberungsradius liegt.
func contains(point: Vector3) -> bool:
	var offset := point - global_position
	return Vector2(offset.x, offset.z).length() <= radius and absf(offset.y) <= MAX_HEIGHT_DIFFERENCE


## Zählt die lebenden Soldaten je Partei im Radius.
func _count_present() -> void:
	var germans := 0
	var soviets := 0
	for node in get_tree().get_nodes_in_group(&"soldiers"):
		var soldier := node as Soldier
		if soldier and soldier.is_alive() and contains(soldier.global_position):
			if soldier.get_faction() == Faction.Id.GERMAN:
				germans += 1
			else:
				soviets += 1
	set_present(germans, soviets)


## Bestimmt den Halter aus der Kontrolle und meldet Wechsel.
func _update_owner() -> void:
	var next := _owner
	if _control >= 1.0:
		next = Faction.Id.GERMAN
	elif _control <= -1.0:
		next = Faction.Id.SOVIET
	elif (_owner == Faction.Id.GERMAN and _control <= 0.0) or (_owner == Faction.Id.SOVIET and _control >= 0.0):
		next = NEUTRAL
	if next == _owner:
		return
	_owner = next
	owner_changed.emit(_owner)
	GameEvents.flag_captured.emit(_owner, global_position)


## Setzt den Zustand "umkämpft" und meldet Wechsel.
func _set_contested(value: bool) -> void:
	if value == _contested:
		return
	_contested = value
	contested_changed.emit(value)
	GameEvents.flag_contested.emit(value, global_position)


## Liefert die Optik: Szene von "Graphics-Modelling" oder einen Platzhalter.
func _build_visual() -> Node3D:
	if ResourceLoader.exists(VISUAL_SCENE):
		var scene := load(VISUAL_SCENE) as PackedScene
		if scene:
			return scene.instantiate() as Node3D
	var root := Node3D.new()
	var pole := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.05
	cylinder.bottom_radius = 0.06
	cylinder.height = 6.0
	pole.mesh = cylinder
	pole.position.y = 3.0
	root.add_child(pole)
	_cloth = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 1.0, 0.03)
	_cloth.mesh = box
	_cloth.position = Vector3(0.85, 5.4, 0.0)
	_cloth.material_override = StandardMaterial3D.new()
	root.add_child(_cloth)
	return root


## Bringt die Optik auf den Stand (Halter und Fortschritt).
func _update_visual() -> void:
	if _visual == null:
		return
	if _visual.has_method(&"set_owner_faction"):
		_visual.call(&"set_owner_faction", _owner)
	if _visual.has_method(&"set_progress"):
		_visual.call(&"set_progress", _control)
	if _cloth:
		(_cloth.material_override as StandardMaterial3D).albedo_color = COLORS[_owner]
		# Das Tuch steigt mit dem Fortschritt des führenden Halters.
		_cloth.position.y = lerpf(1.2, 5.4, absf(_control))
