class_name BarbedWire
extends Destructible
## Ein Abschnitt Drahtverhau: zwei Pfahlreihen mit gespannten Drähten und
## dazwischen eine Drahtrolle.
##
## Regeln: Soldaten kommen nicht hindurch, die Wegfindung führt sie außen
## herum. Kugeln und Blicke gehen darüber hinweg (der Körper ist nur
## [constant BODY_HEIGHT] hoch). Eine Lücke reißen Panzer beim Überfahren,
## Handgranaten, Panzergranaten und Pioniere beim Räumen. Dafür steht der
## Abschnitt wie ein Zaun in der Gruppe [code]fences[/code], lässt sich aber
## weder umdrücken noch zerschießen.
##
## Lokal läuft der Abschnitt entlang X, die Mitte liegt am Ursprung, +Z zeigt
## zur geschützten Seite. Abschnitte gleicher Länge teilen sich ein Mesh.

## Höhe des Körpers (m): zu hoch zum Übersteigen ([constant Soldier.MAX_STEP_HEIGHT]),
## hoch genug für den Prüfraum der Panzer ([constant TankDrive.PROBE_LIFT]) und
## niedriger als das Auge eines hockenden Schützen.
## shortcut: Wer dicht am Draht liegt, sieht nicht hindurch; bei Bedarf eine eigene Kollisionsebene.
const BODY_HEIGHT: float = 0.85
## Abstand der beiden Pfahlreihen (m).
const ROW_GAP: float = 1.3
## Dicke des Körpers je Pfahlreihe (m).
const ROW_THICKNESS: float = 0.2
## Höchster Abstand zweier Pfähle (m).
const STAKE_GAP: float = 2.6
## Höhe des niedergewalzten Drahts (Anteil).
const FLATTENED: float = 0.12

## Länge des Abschnitts (m), vor dem Einfügen gesetzt.
var length: float = 5.0

## Gemeinsame Meshes nach Länge in Zentimetern (Flyweight).
static var _meshes: Dictionary[int, ArrayMesh] = {}


## Erzeugt einen Abschnitt der Länge [param section_length] (Fabrikmethode).
static func create(section_length: float) -> BarbedWire:
	var wire := BarbedWire.new()
	wire.name = "Wire"
	wire.length = section_length
	return wire


## Baut Körper und Bild.
func _ready() -> void:
	add_to_group(&"fences")
	bullet_hits_to_fell = 0
	trampleable = 0
	collision_mask = 0
	super()
	# Je Pfahlreihe ein dünner Kasten: Auf einem breiten entstünde oben begehbare Fläche.
	var box := BoxShape3D.new()
	box.size = Vector3(length, BODY_HEIGHT, ROW_THICKNESS)
	for side: float in [-0.5, 0.5]:
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = Vector3(0.0, BODY_HEIGHT * 0.5, side * (ROW_GAP - ROW_THICKNESS))
		add_child(shape)
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = _mesh_for(length)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)


## Siehe [method Destructible._play_fall]: Der Draht kippt nicht, er wird flach gedrückt.
func _play_fall(_direction: Vector3) -> Tween:
	var tween := create_tween()
	tween.tween_property(get_node("Visual"), ^"scale:y", FLATTENED, fall_duration)
	return tween


## Liefert das gemeinsame Mesh für [param section_length].
static func _mesh_for(section_length: float) -> ArrayMesh:
	var key := roundi(section_length * 100.0)
	if not _meshes.has(key):
		_meshes[key] = _build(section_length).commit(PropMaterials.get_material)
	return _meshes[key]


## Zwei Pfahlreihen mit gespannten und gekreuzten Drähten, dazwischen die Rolle.
static func _build(section_length: float) -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1942
	var fields := ceili(section_length / STAKE_GAP)
	for z: float in [-ROW_GAP * 0.5, ROW_GAP * 0.5]:
		for i in fields + 1:
			var foot := Vector3(-section_length * 0.5 + section_length * float(i) / float(fields), 0.0, z)
			var lean := Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(1.2, 1.4), rng.randf_range(-0.08, 0.08))
			b.cylinder(&"fence_post", foot + Vector3.DOWN * 0.3, foot + lean, 0.055, 0.04, 6)
			if i == fields:
				continue
			var next := foot + Vector3.RIGHT * section_length / float(fields)
			for h: float in [0.25, 0.6, 0.95, 1.2]:
				strand(b, foot + Vector3.UP * h, next + Vector3.UP * h, 0.07)
			strand(b, foot + Vector3.UP * 1.2, next + Vector3.UP * 0.25, 0.03)
			strand(b, foot + Vector3.UP * 0.25, next + Vector3.UP * 1.2, 0.03)
	var coil := PackedVector3Array()
	for k in int(section_length / 0.42 * 9.0) + 1:
		var angle := TAU * float(k) / 9.0
		var radius := 0.44 + 0.05 * sin(float(k) * 1.7)
		coil.append(Vector3(-section_length * 0.5 + 0.42 * float(k) / 9.0, 0.45 + sin(angle) * radius, cos(angle) * radius))
	_wire(b, coil)
	return b


## Ein durchhängender Draht von [param from] nach [param to].
static func strand(b: PropMeshBuilder, from: Vector3, to: Vector3, sag: float) -> void:
	var path := PackedVector3Array()
	for k in 5:
		var t := float(k) / 4.0
		path.append(from.lerp(to, t) + Vector3.DOWN * sag * sin(PI * t))
	_wire(b, path)


## Draht entlang [param path], dreieckiger Querschnitt.
static func _wire(b: PropMeshBuilder, path: PackedVector3Array) -> void:
	var radii := PackedFloat32Array()
	radii.resize(path.size())
	radii.fill(0.015)
	b.tube(&"barbed_wire", path, radii, 3, PackedFloat32Array(), false, false)
