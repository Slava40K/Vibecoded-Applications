class_name ListenerRig
extends Node3D
## Ohr des Spielers: ein [AudioListener3D] nahe dem Boden unter der Kamera.
##
## Ohne eigenen Hörer hört Godot an der Kamera. Eine RTS-Kamera schwebt aber
## 30–100 m hoch, dann klingt alles gleich fern. Wie in Men of War sitzt das
## Ohr deshalb zwischen Kamera und dem Bodenpunkt, auf den sie blickt.
## Die Kamera wird nur gelesen (über [method Viewport.get_camera_3d]),
## nicht verändert; die Klasse kennt [RTSCamera] nicht.

## Höhe der Bodenebene in Metern, auf die der Blickstrahl trifft.
@export var ground_height: float = 0.0
## Anteil des Wegs von der Kamera zum Bodenpunkt (0 = an der Kamera, 1 = am Boden).
@export_range(0.0, 1.0, 0.05) var ground_weight: float = 0.8

## Der eigentliche Hörer.
var _listener: AudioListener3D


## Legt den Hörer an und macht ihn zum aktiven.
func _ready() -> void:
	_listener = AudioListener3D.new()
	_listener.name = "Listener"
	add_child(_listener)
	_listener.make_current()


## Folgt jedes Bild der aktiven Kamera.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var origin := camera.global_position
	var forward := -camera.global_basis.z
	var target := origin
	if forward.y < -0.05:
		var t := (ground_height - origin.y) / forward.y
		target = origin + forward * t
	global_position = origin.lerp(target, ground_weight)
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() > 0.0001:
		global_basis = Basis.looking_at(flat.normalized(), Vector3.UP)


## Liefert die aktuelle Position des Ohrs in der Welt.
func get_hearing_position() -> Vector3:
	return global_position
