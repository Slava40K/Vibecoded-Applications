class_name RainEffect
extends WeatherEffect
## Fallender Regen (Graphics-Modelling): kurze helle Striche in einem Kasten
## Luft vor der Kamera.
##
## Die Tropfen rechnet die Grafikkarte ([GPUParticles3D]). Der Kasten wandert
## mit der Kamera, die Tropfen selbst bleiben in der Welt stehen: Beim
## Schwenken zieht der Regen deshalb nicht mit dem Bild mit. Stärke und Wind
## kommen aus der Stimmung des Himmels ([member SkyMood.rain],
## [member SkyMood.wind]); bei Stärke 0 wird nichts gerechnet und nichts
## gezeichnet.[br][br]
## Kosten: ein Zeichenaufruf mit so vielen Strichen, wie [method get_drop_count]
## liefert (leichter Regen rund 5600). Jeder Strich ist nur wenige Bildpunkte
## breit. Stellschrauben sind [member max_drops] und [member box_extents].
## Die Tropfen prallen nirgends ab und fallen auch durch Dächer; von oben
## gesehen verdeckt das Dach sie.

## Shader, der jeden Tropfen als Strich zeichnet.
const DROP_SHADER: Shader = preload("res://assets/shaders/rain_drop.gdshader")
## Unterhalb dieser Stärke gilt das Wetter als trocken.
const DRY_BELOW: float = 0.01

## Zahl der Tropfen im Kasten bei Regenstärke 1. Leichter Regen (0,35) zeigt
## entsprechend rund ein Drittel davon.
@export_range(100, 40000) var max_drops: int = 16000
## Halbe Kantenlängen des Kastens in Metern, in dem Tropfen entstehen.
@export var box_extents: Vector3 = Vector3(24.0, 13.0, 24.0)
## Abstand der Kastenmitte vor der Kamera in Metern (entlang der Blickachse).
@export_range(0.0, 60.0) var ahead: float = 20.0
## Fallgeschwindigkeit der Tropfen in Metern je Sekunde.
@export_range(1.0, 20.0) var fall_speed: float = 8.5
## Anteil des Winds in Wolkenhöhe, der die Tropfen am Boden zur Seite treibt.
@export_range(0.0, 1.0) var wind_share: float = 0.4
## Lebensdauer eines Tropfens in Sekunden. In dieser Zeit fällt er
## [member fall_speed] mal so viele Meter unter den Kasten.
@export_range(0.1, 3.0) var drop_lifetime: float = 0.7
## Länge eines Strichs in Metern (der Tropfen ist in der Bewegung verwischt).
@export_range(0.05, 2.0) var drop_length: float = 0.8
## Breite eines Strichs in Metern.
@export_range(0.002, 0.2) var drop_width: float = 0.012
## Farbe und Deckkraft der Striche.
@export var drop_color: Color = Color(0.72, 0.76, 0.8, 0.2)

## Partikelsystem mit den Tropfen.
var _particles: GPUParticles3D
## Bewegung der Tropfen.
var _motion: ParticleProcessMaterial
## Aktuelle Regenstärke von 0 bis 1.
var _intensity: float = 0.0
## Aktueller Wind in Wolkenhöhe (Meter je Sekunde, x nach Osten, y nach Süden).
var _wind: Vector2 = Vector2.ZERO


## Baut das Partikelsystem; es bleibt aus, bis es regnet.
func _ready() -> void:
	_build()
	_update_particles()


## Führt den Kasten der Kamera nach.
func _process(_delta: float) -> void:
	_follow_camera()


## Übernimmt Regenstärke und Wind aus [param mood].
func apply_mood(mood: SkyMood) -> void:
	set_rain(mood.rain, mood.wind)


## Stellt die Regenstärke [param intensity] (0 bis 1) und den Wind
## [param wind] in Wolkenhöhe ein.
func set_rain(intensity: float, wind: Vector2) -> void:
	_intensity = clampf(intensity, 0.0, 1.0)
	_wind = wind
	_update_particles()


## Liefert die aktuelle Regenstärke von 0 bis 1.
func get_intensity() -> float:
	return _intensity


## Liefert, ob gerade Tropfen fallen.
func is_raining() -> bool:
	return _intensity >= DRY_BELOW


## Liefert, wie viele Tropfen bei der aktuellen Stärke gezeichnet werden.
func get_drop_count() -> int:
	return roundi(max_drops * _intensity) if is_raining() else 0


## Liefert die Geschwindigkeit der Tropfen in Metern je Sekunde: nach unten
## mit [member fall_speed], zur Seite mit einem Teil des Winds.
func get_drop_velocity() -> Vector3:
	return Vector3(_wind.x * wind_share, -fall_speed, _wind.y * wind_share)


## Legt Partikelsystem, Bewegung und Strich an.
func _build() -> void:
	_motion = ParticleProcessMaterial.new()
	_motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_motion.emission_box_extents = box_extents
	_motion.spread = 0.0
	_motion.gravity = Vector3.ZERO   # Tropfen fallen gleichmäßig schnell

	var streak := ShaderMaterial.new()
	streak.shader = DROP_SHADER
	streak.set_shader_parameter(&"drop_color", drop_color)
	streak.set_shader_parameter(&"drop_width", drop_width)
	streak.set_shader_parameter(&"drop_length", drop_length)
	var quad := QuadMesh.new()
	quad.material = streak

	_particles = GPUParticles3D.new()
	_particles.name = "Drops"
	_particles.amount = max_drops
	_particles.lifetime = drop_lifetime
	_particles.preprocess = drop_lifetime   # beim Einschalten ist der Kasten schon gefüllt
	_particles.local_coords = false
	_particles.process_material = _motion
	_particles.draw_pass_1 = quad
	_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reach := box_extents + Vector3.ONE * (fall_speed * drop_lifetime + drop_length)
	_particles.visibility_aabb = AABB(-reach, reach * 2.0)
	add_child(_particles)


## Überträgt Stärke und Wind an das Partikelsystem.
func _update_particles() -> void:
	if _particles == null:
		return
	var raining := is_raining()
	_particles.emitting = raining
	_particles.visible = raining
	if not raining:
		return
	_particles.amount_ratio = _intensity
	var velocity := get_drop_velocity()
	_motion.direction = velocity.normalized()
	_motion.initial_velocity_min = velocity.length()
	_motion.initial_velocity_max = velocity.length()


## Setzt die Kastenmitte vor die aktive Kamera. Ohne Kamera (Tests ohne
## Fenster) bleibt der Kasten, wo er ist.
func _follow_camera() -> void:
	if not is_raining() or not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	global_position = camera.global_position - camera.global_basis.z * ahead
