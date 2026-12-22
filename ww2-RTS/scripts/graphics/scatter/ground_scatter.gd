class_name GroundScatter
extends Node3D
## Streut Gräser, Farn, Büsche, Steine, Stümpfe, liegende Stämme und
## Krater-Auswurf über das Gelände (Graphics-Modelling). Reine Optik: keine
## Kollision, kein Einfluss auf Wegfindung, Sicht oder Deckung.
##
## Das Gelände ([Terrain]) legt diesen Knoten beim Start selbst an; in der
## Kartenszene steht davon nichts. Was wo wächst, bestimmen die Regeln
## ([ScatterLayer], Entwurfsmuster [b]Strategy[/b]) aus den Geländemasken,
## der Baumdichte und Rauschen. Alles hängt nur an der Position, die Karte
## sieht also bei jedem Start und auf jedem Rechner gleich aus.
##
## Leistung: Die Karte ist 1000 × 1000 m groß, deshalb wird nur rund um die
## Kamera gestreut. Das Gelände ist je Sorte in Kacheln geteilt; Kacheln in
## Sichtweite werden nach und nach gebaut (höchstens [constant STEADY_BUDGET_USEC]
## Mikrosekunden je Bild, beim ersten Füllen [constant CATCH_UP_BUDGET_USEC]),
## weit entfernte wieder freigegeben. Je Kachel und Form entsteht ein
## [MultiMesh], also ein Draw-Call für hunderte Exemplare. Die Exemplare
## schrumpfen zur Sichtgrenze hin weich in den Boden (Shader), statt
## kachelweise aufzutauchen.

## Rechenzeit je Bild im Dauerbetrieb (Mikrosekunden).
const STEADY_BUDGET_USEC: int = 1500
## Rechenzeit je Bild, solange viele Kacheln fehlen (Start, Kamerasprung).
const CATCH_UP_BUDGET_USEC: int = 6000
## Ab so vielen wartenden Kacheln gilt das größere Zeitbudget.
const CATCH_UP_QUEUE: int = 6
## Kamera muss sich so weit bewegen (Meter), bevor die Kacheln neu bewertet werden.
const RESCAN_DISTANCE: float = 6.0
## Kandidaten, die ohne Blick auf die Uhr am Stück geprüft werden.
const BATCH: int = 24
## Kantenlänge einer Zelle des Baumdichte-Rasters in Metern.
const TREE_CELL: float = 12.0
## Halbe Grundfläche eines Hauses plus Rand (Meter): dort wächst nichts.
const BUILDING_HALF_EXTENT: Vector2 = Vector2(3.5, 4.5)
## Floats je Exemplar im MultiMesh-Puffer (12 Lage + 4 Farbe + 4 Zusatzdaten).
## Die Farbe bleibt weiß, muss aber dabei sein: Der Compatibility-Renderer
## liest Zusatzdaten ohne Farbkanal an der falschen Stelle.
const FLOATS_PER_INSTANCE: int = 20
## Teiler, mit dem die Sichtweite in die Zusatzdaten passt (siehe Shader).
const VIEW_DISTANCE_UNIT: float = 400.0

## Laufende Arbeit an einer Kachel: Kandidaten würfeln, bis alle geprüft sind.
class Job:
	extends RefCounted
	## Schlüssel der Kachel (Sorte, Kachel x, Kachel z).
	var key: Vector3i
	## Zufall dieser Kachel (fester Startwert aus dem Schlüssel).
	var rng := RandomNumberGenerator.new()
	## Bereits geprüfte und insgesamt zu prüfende Kandidaten.
	var done: int = 0
	var total: int = 0
	## Puffer je Form des Modells.
	var buffers: Array[PackedFloat32Array] = []

## Gelände, auf dem gestreut wird.
var _terrain: Terrain
## Regeln in fester Reihenfolge (Index = erste Zahl des Kachelschlüssels).
var _layers: Array[ScatterLayer] = []
## Fertige Kacheln: Schlüssel -> Array der [MultiMeshInstance3D] (leer, wenn dort nichts wächst).
var _chunks: Dictionary = {}
## Wartende Kacheln, die nächste zuerst.
var _pending: Array[Vector3i] = []
## Kachel in Arbeit oder [code]null[/code].
var _job: Job = null
## Baumdichte: Zelle (Vector2i) -> Gewicht.
var _tree_density: Dictionary = {}
## Häuser als Umkehr-Transformation (Welt -> Haus), für die Aussparung.
var _buildings: Array[Transform3D] = []
## Halbe Kantenlänge des Geländes in Metern.
var _half_extent: float = 500.0
## Kameraposition der letzten Bewertung.
var _last_scan: Vector3 = Vector3.INF
## Wiederverwendete Probe (spart Speicher je Kandidat).
var _sample := ScatterSample.new()
## Sind Bäume und Häuser der Szene schon gelesen? (Geschieht erst vor der
## ersten Kachel, dann stehen alle Bausteine der Karte sicher in der Szene.)
var _scene_read: bool = false


## Verbindet die Streuung mit dem Gelände und liest Bäume und Häuser der Szene.
## [param layers] leer = Standardsorten ([method ScatterLayer.standard_layers]).
func setup(terrain: Terrain, layers: Array[ScatterLayer] = []) -> void:
	_terrain = terrain
	_layers = layers if not layers.is_empty() else ScatterLayer.standard_layers()
	_half_extent = terrain.data.size * 0.5 if terrain.data else 500.0
	# Eigene Lage unabhängig vom Gelände: die Exemplare tragen Weltkoordinaten
	top_level = true
	global_transform = Transform3D.IDENTITY
	_scene_read = false
	clear()


## Gibt alle Kacheln frei; sie entstehen rund um die Kamera neu.
func clear() -> void:
	for key: Vector3i in _chunks:
		for node: Node in _chunks[key]:
			node.queue_free()
	_chunks.clear()
	_pending.clear()
	_job = null
	_last_scan = Vector3.INF


## Baut die Kacheln neu, die [param area] (Welt x/z) berühren, z. B. nachdem
## Pioniere dort einen Graben ausgehoben haben.
func refresh_area(area: Rect2) -> void:
	for key: Vector3i in _chunks.keys():
		if _chunk_rect(key).intersects(area):
			for node: Node in _chunks[key]:
				node.queue_free()
			_chunks.erase(key)
	if _job != null and _chunk_rect(_job.key).intersects(area):
		_job = null
	_last_scan = Vector3.INF


## Fläche (Welt x/z) der Kachel [param key].
func _chunk_rect(key: Vector3i) -> Rect2:
	var size := _layers[key.x].chunk_size
	return Rect2(float(key.y) * size, float(key.z) * size, size, size)


## Zahl der fertig gebauten Kacheln (auch leere zählen mit).
func built_chunk_count() -> int:
	return _chunks.size()


## Zahl der Kacheln, die noch gebaut werden müssen (einschließlich der laufenden).
func pending_chunk_count() -> int:
	return _pending.size() + (1 if _job else 0)


## Zahl aller gestreuten Exemplare in den fertigen Kacheln.
func instance_count() -> int:
	var count := 0
	for key: Vector3i in _chunks:
		for node: MultiMeshInstance3D in _chunks[key]:
			count += node.multimesh.instance_count
	return count


## Baut alle Kacheln in Sichtweite von [param eye] sofort fertig (für Tests und Bildschirmfotos).
func build_around(eye: Vector3) -> void:
	_rescan(eye)
	while _job != null or not _pending.is_empty():
		_work(Time.get_ticks_usec() + 1_000_000_000)


## Bewertet die Kacheln neu, wenn sich die Kamera bewegt hat, und baut weiter.
func _process(_delta: float) -> void:
	if _terrain == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	if eye.distance_to(_last_scan) > RESCAN_DISTANCE:
		_rescan(eye)
	if _job != null or not _pending.is_empty():
		var budget := CATCH_UP_BUDGET_USEC if _pending.size() >= CATCH_UP_QUEUE else STEADY_BUDGET_USEC
		_work(Time.get_ticks_usec() + budget)


# ---------------------------------------------------------------- Kacheln verwalten

## Legt fest, welche Kacheln um [param eye] gebraucht werden, und gibt ferne frei.
func _rescan(eye: Vector3) -> void:
	_last_scan = eye
	if not _scene_read:
		_read_scene()
	var wanted: Dictionary = {}
	for index in _layers.size():
		var layer := _layers[index]
		var size := layer.chunk_size
		var reach := layer.view_distance + size * 0.75
		# Aus großer Höhe (herausgezoomt) ist der Boden weiter weg als die Sichtweite der Sorte
		var ground_reach := sqrt(maxf(reach * reach - eye.y * eye.y, 0.0))
		if ground_reach <= 0.0:
			continue
		var c0 := Vector2i(floori((eye.x - ground_reach) / size), floori((eye.z - ground_reach) / size))
		var c1 := Vector2i(floori((eye.x + ground_reach) / size), floori((eye.z + ground_reach) / size))
		for cz in range(c1.y - c0.y + 1):
			for cx in range(c1.x - c0.x + 1):
				var coord := Vector2i(c0.x + cx, c0.y + cz)
				var center := Vector2((float(coord.x) + 0.5) * size, (float(coord.y) + 0.5) * size)
				if absf(center.x) > _half_extent + size * 0.5 or absf(center.y) > _half_extent + size * 0.5:
					continue
				if center.distance_to(Vector2(eye.x, eye.z)) < ground_reach:
					wanted[Vector3i(index, coord.x, coord.y)] = true
	# Ferne Kacheln freigeben (mit Abstand, damit an der Grenze nichts flackert)
	for key: Vector3i in _chunks.keys():
		if wanted.has(key):
			continue
		var layer := _layers[key.x]
		var center := Vector2((float(key.y) + 0.5) * layer.chunk_size, (float(key.z) + 0.5) * layer.chunk_size)
		if center.distance_to(Vector2(eye.x, eye.z)) > layer.view_distance + layer.chunk_size * 2.5:
			for node: Node in _chunks[key]:
				node.queue_free()
			_chunks.erase(key)
	_pending.clear()
	for key: Vector3i in wanted:
		if not _chunks.has(key) and (_job == null or _job.key != key):
			_pending.append(key)
	_pending.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _chunk_distance(a, eye) < _chunk_distance(b, eye))


## Waagerechte Entfernung der Kachelmitte von [param eye].
func _chunk_distance(key: Vector3i, eye: Vector3) -> float:
	var size := _layers[key.x].chunk_size
	return Vector2((float(key.y) + 0.5) * size, (float(key.z) + 0.5) * size).distance_to(Vector2(eye.x, eye.z))


## Arbeitet an wartenden Kacheln, bis die Uhr [param deadline_usec] erreicht.
func _work(deadline_usec: int) -> void:
	while true:
		if _job == null:
			if _pending.is_empty():
				return
			_job = _begin(_pending.pop_front())
		var layer := _layers[_job.key.x]
		while _job.done < _job.total:
			var stop := mini(_job.done + BATCH, _job.total)
			while _job.done < stop:
				_try_candidate(_job, layer)
				_job.done += 1
			if Time.get_ticks_usec() >= deadline_usec:
				return
		_finish(_job, layer)
		_job = null
		if Time.get_ticks_usec() >= deadline_usec:
			return


## Legt die Arbeit an einer Kachel an.
func _begin(key: Vector3i) -> Job:
	var layer := _layers[key.x]
	var job := Job.new()
	job.key = key
	job.rng.seed = hash(key) + 20261220
	job.total = int(round(layer.density * layer.chunk_size * layer.chunk_size))
	for i in clampi(layer.variants, 1, ScatterMeshLibrary.VARIANTS):
		job.buffers.append(PackedFloat32Array())
	return job


## Würfelt einen Kandidaten und setzt bei Erfolg ein Exemplar in den Puffer.
func _try_candidate(job: Job, layer: ScatterLayer) -> void:
	var rng := job.rng
	var size := layer.chunk_size
	var x := (float(job.key.y) + rng.randf()) * size
	var z := (float(job.key.z) + rng.randf()) * size
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var scale := rng.randf_range(layer.scale_min, layer.scale_max)
	var tone := rng.randf()
	var form := rng.randi() % job.buffers.size()
	if layer.row_spacing > 0.0:
		x = round((x - layer.row_spacing * 0.27) / layer.row_spacing) * layer.row_spacing + layer.row_spacing * 0.27
		yaw = 0.0 if yaw < PI else PI
	if absf(x) > _half_extent - 1.0 or absf(z) > _half_extent - 1.0:
		return
	if _terrain.has_fine_patch_at(x, z):
		return   # Grabenbereich: bleibt frei
	var mask := _terrain.mask_at(x, z)
	var sample := _sample
	sample.x = x
	sample.z = z
	sample.road = mask.r
	sample.field = mask.g
	sample.crater = mask.b
	sample.wall = mask.a
	sample.trees = tree_density_at(x, z)
	sample.clump = PropRandom.noise(x, z, 5.0, 41 + job.key.x)
	sample.patch = PropRandom.noise(x, z, 34.0, 73 + job.key.x)
	if roll >= layer.weight(sample):
		return
	if _inside_building(x, z):
		return
	# Lage: auf dem Boden, nach der Hangneigung gekippt
	var height := _terrain.height_at(x, z)
	var normal := Vector3(_terrain.height_at(x - 0.5, z) - _terrain.height_at(x + 0.5, z), 1.0,
			_terrain.height_at(x, z - 0.5) - _terrain.height_at(x, z + 0.5)).normalized()
	var basis := Basis(Vector3.UP, yaw)
	if normal.y < 0.999:
		basis = Basis(Vector3.UP.cross(normal).normalized(), acos(clampf(normal.y, -1.0, 1.0))) * basis
	basis = basis.scaled(Vector3(scale, scale * lerpf(0.85, 1.2, tone), scale))
	var buffer := job.buffers[form]
	var at := buffer.size()
	buffer.resize(at + FLOATS_PER_INSTANCE)
	buffer[at] = basis.x.x
	buffer[at + 1] = basis.y.x
	buffer[at + 2] = basis.z.x
	buffer[at + 3] = x
	buffer[at + 4] = basis.x.y
	buffer[at + 5] = basis.y.y
	buffer[at + 6] = basis.z.y
	buffer[at + 7] = height
	buffer[at + 8] = basis.x.z
	buffer[at + 9] = basis.y.z
	buffer[at + 10] = basis.z.z
	buffer[at + 11] = z
	# Farbe: weiß (die Vertex-Farben der Modelle bleiben unverändert)
	buffer[at + 12] = 1.0
	buffer[at + 13] = 1.0
	buffer[at + 14] = 1.0
	buffer[at + 15] = 1.0
	# Zusatzdaten für den Shader: Ton, Anteil dürrer Farbe, Sichtweite, Kennzeichen
	buffer[at + 16] = tone
	buffer[at + 17] = layer.dryness * sample.patch
	buffer[at + 18] = layer.view_distance / VIEW_DISTANCE_UNIT
	buffer[at + 19] = 1.0
	job.buffers[form] = buffer


## Macht aus den Puffern einer Kachel die [MultiMeshInstance3D]-Knoten.
func _finish(job: Job, layer: ScatterLayer) -> void:
	var nodes: Array = []
	for form in job.buffers.size():
		var buffer := job.buffers[form]
		if buffer.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = ScatterMeshLibrary.get_mesh(layer.kind, form)
		multimesh.instance_count = buffer.size() / FLOATS_PER_INSTANCE
		multimesh.buffer = buffer
		var node := MultiMeshInstance3D.new()
		node.name = "Scatter_%d_%d_%d_%d" % [job.key.x, job.key.y, job.key.z, form]
		node.multimesh = multimesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if layer.casts_shadow \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = layer.view_distance + layer.chunk_size
		add_child(node)
		nodes.append(node)
	_chunks[job.key] = nodes


# ---------------------------------------------------------------- Umgebung lesen

## Baumdichte 0..1 an der Weltposition (x, z).
func tree_density_at(x: float, z: float) -> float:
	var weight: float = _tree_density.get(Vector2i(floori(x / TREE_CELL), floori(z / TREE_CELL)), 0.0)
	return clampf(weight / 2.5, 0.0, 1.0)


## Liest Bäume (für die Dichte) und Häuser (für die Aussparung) aus der Szene.
func _read_scene() -> void:
	_tree_density.clear()
	_buildings.clear()
	if not is_inside_tree():
		return
	_scene_read = true
	for node in get_tree().get_nodes_in_group(&"trees"):
		var tree := node as Node3D
		if tree == null:
			continue
		var p := tree.global_position
		var cell := Vector2i(floori(p.x / TREE_CELL), floori(p.z / TREE_CELL))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := cell + Vector2i(dx, dz)
				_tree_density[key] = float(_tree_density.get(key, 0.0)) + (1.0 if dx == 0 and dz == 0 else 0.5)
	for node in get_tree().get_nodes_in_group(&"buildings"):
		var house := node as Node3D
		if house:
			_buildings.append(house.global_transform.affine_inverse())


## Liegt (x, z) auf der Grundfläche eines Hauses?
func _inside_building(x: float, z: float) -> bool:
	for inverse in _buildings:
		var local := inverse * Vector3(x, 0.0, z)
		if absf(local.x) < BUILDING_HALF_EXTENT.x and absf(local.z) < BUILDING_HALF_EXTENT.y:
			return true
	return false
