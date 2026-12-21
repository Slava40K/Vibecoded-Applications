class_name TankFire
extends Node3D
## Animierter Brand eines zerstörten Panzers im Pixel-Look
## (Graphics-Modelling), reine Optik ohne Schaden und Ton.
##
## Der Knoten hängt am Panzermodell. Das Feuer sitzt auf Brandherden
## ([method add_seat]), beim Panzer über dem Motor und in der Turmluke. Je
## Brandherd lodert eine Flammenzunge ([code]pixel_flame.gdshader[/code], in
## Einzelbildern animiert); dazu kommen Feuerballen, Funkenflug, eine schwarze
## Rauchsäule und ein flackerndes Licht ([PixelFX]).
##
## Ablauf (Muster [b]State[/b] in einfacher Form, siehe [enum Phase]):
## [method ignite] startet den Vollbrand. Nach [member burn_time] Sekunden
## fallen die Flammen über [constant DYING_TIME] Sekunden zusammen, danach
## schwelt das Wrack [member smolder_time] Sekunden mit dünnem Rauch und ist
## dann aus. [signal phase_changed] meldet jeden Wechsel (Muster [b]Observer[/b]).

## Die Phase des Brands hat gewechselt.
signal phase_changed(phase: Phase)

## Phasen des Brands.
enum Phase {
	OUT,      ## kein Feuer, kein Rauch
	BLAZE,    ## Vollbrand
	DYING,    ## die Flammen fallen zusammen
	SMOLDER,  ## nur noch Rauch
}

const SHADER: Shader = preload("res://assets/shaders/pixel_flame.gdshader")
## Sekunden, in denen das Feuer nach dem Zünden auflodert.
const FLARE_UP_TIME: float = 1.4
## Sekunden, in denen die Flammen am Ende zusammenfallen.
const DYING_TIME: float = 12.0
## Pixel einer Flammenzunge je Meter Breite und Höhe.
const FLAME_PIXELS_PER_METER: float = 9.0
## Licht des Feuers: Farbe, Stärke im Vollbrand, Reichweite, Höhe über dem
## ersten Brandherd und Stufen des Flackerns je Sekunde.
const LIGHT_COLOR: Color = Color(1.0, 0.55, 0.2)
const LIGHT_ENERGY: float = 3.2
const LIGHT_RANGE: float = 13.0
const LIGHT_HEIGHT: float = 1.2
const FLICKER_RATE: float = 11.0
## Wind, der Rauch und Funken abtreibt (wie bei den Rauchsäulen der Karte).
const WIND: Vector3 = Vector3(0.9, 0.25, -0.45)
## Größe des Brandflecks am Boden je Meter Breite des größten Brandherds.
const SCORCH_PER_WIDTH: float = 3.6

## Dauer des Vollbrands in Sekunden.
@export var burn_time: float = 50.0
## Dauer des Schwelens nach dem Brand in Sekunden.
@export var smolder_time: float = 150.0

## Geteilte Materialien der Flammen nach Pixelzahl und geteiltes Mesh.
static var _materials: Dictionary = {}
static var _flame_mesh: QuadMesh

## Aktuelle Phase und Zeit seit ihrem Beginn (s).
var _phase: Phase = Phase.OUT
var _phase_time: float = 0.0
## Stärke der Flammen (0 = aus, 1 = Vollbrand).
var _intensity: float = 0.0
## Stärke, mit der das Ausgehen begann (ein kurzer Brand lodert nie voll auf).
var _dying_from: float = 1.0
## Flammenzungen der Brandherde.
var _flames: Array[MeshInstance3D] = []
## Größte Breite eines Brandherds (m).
var _widest: float = 0.0
## Licht des Feuers und laufende Zeit des Flackerns.
var _light: OmniLight3D
var _flicker_time: float = 0.0
## Brandfleck am Boden unter dem Panzer.
var _scorch: Decal
## Laufende Teilchenquellen der aktuellen Phase.
var _emitters: Array[GPUParticles3D] = []
## Zufallsgenerator des Flackerns.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Erzeugt den Brand; die Brandherde kommen mit [method add_seat] dazu.
func _init() -> void:
	name = "Fire"
	_rng.randomize()
	set_process(false)


## Legt einen Brandherd an der Stelle [param at] (im Panzer) an: eine
## Flammenzunge der Breite [param width] und Höhe [param height] in Metern.
## Der erste Brandherd ist der Hauptbrand, über ihm stehen Rauch und Licht.
func add_seat(at: Vector3, width: float, height: float) -> MeshInstance3D:
	var flame := MeshInstance3D.new()
	flame.name = "Flame%d" % _flames.size()
	flame.mesh = _shared_flame_mesh()
	flame.material_override = _material(Vector2(maxf(roundf(width * FLAME_PIXELS_PER_METER), 6.0), maxf(roundf(height * FLAME_PIXELS_PER_METER), 8.0)))
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.extra_cull_margin = maxf(width, height)
	flame.position = at
	flame.scale = Vector3(width, height, 1.0)
	flame.visible = _intensity > 0.0
	flame.set_instance_shader_parameter(&"intensity", _intensity)
	flame.set_instance_shader_parameter(&"seed", _rng.randf() * 50.0)
	add_child(flame)
	_flames.append(flame)
	_widest = maxf(_widest, width)
	return flame


## Entfernt alle Brandherde (vor einem Neuaufbau des Modells).
func clear_seats() -> void:
	for flame in _flames:
		remove_child(flame)  # sofort heraus, damit die Namen frei werden
		flame.queue_free()
	_flames.clear()
	_widest = 0.0


## Zündet das Feuer. [param burn] und [param smolder] ersetzen
## [member burn_time] und [member smolder_time], wenn sie nicht negativ sind.
## Ohne Brandherde geschieht nichts.
func ignite(burn: float = -1.0, smolder: float = -1.0) -> void:
	if _flames.is_empty() or not is_inside_tree():
		return
	if burn >= 0.0:
		burn_time = burn
	if smolder >= 0.0:
		smolder_time = smolder
	_ensure_light()
	_enter(Phase.BLAZE)
	# Verzögert: Beim Laden einer Szene ist die Welt noch mit ihren Kindern beschäftigt.
	_scorch_ground.call_deferred()


## Löscht Feuer und Rauch sofort.
func extinguish() -> void:
	if _phase != Phase.OUT:
		_enter(Phase.OUT)


## Liefert die aktuelle Phase.
func get_phase() -> Phase:
	return _phase


## Liefert [code]true[/code], solange Flammen zu sehen sind.
func is_burning() -> bool:
	return _phase == Phase.BLAZE or _phase == Phase.DYING


## Liefert die Stärke der Flammen (0 = aus, 1 = Vollbrand).
func get_intensity() -> float:
	return _intensity


## Liefert die Flammenzungen der Brandherde.
func get_flames() -> Array[MeshInstance3D]:
	return _flames


## Führt den Ablauf des Brands fort und lässt das Licht flackern.
func _process(delta: float) -> void:
	_phase_time += delta
	match _phase:
		Phase.BLAZE:
			_set_intensity(clampf(_phase_time / FLARE_UP_TIME, 0.0, 1.0))
			if _phase_time >= burn_time:
				_enter(Phase.DYING)
		Phase.DYING:
			_set_intensity(_dying_from * (1.0 - clampf(_phase_time / DYING_TIME, 0.0, 1.0)))
			if _phase_time >= DYING_TIME:
				_enter(Phase.SMOLDER)
		Phase.SMOLDER:
			if _phase_time >= smolder_time:
				_enter(Phase.OUT)
	_flicker(delta)


## Wechselt in die Phase [param phase] und tauscht die Teilchenquellen.
func _enter(phase: Phase) -> void:
	_phase = phase
	_phase_time = 0.0
	_stop_emitters()
	match phase:
		Phase.BLAZE:
			_set_intensity(0.0)
			_emit_blaze()
		Phase.DYING:
			_dying_from = _intensity
			_emit_smoke(DYING_TIME, 0.7)
		Phase.SMOLDER:
			_set_intensity(0.0)
			_emit_smolder()
		Phase.OUT:
			_set_intensity(0.0)
	set_process(phase != Phase.OUT)
	phase_changed.emit(phase)


## Überträgt die Stärke [param value] auf Flammen und Licht.
func _set_intensity(value: float) -> void:
	if is_equal_approx(value, _intensity) and (value > 0.0) == _flames_visible():
		return
	_intensity = value
	for flame in _flames:
		flame.visible = value > 0.0
		flame.set_instance_shader_parameter(&"intensity", value)
	if _light and value <= 0.0:
		_light.light_energy = 0.0


## Liefert [code]true[/code], wenn die Flammenzungen gerade sichtbar sind.
func _flames_visible() -> bool:
	return not _flames.is_empty() and _flames[0].visible


## Lässt das Licht in Stufen flackern, passend zu den Einzelbildern der Flammen.
func _flicker(delta: float) -> void:
	if _light == null or _intensity <= 0.0:
		return
	_flicker_time += delta
	if _flicker_time < 1.0 / FLICKER_RATE:
		return
	_flicker_time = 0.0
	_light.light_energy = LIGHT_ENERGY * _intensity * _rng.randf_range(0.65, 1.15)


## Legt das Licht über dem Hauptbrand an.
func _ensure_light() -> void:
	if _light == null:
		_light = OmniLight3D.new()
		_light.name = "Light"
		_light.light_color = LIGHT_COLOR
		_light.omni_range = LIGHT_RANGE
		_light.shadow_enabled = false
		_light.light_energy = 0.0
		add_child(_light)
	_light.position = _flames[0].position + Vector3.UP * LIGHT_HEIGHT


## Legt einen Brandfleck unter den Panzer (bleibt nach dem Brand liegen;
## erneutes Anzünden legt keinen zweiten).
func _scorch_ground() -> void:
	if not is_inside_tree() or _phase == Phase.OUT:
		return
	var world := _world_root()
	if world and not is_instance_valid(_scorch):
		_scorch = PixelFX.decal(world, global_position + Vector3.UP * 0.5, _widest * SCORCH_PER_WIDTH, &"scorch", 6.0)


## Liefert den obersten 3D-Knoten über dem Brand (die Welt).
func _world_root() -> Node3D:
	var node: Node3D = self
	while node.get_parent() is Node3D:
		node = node.get_parent() as Node3D
	return node if node != self else null


## Vollbrand: Feuerballen und Funken an jedem Brandherd, dichte Rauchsäule.
func _emit_blaze() -> void:
	for flame in _flames:
		var width := flame.scale.x
		var foot := flame.global_position
		_keep(PixelFX.burst(self, foot + Vector3.UP * 0.25, {
			"amount": 12, "lifetime": 0.75, "continuous": burn_time, "direction": Vector3.UP, "spread": 16.0,
			"vel": Vector2(1.4, 3.2), "gravity": WIND * 0.5 + Vector3.UP * 1.4, "damping": 0.6,
			"size": Vector2(0.3, 0.55) * width, "radius": 0.28 * width, "grow": [[0.0, 0.7], [0.3, 1.2], [1.0, 0.5]],
			"colors": [[0.0, Color(1.0, 0.9, 0.55, 1.0)], [0.3, Color(1.0, 0.55, 0.15, 1.0)], [0.7, Color(0.55, 0.16, 0.05, 0.9)], [1.0, Color(0.16, 0.1, 0.08, 0.0)]],
			"pixels": 6.0, "glow": 0.9,
		}))
		_keep(PixelFX.burst(self, foot + Vector3.UP * 0.5, {
			"amount": 7, "lifetime": 1.7, "continuous": burn_time + DYING_TIME * 0.5, "direction": Vector3.UP, "spread": 28.0,
			"vel": Vector2(2.0, 5.5), "gravity": WIND + Vector3.UP * 0.6, "size": Vector2(0.03, 0.06), "radius": 0.3 * width,
			"colors": [[0.0, Color(1.0, 0.85, 0.45, 1.0)], [0.7, Color(1.0, 0.4, 0.1, 1.0)], [1.0, Color(0.5, 0.12, 0.04, 0.0)]],
			"pixels": 2.0, "glow": 2.5, "ragged": 0.0,
		}))
	_emit_smoke(burn_time, 1.0)


## Schwarze Rauchsäule über dem Hauptbrand für [param duration] Sekunden;
## [param density] (0 bis 1) steuert Menge und Größe.
func _emit_smoke(duration: float, density: float) -> void:
	var foot := _flames[0].global_position + Vector3.UP * (_flames[0].scale.y * 0.45)
	_keep(PixelFX.burst(self, foot, {
		"amount": int(44.0 * density), "lifetime": 7.5, "continuous": duration, "direction": Vector3.UP, "spread": 13.0,
		"vel": Vector2(2.2, 3.6), "gravity": WIND, "damping": 0.3,
		"size": Vector2(1.1, 2.0) * _widest * lerpf(0.7, 1.0, density), "radius": 0.45 * _widest, "grow": [[0.0, 0.35], [1.0, 2.4]],
		"colors": [[0.0, Color(0.17, 0.14, 0.12, 0.0)], [0.08, Color(0.18, 0.155, 0.135, 0.95)], [0.4, Color(0.27, 0.26, 0.25, 0.8)], [1.0, Color(0.42, 0.41, 0.4, 0.0)]],
		"pixels": 10.0,
	}))


## Schwelen: dünner, grauer Rauch.
func _emit_smolder() -> void:
	var foot := _flames[0].global_position + Vector3.UP * 0.3
	_keep(PixelFX.burst(self, foot, {
		"amount": 16, "lifetime": 6.0, "continuous": smolder_time, "direction": Vector3.UP, "spread": 12.0,
		"vel": Vector2(1.2, 2.2), "gravity": WIND * 0.8, "damping": 0.3,
		"size": Vector2(0.7, 1.2) * _widest, "radius": 0.3 * _widest, "grow": [[0.0, 0.4], [1.0, 2.2]],
		"colors": [[0.0, Color(0.24, 0.23, 0.22, 0.0)], [0.1, Color(0.27, 0.26, 0.25, 0.75)], [0.6, Color(0.38, 0.38, 0.37, 0.5)], [1.0, Color(0.48, 0.48, 0.47, 0.0)]],
		"pixels": 12.0,
	}))


## Merkt sich die Teilchenquelle [param emitter] für den Phasenwechsel.
func _keep(emitter: GPUParticles3D) -> void:
	if emitter:
		_emitters.append(emitter)


## Stoppt die Teilchenquellen der abgelaufenen Phase; ihre Teilchen leben aus.
func _stop_emitters() -> void:
	for emitter in _emitters:
		if is_instance_valid(emitter):
			emitter.emitting = false
	_emitters.clear()


## Liefert das geteilte Material einer Flamme mit [param pixels] Pixeln.
static func _material(pixels: Vector2) -> ShaderMaterial:
	if not _materials.has(pixels):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"pixels", pixels)
		_materials[pixels] = material
	return _materials[pixels]


## Liefert das geteilte Mesh einer Flamme: Rechteck der Größe 1 × 1 mit dem
## Fuß am Ursprung.
static func _shared_flame_mesh() -> QuadMesh:
	if _flame_mesh == null:
		_flame_mesh = QuadMesh.new()
		_flame_mesh.size = Vector2.ONE
		_flame_mesh.center_offset = Vector3(0.0, 0.5, 0.0)
	return _flame_mesh
