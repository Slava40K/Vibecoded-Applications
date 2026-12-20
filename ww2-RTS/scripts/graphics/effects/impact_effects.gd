class_name ImpactEffects
extends RefCounted
## Einschlagseffekte für Kugeln (Graphics-Modelling): fliegende Erd-, Stein-,
## Holz- oder Bluttropfen-Teilchen und eine pixelige Staub- oder Blutwolke.
## Ersetzt die farbigen Kugeln des Platzhalters.
##
## Entwurfsmuster: [b]Prototype[/b]. Für jede Oberfläche wird der Effekt
## einmal aus seinem [ImpactProfile] gebaut (ein [Node3D] mit je einem
## [GPUParticles3D] pro Schicht) und für jeden Einschlag nur kopiert. Die
## Kopien teilen Partikelmaterial, Verläufe und Mesh; ein Einschlag legt also
## keine neuen Ressourcen an. Der Autoload [code]CombatEffects[/code] ruft
## [method spawn] bei [signal GameEvents.bullet_impact] auf.
##
## Leistung: Höchstens [constant MAX_ACTIVE] Einschläge gleichzeitig (die
## ältesten weichen), weit entfernte ([constant FAR_DISTANCE]) zeigen nur die
## Wolke. Jeder Effekt entfernt sich nach der Dauer seines Profils selbst und
## hinterlässt nichts auf der Karte.

## Höchstzahl gleichzeitig sichtbarer Einschläge.
const MAX_ACTIVE: int = 48
## Entfernung zur Kamera in Metern, ab der nur noch die Wolke gezeigt wird.
const FAR_DISTANCE: float = 170.0
## Sichtbarkeitsbereich eines Partikelstoßes (Meter um den Einschlag).
const BOUNDS: AABB = AABB(Vector3(-5.0, -3.0, -5.0), Vector3(10.0, 9.0, 10.0))

## Vorlagen: Oberfläche -> [Node3D] (nie in der Szene).
var _prototypes: Dictionary = {}
## Laufende Effekte, die ältesten zuerst.
var _active: Array[Node3D] = []


## Zeigt den Einschlag an [param position] unter [param world]. [param incoming]
## ist die Flugrichtung der Kugel (Nullvektor = unbekannt). Liefert den
## Effektknoten (direktes Kind von [param world]) oder [code]null[/code].
func spawn(world: Node, position: Vector3, surface: StringName, incoming: Vector3 = Vector3.ZERO) -> Node3D:
	if world == null or not world.is_inside_tree():
		return null
	var profile := ImpactProfile.for_surface(surface)
	_trim_active(MAX_ACTIVE - 1)
	var effect := _prototype(profile).duplicate() as Node3D
	world.add_child(effect)
	effect.global_transform = Transform3D(spray_basis(profile.spray_direction(incoming)), position)
	var far := _is_far(world, position)
	for child in effect.get_children():
		var particles := child as GPUParticles3D
		if particles == null:
			continue
		if far and not particles.has_meta(&"cloud"):
			particles.queue_free()
			continue
		particles.emitting = true
	_active.append(effect)
	# Gebundene Methode statt Lambda: wird der Effekt vorher entfernt, fällt die Verbindung weg
	world.get_tree().create_timer(profile.lifetime).timeout.connect(effect.queue_free)
	return effect


## Zahl der laufenden Einschlagseffekte.
func active_count() -> int:
	_trim_active(MAX_ACTIVE)
	return _active.size()


## Gibt die Vorlagen frei (sie hängen in keiner Szene). Danach baut
## [method spawn] sie bei Bedarf neu.
func free_prototypes() -> void:
	for prototype: Node in _prototypes.values():
		if is_instance_valid(prototype):
			prototype.free()
	_prototypes.clear()


## Baut den Effekt einer Oberfläche als eigenständigen Knoten (für Tests und Vorschauen).
static func build(profile: ImpactProfile) -> Node3D:
	var root := Node3D.new()
	root.name = "Impact_%s" % profile.surface
	for layer in profile.layers:
		root.add_child(_build_layer(layer))
	return root


## Drehung, deren y-Achse in [param direction] zeigt (die Teilchen sprühen entlang +y).
static func spray_basis(direction: Vector3) -> Basis:
	var y := direction.normalized() if direction.length_squared() > 1e-6 else Vector3.UP
	var helper := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var z := helper.cross(y).normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


# ---------------------------------------------------------------- Intern

## Liefert die Vorlage für [param profile] und baut sie beim ersten Mal.
func _prototype(profile: ImpactProfile) -> Node3D:
	var existing: Variant = _prototypes.get(profile.surface)
	if existing != null and is_instance_valid(existing):
		return existing
	var built := build(profile)
	_prototypes[profile.surface] = built
	return built


## Entfernt freigegebene Einträge und die ältesten Effekte, bis höchstens [param limit] laufen.
func _trim_active(limit: int) -> void:
	_active = _active.filter(func(effect: Variant) -> bool:
		return is_instance_valid(effect) and not (effect as Node).is_queued_for_deletion())
	while _active.size() > maxi(limit, 0):
		var oldest: Node3D = _active.pop_front()
		oldest.queue_free()


## Ist der Einschlag weit von der Kamera entfernt?
static func _is_far(world: Node, position: Vector3) -> bool:
	var viewport := world.get_viewport()
	var camera := viewport.get_camera_3d() if viewport else null
	return camera != null and camera.global_position.distance_to(position) > FAR_DISTANCE


## Baut den Partikelstoß einer Schicht (noch nicht gestartet).
static func _build_layer(layer: Dictionary) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = String(layer.get("name", "Schicht"))
	particles.amount = int(layer.get("amount", 8))
	particles.lifetime = float(layer.get("lifetime", 0.6))
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.randomness = 0.4
	particles.emitting = false
	particles.local_coords = false
	particles.visibility_aabb = BOUNDS
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layer.get("cloud", false):
		particles.set_meta(&"cloud", true)

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = float(layer.get("spread", 40.0))
	var velocity: Vector2 = layer.get("vel", Vector2(1.0, 3.0))
	process.initial_velocity_min = velocity.x
	process.initial_velocity_max = velocity.y
	process.gravity = layer.get("gravity", Vector3(0.0, -9.8, 0.0))
	var damping := float(layer.get("damping", 0.0))
	process.damping_min = damping * 0.7
	process.damping_max = damping
	var size: Vector2 = layer.get("size", Vector2(0.08, 0.16))
	process.scale_min = size.x
	process.scale_max = size.y
	process.angle_min = 0.0
	process.angle_max = 360.0
	var radius := float(layer.get("radius", 0.0))
	if radius > 0.0:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = radius
	if layer.has("grow"):
		var curve := Curve.new()
		curve.max_value = 4.0
		for point: Array in layer["grow"]:
			curve.add_point(Vector2(point[0], point[1]))
		var curve_texture := CurveTexture.new()
		curve_texture.curve = curve
		process.scale_curve = curve_texture
	if layer.has("tints"):
		# Jedes Teilchen bekommt zufällig eine der Farben (harte Stufen, kein Verlauf)
		var tints: Array = layer["tints"]
		var gradient := Gradient.new()
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		var offsets := PackedFloat32Array()
		var colors := PackedColorArray()
		for i in tints.size():
			offsets.append(float(i) / float(tints.size()))
			colors.append(tints[i])
		gradient.offsets = offsets
		gradient.colors = colors
		var tint_texture := GradientTexture1D.new()
		tint_texture.gradient = gradient
		process.color_initial_ramp = tint_texture
	if layer.has("fade"):
		# Deckkraft über die Lebenszeit; der Shader löst sie in einzelne Pixel auf
		var fade := Gradient.new()
		var fade_offsets := PackedFloat32Array()
		var fade_colors := PackedColorArray()
		for point: Array in layer["fade"]:
			fade_offsets.append(point[0])
			fade_colors.append(Color(1.0, 1.0, 1.0, point[1]))
		fade.offsets = fade_offsets
		fade.colors = fade_colors
		var fade_texture := GradientTexture1D.new()
		fade_texture.gradient = fade
		process.color_ramp = fade_texture
	particles.process_material = process

	var material := ShaderMaterial.new()
	material.shader = PixelFX.PARTICLE_SHADER
	material.set_shader_parameter(&"pixels", float(layer.get("pixels", 4.0)))
	material.set_shader_parameter(&"glow", float(layer.get("glow", 0.0)))
	material.set_shader_parameter(&"ragged", float(layer.get("ragged", 0.6)))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	particles.draw_pass_1 = quad
	return particles
