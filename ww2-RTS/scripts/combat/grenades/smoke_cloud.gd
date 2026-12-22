class_name SmokeCloud
extends Node3D
## Rauchwolke einer Rauchgranate: wächst, hält sich, verweht und sperrt solange
## die Sicht für beide Parteien (Soldaten und Panzer).
##
## Alle Wolken melden sich in einer gemeinsamen Liste an; [LineOfSight] fragt
## sie über [method blocks] ab. Die Form ist ein flaches Ellipsoid. Entscheidend
## ist die Strecke, die ein Blick durch den Rauch zurücklegt (mehrere Wolken
## zählen zusammen): Bis [constant SEE_THROUGH_DEPTH] sieht man hindurch, also am
## dünnen Rand und direkt neben sich. Kugeln fliegen durch.

## So viele Meter Rauch lassen sich noch durchblicken.
const SEE_THROUGH_DEPTH: float = 3.0
## Zeit (s), bis die Wolke ihre volle Größe hat.
const GROW_TIME: float = 3.0
## Zeit (s) am Ende, in der die Wolke verweht.
const FADE_TIME: float = 6.0
## Höhe der Wolke im Verhältnis zum Radius.
const HEIGHT_FACTOR: float = 0.7
## Lebensdauer eines Rauchballens der Darstellung (s).
const PUFF_LIFETIME: float = 5.0

## Alle Wolken in der Welt.
static var _active: Array[SmokeCloud] = []

## Kenndaten der Granate (Radius, Dauer).
var _data: GrenadeData
## Alter der Wolke (s).
var _age: float = 0.0


## Legt unter [param world] bei [param point] die Wolke einer Granate vom Typ [param data].
static func spawn(world: Node, point: Vector3, data: GrenadeData) -> SmokeCloud:
	var cloud := SmokeCloud.new()
	cloud._data = data
	world.add_child(cloud)
	cloud.global_position = point
	cloud._show_smoke()
	return cloud


## Liefert [code]true[/code], wenn auf der Linie [param from]–[param to] zu viel
## Rauch liegt, um hindurchzusehen.
static func blocks(from: Vector3, to: Vector3) -> bool:
	var depth := 0.0
	for cloud in _active:
		depth += cloud.depth_between(from, to)
	return depth > SEE_THROUGH_DEPTH


## Meldet die Wolke an.
func _enter_tree() -> void:
	_active.append(self)


## Meldet die Wolke ab.
func _exit_tree() -> void:
	_active.erase(self)


## Altern und am Ende verschwinden.
func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= _data.smoke_duration:
		queue_free()


## Liefert den aktuellen Radius (m): wächst zu Beginn und schrumpft am Ende.
func get_radius() -> float:
	var grown := minf(_age / GROW_TIME, 1.0)
	var fading := clampf((_data.smoke_duration - _age) / FADE_TIME, 0.0, 1.0)
	return _data.smoke_radius * minf(grown, fading)


## Liefert, wie viele Meter der Strecke [param from]–[param to] im Rauch liegen.
func depth_between(from: Vector3, to: Vector3) -> float:
	var radius := get_radius()
	if radius <= 0.0:
		return 0.0
	# In einen Raum umrechnen, in dem die Wolke eine Einheitskugel ist.
	var shape := Vector3(radius, radius * HEIGHT_FACTOR, radius)
	var start := (from - global_position) / shape
	var along := (to - from) / shape
	var a := along.length_squared()
	if a < 0.000001:
		return 0.0
	var b := start.dot(along)
	var root := b * b - a * (start.length_squared() - 1.0)
	if root <= 0.0:
		return 0.0
	root = sqrt(root)
	var enter := clampf((-b - root) / a, 0.0, 1.0)
	var leave := clampf((-b + root) / a, 0.0, 1.0)
	return (leave - enter) * from.distance_to(to)


## Zeigt den Rauch: ein Stoß beim Zünden, danach quellen Ballen nach, bis die
## Wolke verweht.
func _show_smoke() -> void:
	var radius := _data.smoke_radius
	var look := {
		"lifetime": PUFF_LIFETIME, "direction": Vector3.UP, "spread": 80.0, "gravity": Vector3(0.15, 0.05, 0.0),
		"size": Vector2(2.6, 4.2), "pixels": 9.0, "ragged": 0.7,
		"grow": [[0.0, 0.35], [0.35, 1.0], [1.0, 1.25]],
		"colors": [[0.0, Color(0.86, 0.85, 0.8, 0.0)], [0.12, Color(0.86, 0.85, 0.8, 1.0)],
			[0.7, Color(0.76, 0.75, 0.71, 0.97)], [1.0, Color(0.68, 0.67, 0.64, 0.0)]],
	}
	var burst := look.duplicate()
	burst.merge({"amount": 26, "vel": Vector2(1.5, 4.0), "damping": 1.2, "radius": 0.5}, true)
	PixelFX.burst(self, global_position + Vector3.UP * 0.4, burst)
	var steady := look.duplicate()
	steady.merge({"amount": 140, "vel": Vector2(0.1, 0.5), "radius": radius * 0.72,
		"continuous": _data.smoke_duration - PUFF_LIFETIME}, true)
	PixelFX.burst(self, global_position + Vector3.UP * radius * 0.25, steady)
