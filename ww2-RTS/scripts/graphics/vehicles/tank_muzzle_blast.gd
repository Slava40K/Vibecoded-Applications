class_name TankMuzzleBlast
extends Node3D
## Mündungsfeuer einer Panzerwaffe im Pixel-Look (Graphics-Modelling), reine
## Optik ohne Schaden und Ton.
##
## Der Knoten hängt an der Mündung und schaut wie das Rohr nach −Z. Er baut
## sich beim Betreten der Szene auf und entfernt sich selbst:
## [codeblock]
## Jet (MeshInstance3D)        Stichflamme, um die Rohrachse zur Kamera gedreht
## Star (MeshInstance3D)       gezackter Feuerstern, immer zur Kamera gedreht
## BrakeLeft, BrakeRight       seitliche Flammen einer Mündungsbremse
## Light (OmniLight3D)         Lichtblitz
## [/codeblock]
## Dazu kommen bei einer Kanone Funken, Feuerballen, Pulverrauch und eine
## Staubwolke am Boden unter der Mündung ([PixelFX]).
##
## Die Flammen zeichnet [code]pixel_muzzle_flash.gdshader[/code]. Ihr Ablauf
## (herausschießen, zerfasern, abkühlen) läuft in [constant FRAMES]
## Einzelbildern über [method get_flash_time] Sekunden; den Fortschritt setzt
## ein Tween je Instanz, sodass alle Schüsse dieselben Materialien teilen
## (Muster [b]Flyweight[/b]). [method for_cannon] und [method for_machine_gun]
## sind die Fabrikmethoden.

## Die Flammen sind erloschen (Rauch und Staub können noch stehen).
signal flash_finished

const SHADER: Shader = preload("res://assets/shaders/pixel_muzzle_flash.gdshader")
## Einzelbilder der Flammen-Animation.
const FRAMES: int = 7
## Dauer der Flammen einer Kanone und eines MGs in Sekunden.
const CANNON_FLASH_TIME: float = 0.21
const MG_FLASH_TIME: float = 0.06
## Länge der Stichflamme je Meter Kaliber und ihre Breite als Anteil der Länge.
const LENGTH_PER_CALIBER: float = 38.0
const WIDTH_RATIO: float = 0.46
## Durchmesser des Feuersterns als Anteil der Länge.
const STAR_RATIO: float = 0.85
## Länge der seitlichen Flammen einer Mündungsbremse als Anteil der Länge.
const BRAKE_RATIO: float = 0.55
## Länge der Stichflamme eines MGs in Metern.
const MG_LENGTH: float = 0.55
## Länge, auf die alle Mengen und Größen der Teilchen bezogen sind (7,5 cm).
const REFERENCE_LENGTH: float = 2.85
## Lichtblitz: Farbe, Stärke und Reichweite je Meter Flammenlänge.
const LIGHT_COLOR: Color = Color(1.0, 0.62, 0.25)
const LIGHT_ENERGY: float = 8.0
const LIGHT_RANGE_PER_LENGTH: float = 6.5
## So lange (s) bleibt der Knoten einer Kanone für Rauch und Staub bestehen.
const CANNON_LIFETIME: float = 4.8
## Staub am Boden: höchstens so tief (m) unter der Mündung wird Boden gesucht.
const DUST_REACH: float = 3.5
## Pixel der Flammen einer Kanone (Länge × Breite, Stern) und eines MGs.
const CANNON_JET_PIXELS: Vector2 = Vector2(30.0, 14.0)
const CANNON_STAR_PIXELS: Vector2 = Vector2(20.0, 20.0)
const MG_JET_PIXELS: Vector2 = Vector2(10.0, 5.0)
const MG_STAR_PIXELS: Vector2 = Vector2(8.0, 8.0)

## Geteilte Materialien nach Schlüssel und geteilte Meshes.
static var _materials: Dictionary = {}
static var _jet_mesh: ArrayMesh
static var _star_mesh: QuadMesh

## Länge der Stichflamme in Metern.
var _length: float = REFERENCE_LENGTH
## Seitliche Flammen einer Mündungsbremse zeigen.
var _muzzle_brake: bool = false
## Kleines Mündungsfeuer eines MGs ohne Rauch, Staub und Licht.
var _small: bool = false
## Zufallszahl dieses Schusses für die Form der Flammen.
var _seed: float = 0.0
## Fortschritt der Flammen (0 = Schuss, 1 = erloschen).
var _progress: float = 0.0
## Alle Flammen dieses Schusses.
var _flames: Array[MeshInstance3D] = []


## Erzeugt das Mündungsfeuer einer Kanone mit dem Kaliber [param caliber] in
## Metern; [param muzzle_brake] ergänzt die seitlichen Flammen.
static func for_cannon(caliber: float, muzzle_brake: bool = false) -> TankMuzzleBlast:
	var blast := TankMuzzleBlast.new()
	blast.name = "MuzzleBlast"
	blast._length = maxf(caliber, 0.02) * LENGTH_PER_CALIBER
	blast._muzzle_brake = muzzle_brake
	return blast


## Erzeugt das kleine Mündungsfeuer eines Maschinengewehrs.
static func for_machine_gun() -> TankMuzzleBlast:
	var blast := TankMuzzleBlast.new()
	blast.name = "MgFlash"
	blast._length = MG_LENGTH
	blast._small = true
	return blast


## Baut Flammen, Licht und Teilchen und startet den Ablauf.
func _ready() -> void:
	_seed = randf() * 100.0
	_build_flames()
	var time := get_flash_time()
	var tween := create_tween()
	tween.tween_method(_set_progress, 0.0, 1.0, time)
	if not _small:
		var light := _build_light()
		tween.parallel().tween_property(light, ^"light_energy", 0.0, time).set_ease(Tween.EASE_OUT)
		tween.tween_callback(light.queue_free)
		_emit_particles()
	tween.tween_callback(_end_flash)
	get_tree().create_timer(get_lifetime()).timeout.connect(queue_free)


## Liefert die Länge der Stichflamme in Metern.
func get_flash_length() -> float:
	return _length


## Liefert die Dauer der Flammen in Sekunden.
func get_flash_time() -> float:
	return MG_FLASH_TIME if _small else CANNON_FLASH_TIME


## Liefert die Zeit in Sekunden, nach der sich der Knoten selbst entfernt.
func get_lifetime() -> float:
	return MG_FLASH_TIME + 0.03 if _small else CANNON_LIFETIME


## Liefert den Fortschritt der Flammen (0 = Schuss, 1 = erloschen).
func get_progress() -> float:
	return _progress


## Liefert [code]true[/code], wenn die Mündungsbremse seitliche Flammen zeigt.
func has_muzzle_brake() -> bool:
	return _muzzle_brake


## Liefert [code]true[/code] für das kleine Mündungsfeuer eines MGs.
func is_small() -> bool:
	return _small


## Legt Stichflamme, Stern und die Flammen der Mündungsbremse an.
func _build_flames() -> void:
	var jet_pixels := MG_JET_PIXELS if _small else CANNON_JET_PIXELS
	var star_pixels := MG_STAR_PIXELS if _small else CANNON_STAR_PIXELS
	var width := _length * WIDTH_RATIO
	_add_flame("Jet", _shared_jet_mesh(), _material(0, jet_pixels), Vector3(width, width, _length))
	var star := _add_flame("Star", _shared_star_mesh(), _material(1, star_pixels), Vector3.ONE * _length * STAR_RATIO)
	star.position.z = -_length * 0.06
	if _muzzle_brake:
		var side := _length * BRAKE_RATIO
		for side_sign: float in [-1.0, 1.0]:
			var brake := _add_flame("BrakeLeft" if side_sign < 0.0 else "BrakeRight", _shared_jet_mesh(),
					_material(0, jet_pixels * Vector2(0.6, 0.75)), Vector3(side * WIDTH_RATIO, side * WIDTH_RATIO, side))
			brake.position.z = 0.1
			brake.rotation.y = -side_sign * deg_to_rad(72.0)


## Hängt eine Flamme mit eigenem Zufall an und merkt sie für den Ablauf.
func _add_flame(node_name: String, mesh: Mesh, material: ShaderMaterial, size: Vector3) -> MeshInstance3D:
	var flame := MeshInstance3D.new()
	flame.name = node_name
	flame.mesh = mesh
	flame.material_override = material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.scale = size
	flame.set_instance_shader_parameter(&"progress", 0.0)
	flame.set_instance_shader_parameter(&"seed", _seed + float(_flames.size()) * 13.7)
	add_child(flame)
	_flames.append(flame)
	return flame


## Legt den Lichtblitz an.
func _build_light() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = LIGHT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = _length * LIGHT_RANGE_PER_LENGTH
	light.shadow_enabled = false
	light.position.z = -_length * 0.3
	add_child(light)
	return light


## Überträgt den Fortschritt [param value] auf alle Flammen.
func _set_progress(value: float) -> void:
	_progress = value
	for flame in _flames:
		flame.set_instance_shader_parameter(&"progress", value)


## Blendet die erloschenen Flammen aus.
func _end_flash() -> void:
	_progress = 1.0
	for flame in _flames:
		flame.visible = false
	flash_finished.emit()


## Funken, Feuerballen, Pulverrauch und Staub einer Kanone.
func _emit_particles() -> void:
	var s := _length / REFERENCE_LENGTH
	var at := global_position
	var aim := global_basis.orthonormalized()
	# Funken und glühende Pulverreste
	PixelFX.burst(self, at, {
		"amount": int(28.0 * s), "lifetime": 0.34, "direction": Vector3.FORWARD, "spread": 15.0,
		"vel": Vector2(18.0, 44.0), "gravity": Vector3(0.0, -6.0, 0.0), "size": Vector2(0.03, 0.07),
		"colors": [[0.0, Color(1.0, 0.92, 0.55, 1.0)], [1.0, Color(1.0, 0.42, 0.1, 0.0)]],
		"pixels": 2.0, "glow": 2.5, "ragged": 0.0,
	}, aim)
	# Feuerballen geben der Flamme aus jeder Blickrichtung Körper
	PixelFX.burst(self, at, {
		"amount": int(18.0 * s) + 2, "lifetime": 0.22, "direction": Vector3.FORWARD, "spread": 14.0,
		"vel": Vector2(5.0, 17.0) * s, "damping": 9.0, "gravity": Vector3(0.0, 1.0, 0.0),
		"size": Vector2(0.16, 0.34) * s, "grow": [[0.0, 0.7], [0.4, 1.3], [1.0, 0.6]],
		"colors": [[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.3, Color(1.0, 0.58, 0.16, 1.0)], [0.7, Color(0.5, 0.18, 0.06, 0.9)], [1.0, Color(0.15, 0.12, 0.1, 0.0)]],
		"pixels": 6.0, "glow": 0.9,
	}, aim)
	# Pulverrauch zieht nach vorn und steigt auf
	# (erscheint erst, wenn die Flamme erlischt, damit er sie nicht verdeckt)
	var smoke := [[0.0, Color(0.2, 0.18, 0.16, 0.0)], [0.07, Color(0.2, 0.18, 0.16, 0.0)], [0.12, Color(0.22, 0.2, 0.18, 0.92)], [0.4, Color(0.34, 0.32, 0.29, 0.75)], [1.0, Color(0.46, 0.45, 0.42, 0.0)]]
	PixelFX.burst(self, at, {
		"amount": int(14.0 * s) + 2, "lifetime": 2.6, "direction": Vector3.FORWARD, "spread": 20.0,
		"vel": Vector2(2.0, 8.0) * s, "damping": 2.4, "gravity": Vector3(0.15, 0.5, 0.0),
		"size": Vector2(0.55, 1.1) * s, "radius": 0.15 * s, "grow": [[0.0, 0.5], [1.0, 2.2]],
		"colors": smoke, "pixels": 12.0,
	}, aim)
	if _muzzle_brake:
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
			PixelFX.burst(self, at, {
				"amount": int(6.0 * s) + 1, "lifetime": 1.9, "direction": (side + Vector3.FORWARD * 0.3).normalized(), "spread": 16.0,
				"vel": Vector2(2.0, 6.0) * s, "damping": 2.8, "gravity": Vector3(0.15, 0.5, 0.0),
				"size": Vector2(0.4, 0.8) * s, "grow": [[0.0, 0.5], [1.0, 2.0]], "colors": smoke, "pixels": 10.0,
			}, aim)
	_emit_ground_dust(s)


## Wirbelt Staub auf, wenn unter der Flamme Boden liegt: ein flacher Ring,
## den der Mündungsknall nach außen treibt.
func _emit_ground_dust(s: float) -> void:
	var from := global_position - global_basis.z.normalized() * _length * 0.6
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * DUST_REACH, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var ground := hit["position"] as Vector3
	PixelFX.burst(self, ground + Vector3.UP * 0.15, {
		"amount": int(20.0 * s) + 2, "lifetime": 1.9, "direction": Vector3.RIGHT, "spread": 180.0, "flatness": 1.0,
		"vel": Vector2(2.5, 6.5) * s, "damping": 3.4, "gravity": Vector3(0.0, 0.25, 0.0),
		"size": Vector2(0.5, 0.9) * s, "grow": [[0.0, 0.6], [1.0, 2.1]],
		"colors": [[0.0, Color(0.34, 0.29, 0.22, 0.85)], [1.0, Color(0.4, 0.37, 0.32, 0.0)]], "pixels": 9.0,
	})


## Liefert das geteilte Material für die Form [param shape] (0 = Stichflamme,
## 1 = Stern) mit [param pixels] Pixeln.
static func _material(shape: int, pixels: Vector2) -> ShaderMaterial:
	var key := "%d_%s" % [shape, pixels]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"shape", shape)
		material.set_shader_parameter(&"pixels", pixels)
		material.set_shader_parameter(&"frames", float(FRAMES))
		material.set_shader_parameter(&"facing", 2 if shape == 0 else 1)
		_materials[key] = material
	return _materials[key]


## Liefert das geteilte Mesh der Stichflamme: eine Fläche der Länge 1 nach −Z
## und der Breite 1; u läuft von der Mündung zur Spitze. Der Shader dreht sie
## um die Rohrachse zur Kamera.
static func _shared_jet_mesh() -> ArrayMesh:
	if _jet_mesh:
		return _jet_mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(0.5, 0.0, -1.0), Vector3(-0.5, 0.0, -1.0)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_jet_mesh = ArrayMesh.new()
	_jet_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_jet_mesh.custom_aabb = AABB(Vector3(-0.5, -0.5, -1.0), Vector3.ONE)
	return _jet_mesh


## Liefert das geteilte Mesh des Sterns (Rechteck der Kantenlänge 1).
static func _shared_star_mesh() -> QuadMesh:
	if _star_mesh == null:
		_star_mesh = QuadMesh.new()
		_star_mesh.size = Vector2.ONE
	return _star_mesh
