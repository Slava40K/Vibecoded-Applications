extends Node3D
## Explosion einer Handgranate (Graphics-Modelling), reine Optik ohne Schaden und Ton.
## Instanziieren, global_position auf den Einschlag setzen, add_child.
## Blitz mit Licht, Feuerball, Funken und Splitter, hochgeschleuderte Erde,
## Staubring, Rauchwolke und ein Brandfleck am Boden. Entfernt sich nach etwa 8 s.

## Stärke (1 = Handgranate). Skaliert Größe und Menge.
@export var power: float = 1.0


func _ready() -> void:
	var world := get_parent() as Node3D
	var pos := global_position
	var s := clampf(power, 0.3, 3.0)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.38)
	light.light_energy = 9.0 * s
	light.omni_range = 11.0 * s
	light.shadow_enabled = false
	add_child(light)
	light.position = Vector3.UP * 0.8
	create_tween().tween_property(light, "light_energy", 0.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)

	var here := pos + Vector3.UP * 0.3
	# Blitz
	PixelFX.burst(self, here + Vector3.UP * 0.4, {
		"amount": 3, "lifetime": 0.14, "vel": Vector2(0, 0.2), "gravity": Vector3.ZERO, "size": Vector2(1.8, 2.4) * s,
		"colors": [[0.0, Color(1.0, 0.98, 0.85, 1.0)], [1.0, Color(1.0, 0.7, 0.3, 0.0)]], "pixels": 7.0, "glow": 1.5,
	})
	# Feuerball
	PixelFX.burst(self, here + Vector3.UP * 0.3, {
		"amount": int(18 * s), "lifetime": 0.55, "spread": 180.0, "vel": Vector2(1.5, 5.0) * s, "damping": 6.0,
		"gravity": Vector3(0, 2.0, 0), "size": Vector2(0.5, 1.0) * s, "radius": 0.3 * s,
		"grow": [[0.0, 0.6], [0.3, 1.4], [1.0, 1.0]],
		"colors": [[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.25, Color(1.0, 0.58, 0.18, 1.0)], [0.6, Color(0.45, 0.18, 0.07, 0.9)], [1.0, Color(0.12, 0.1, 0.09, 0.0)]],
		"pixels": 7.0, "glow": 0.8,
	})
	# Funken und Splitter
	PixelFX.burst(self, here, {
		"amount": int(36 * s), "lifetime": 0.32, "spread": 180.0, "flatness": 0.4, "vel": Vector2(16.0, 30.0),
		"gravity": Vector3(0, -9.8, 0), "size": Vector2(0.035, 0.07),
		"colors": [[0.0, Color(1.0, 0.9, 0.5, 1.0)], [1.0, Color(1.0, 0.45, 0.1, 0.0)]], "pixels": 2.0, "glow": 2.5, "ragged": 0.0,
	})
	# Erde: feine Brocken und große Klumpen
	var dirt := [[0.0, Color(0.27, 0.21, 0.15, 1.0)], [0.8, Color(0.2, 0.16, 0.11, 1.0)], [1.0, Color(0.2, 0.16, 0.11, 0.0)]]
	PixelFX.burst(self, here, {
		"amount": int(60 * s), "lifetime": 1.4, "spread": 38.0, "vel": Vector2(5.0, 11.0) * sqrt(s),
		"gravity": Vector3(0, -15, 0), "size": Vector2(0.06, 0.15), "radius": 0.4, "colors": dirt, "pixels": 3.0, "ragged": 0.3,
	})
	PixelFX.burst(self, here, {
		"amount": int(14 * s), "lifetime": 1.6, "spread": 50.0, "vel": Vector2(3.5, 8.0) * sqrt(s),
		"gravity": Vector3(0, -15, 0), "size": Vector2(0.18, 0.3), "radius": 0.3, "colors": dirt, "pixels": 4.0, "ragged": 0.5,
	})
	# Erdfontäne als Staubsäule
	PixelFX.burst(self, here, {
		"amount": int(16 * s), "lifetime": 1.8, "spread": 14.0, "vel": Vector2(3.0, 7.0) * sqrt(s), "damping": 2.5,
		"gravity": Vector3(0, -3.0, 0), "size": Vector2(0.6, 1.1) * s, "grow": [[0.0, 0.5], [1.0, 1.8]],
		"colors": [[0.0, Color(0.3, 0.25, 0.19, 1.0)], [0.7, Color(0.33, 0.29, 0.24, 0.7)], [1.0, Color(0.36, 0.33, 0.29, 0.0)]],
		"pixels": 10.0,
	})
	# Staubring am Boden
	PixelFX.burst(self, pos + Vector3.UP * 0.2, {
		"amount": int(26 * s), "lifetime": 2.4, "direction": Vector3.RIGHT, "spread": 180.0, "flatness": 1.0,
		"vel": Vector2(3.0, 7.0) * s, "damping": 3.5, "gravity": Vector3(0, 0.2, 0), "size": Vector2(0.6, 1.0) * s,
		"grow": [[0.0, 0.6], [1.0, 2.2]],
		"colors": [[0.0, Color(0.33, 0.28, 0.22, 0.9)], [1.0, Color(0.38, 0.35, 0.31, 0.0)]], "pixels": 9.0,
	})
	# Rauch, der langsam aufsteigt und vergeht
	PixelFX.burst(self, here + Vector3.UP * 0.5, {
		"amount": int(26 * s), "lifetime": 6.0, "spread": 70.0, "vel": Vector2(0.6, 2.2) * s, "damping": 0.8,
		"gravity": Vector3(0.15, 0.45, 0.0), "size": Vector2(0.9, 1.6) * s, "radius": 0.8 * s,
		"grow": [[0.0, 0.5], [1.0, 2.0]],
		"colors": [[0.0, Color(0.16, 0.15, 0.14, 0.95)], [0.3, Color(0.3, 0.29, 0.27, 0.75)], [1.0, Color(0.42, 0.41, 0.39, 0.0)]],
		"pixels": 16.0,
	})
	# Brandfleck bleibt liegen (wird nicht mit der Explosion entfernt)
	if world:
		PixelFX.decal(world, pos, 3.0 * s, &"scorch")
	get_tree().create_timer(8.0).timeout.connect(queue_free)
