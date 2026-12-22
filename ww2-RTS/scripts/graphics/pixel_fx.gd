class_name PixelFX
extends RefCounted
## Hilfen für Pixel-Effekte (Graphics-Modelling): Partikelsysteme mit dem
## Shader pixel_particle.gdshader und Bodenflecken (Decals) mit pixeligen,
## zur Laufzeit erzeugten Texturen. Alle Effekte entfernen sich selbst; Decals
## werden auf eine Höchstzahl begrenzt (die ältesten verschwinden), außer den
## Blutlachen unter Leichen (siehe [method decal], persistent).

const PARTICLE_SHADER: Shader = preload("res://assets/shaders/pixel_particle.gdshader")
const MAX_DECALS := 140

static var _materials: Dictionary = {}
static var _textures: Dictionary = {}
## Untypisiert: nach einem Weltwechsel können hier freigegebene Knoten liegen.
static var _decals: Array = []


## Einmaliger Partikelstoß. cfg-Schlüssel (alle optional):
## amount, lifetime, explosiveness, direction, spread, flatness, vel (Vector2 min/max),
## gravity, damping, size (Vector2), grow (Array von [t, Faktor]), colors (Array von [t, Color]),
## radius, pixels, glow, ragged, continuous (Dauer in s statt Einmalstoß), local (bool).
static func burst(parent: Node, pos: Vector3, cfg: Dictionary, basis := Basis.IDENTITY) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var p := GPUParticles3D.new()
	var continuous: float = cfg.get("continuous", 0.0)
	p.amount = cfg.get("amount", 16)
	p.lifetime = cfg.get("lifetime", 1.0)
	p.one_shot = continuous <= 0.0
	p.explosiveness = cfg.get("explosiveness", 1.0 if continuous <= 0.0 else 0.0)
	p.randomness = 0.5
	p.local_coords = cfg.get("local", false)
	p.visibility_aabb = AABB(Vector3(-15, -5, -15), Vector3(30, 25, 30))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var m := ParticleProcessMaterial.new()
	m.direction = cfg.get("direction", Vector3.UP)
	m.spread = cfg.get("spread", 45.0)
	m.flatness = cfg.get("flatness", 0.0)
	var vel: Vector2 = cfg.get("vel", Vector2(1.0, 3.0))
	m.initial_velocity_min = vel.x
	m.initial_velocity_max = vel.y
	m.gravity = cfg.get("gravity", Vector3(0.0, -9.8, 0.0))
	var damp: float = cfg.get("damping", 0.0)
	m.damping_min = damp * 0.7
	m.damping_max = damp
	var size: Vector2 = cfg.get("size", Vector2(0.1, 0.2))
	m.scale_min = size.x
	m.scale_max = size.y
	var radius: float = cfg.get("radius", 0.0)
	if radius > 0.0:
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = radius
	if cfg.has("grow"):
		var curve := Curve.new()
		curve.max_value = 4.0
		for k: Array in cfg["grow"]:
			curve.add_point(Vector2(k[0], k[1]))
		var ct := CurveTexture.new()
		ct.curve = curve
		m.scale_curve = ct
	if cfg.has("colors"):
		var g := Gradient.new()
		var cols: Array = cfg["colors"]
		g.offsets = PackedFloat32Array(cols.map(func(c: Array) -> float: return c[0]))
		g.colors = PackedColorArray(cols.map(func(c: Array) -> Color: return c[1]))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		m.color_ramp = gt
	m.angle_min = 0.0
	m.angle_max = 360.0
	p.process_material = m

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _particle_material(cfg.get("pixels", 6.0), cfg.get("glow", 0.0), cfg.get("ragged", 0.6))
	p.draw_pass_1 = quad

	parent.add_child(p)
	p.global_position = pos
	p.global_basis = basis
	p.emitting = true
	var tree := parent.get_tree()
	# Gebundene Methoden statt Lambdas: wird p vorher entfernt, fällt die Verbindung weg
	if continuous > 0.0:
		tree.create_timer(continuous).timeout.connect(p.set.bind(&"emitting", false))
	var total := continuous + p.lifetime * 1.6 + 0.2
	tree.create_timer(total).timeout.connect(p.queue_free)
	return p


static func _particle_material(pixels: float, glow: float, ragged: float) -> ShaderMaterial:
	var key := "%s_%s_%s" % [pixels, glow, ragged]
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = PARTICLE_SHADER
		mat.set_shader_parameter(&"pixels", pixels)
		mat.set_shader_parameter(&"glow", glow)
		mat.set_shader_parameter(&"ragged", ragged)
		_materials[key] = mat
	return _materials[key]


# ---------------------------------------------------------------- Bodenflecken

## Legt einen pixeligen Fleck auf den Boden unter pos (Strahl nach unten, Ebene 1).
## kind: &"blood", &"pool", &"scorch". Gibt das Decal zurück (oder null ohne Boden).
## [param persistent]: zählt nicht zur Höchstzahl [constant MAX_DECALS] und bleibt
## liegen (Blutlachen unter Leichen).
static func decal(world: Node3D, pos: Vector3, size: float, kind: StringName, grow_time := 0.0, persistent := false) -> Decal:
	if world == null or not world.is_inside_tree():
		return null
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.0, pos + Vector3.DOWN * 3.0, 1)
	var hit := space.intersect_ray(q)
	var ground := pos if hit.is_empty() else (hit["position"] as Vector3)
	var d := Decal.new()
	d.texture_albedo = _decal_texture(kind, randi() % 4)
	d.size = Vector3(size, 1.2, size)
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.cull_mask = 1
	d.albedo_mix = 1.0
	d.modulate = Color.WHITE
	world.add_child(d)
	d.global_position = ground + Vector3.UP * 0.2
	d.rotation.y = randf() * TAU
	if grow_time > 0.0:
		d.scale = Vector3(0.2, 1.0, 0.2)
		d.create_tween().tween_property(d, "scale", Vector3.ONE, grow_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if persistent:
		return d
	_decals = _decals.filter(is_instance_valid)
	_decals.append(d)
	while _decals.size() > MAX_DECALS:
		var old: Variant = _decals.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	return d


## Pixelige Fleck-Textur, zur Laufzeit erzeugt: 32 Pixel, ohne Glättung auf 128 vergrößert.
static func _decal_texture(kind: StringName, variant: int) -> ImageTexture:
	var key := "%s_%d" % [kind, variant]
	if _textures.has(key):
		return _textures[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var blobs := []
	match kind:
		&"pool":
			blobs.append([Vector2(16, 16), 9.0])
			for i in 7:
				blobs.append([Vector2(16, 16) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5, 10), rng.randf_range(3, 6)])
		&"scorch":
			blobs.append([Vector2(16, 16), 11.0])
			for i in 10:
				blobs.append([Vector2(16, 16) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6, 13), rng.randf_range(1.5, 4)])
		_:
			blobs.append([Vector2(16, 16), rng.randf_range(4, 6)])
			for i in 14:
				var dir := Vector2.from_angle(rng.randf() * TAU)
				blobs.append([Vector2(16, 16) + dir * rng.randf_range(3, 14), rng.randf_range(0.6, 2.4)])
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var best := -99.0
			for b: Array in blobs:
				best = maxf(best, 1.0 - p.distance_to(b[0]) / float(b[1]))
			if best <= 0.0:
				continue
			var noise := rng.randf()
			var c: Color
			match kind:
				&"scorch":
					var t := clampf(best * 1.6 + (noise - 0.5) * 0.4, 0.0, 1.0)
					c = Color(0.09, 0.08, 0.07).lerp(Color(0.03, 0.03, 0.03), t)
					c.a = clampf(0.35 + t, 0.0, 0.95)
				_:
					var t2 := clampf(best * 1.5 + (noise - 0.5) * 0.5, 0.0, 1.0)
					c = Color(0.36, 0.04, 0.03).lerp(Color(0.18, 0.01, 0.01), t2)
					c.a = 0.92
			img.set_pixel(x, y, c)
	img.resize(128, 128, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


# ---------------------------------------------------------------- Blut

const BLOOD_COLORS := [[0.0, Color(0.55, 0.05, 0.04, 1.0)], [0.6, Color(0.36, 0.03, 0.02, 1.0)], [1.0, Color(0.22, 0.02, 0.02, 0.0)]]


## Blutspritzer in Richtung dir (Welt). strength 0..1: 0.3 Streifschuss, 1 abgerissenes Glied.
static func blood_burst(world: Node3D, pos: Vector3, dir: Vector3, strength := 1.0) -> void:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	burst(world, pos, {
		"amount": int(lerpf(8.0, 40.0, strength)), "lifetime": 0.7, "direction": (d + Vector3.UP * 0.4).normalized(),
		"spread": 35.0, "vel": Vector2(1.5, 4.5) * lerpf(0.7, 1.4, strength), "gravity": Vector3(0, -12, 0),
		"size": Vector2(0.04, 0.1) * lerpf(0.8, 1.3, strength), "colors": BLOOD_COLORS, "pixels": 3.0, "ragged": 0.4,
		"grow": [[0.0, 1.0], [1.0, 0.6]],
	})
	# Feiner Nebel
	burst(world, pos, {
		"amount": int(lerpf(4.0, 14.0, strength)), "lifetime": 0.45, "direction": d, "spread": 50.0,
		"vel": Vector2(0.5, 1.5), "gravity": Vector3(0, -1.5, 0), "damping": 2.0,
		"size": Vector2(0.15, 0.3) * lerpf(0.7, 1.4, strength),
		"colors": [[0.0, Color(0.5, 0.05, 0.04, 0.8)], [1.0, Color(0.3, 0.03, 0.02, 0.0)]],
		"pixels": 5.0, "grow": [[0.0, 0.6], [1.0, 1.4]],
	})
	# Flecken am Boden in Flugrichtung
	var flat := Vector3(d.x, 0.0, d.z)
	var count := int(lerpf(1.0, 4.0, strength))
	for i in count:
		var off := flat * randf_range(0.3, 1.6 * strength + 0.4) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
		decal(world, pos + off, randf_range(0.5, 1.0) * lerpf(0.7, 1.3, strength), &"blood")


## Pulsierender Blutstrahl aus einer Wunde (folgt dem Knoten node, Richtung dessen +Y).
static func blood_spurt(node: Node3D, duration := 2.5) -> void:
	if node == null or not node.is_inside_tree():
		return
	burst(node, node.global_position, {
		"amount": 36, "lifetime": 0.6, "continuous": duration, "direction": Vector3.UP, "spread": 18.0,
		"vel": Vector2(1.2, 2.8), "gravity": Vector3(0, -12, 0), "size": Vector2(0.03, 0.07),
		"colors": BLOOD_COLORS, "pixels": 3.0, "ragged": 0.4,
	}, node.global_basis)
