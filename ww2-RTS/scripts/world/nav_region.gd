class_name NavRegion
extends NavigationRegion3D
## Berechnet das Navigationsnetz (begehbare Fläche) in Kacheln im Hintergrund.
##
## Große Karten (ca. 1000 × 1000 m) werden nicht als ein Stück gerechnet,
## sondern in quadratische Kacheln von [constant TILE_SIZE] Metern zerlegt.
## Jede Kachel bekommt einen eigenen Kind-[NavigationRegion3D]; der
## NavigationServer verbindet benachbarte Kacheln an ihren Kanten
## automatisch zu einem zusammenhängenden Netz.
##
## Ablauf:
## 1. Die Kollisionsgeometrie unter diesem Knoten wird eingelesen
##    ("parsen", Hauptthread).
## 2. Für jede Kachel wird eine Kopie des Vorlage-Netzes
##    ([member NavigationRegion3D.navigation_mesh]) mit eigenem
##    Begrenzungsquader gerechnet ("backen", Hintergrund-Threads, höchstens
##    [member _max_parallel_bakes] gleichzeitig).
## 3. Sind alle Kacheln einmal fertig, werden [signal nav_ready] und
##    [signal GameEvents.navigation_ready] gesendet.
##
## Änderungen der Karte (Entwurfsmuster [b]Observer[/b]):
## - [signal GameEvents.world_geometry_changed_at] (z. B. umgestürzter Baum)
##   rechnet nur die Kacheln neu, die den gemeldeten Bereich berühren.
## - [signal GameEvents.world_geometry_changed] rechnet alle Kacheln neu.
## Mehrere Meldungen kurz hintereinander werden über einen Zeitgeber zu
## einer einzigen Neuberechnung zusammengefasst.
##
## Das Vorlage-Netz dieses Knotens selbst bleibt leer; es dient nur als
## Einstellungsquelle (Zellgröße, Agentenradius, Steigung usw.).

## Wird einmal gesendet, wenn alle Kacheln zum ersten Mal fertig sind.
signal nav_ready

## Kantenlänge einer Kachel in Metern (gleich den Gelände-Kacheln der Grafik).
const TILE_SIZE: float = 100.0
## Rand in Metern, den jede Kachel über ihre Grenze hinaus mitbetrachtet,
## damit die Kanten benachbarter Kacheln sauber zusammenpassen.
const TILE_BORDER: float = 1.0
## Wartezeit in Sekunden, in der weitere Änderungen gesammelt werden.
const REBAKE_DELAY: float = 0.75

## Optionaler Bereich, der gerechnet wird. Ohne Volumen = automatisch aus
## der eingelesenen Kollisionsgeometrie.
@export var bake_bounds: AABB = AABB()

## [code]true[/code], sobald alle Kacheln mindestens einmal berechnet wurden.
var is_nav_ready: bool:
	get:
		return _is_nav_ready

var _is_nav_ready: bool = false
## Eingelesene Kollisionsgeometrie der gesamten Karte.
var _source: NavigationMeshSourceGeometryData3D
## Gesamtbereich, über den die Kacheln gelegt werden.
var _bounds: AABB
## Kachelkoordinate -> Kind-Region.
var _tiles: Dictionary[Vector2i, NavigationRegion3D] = {}
## Kacheln, die auf eine Berechnung warten (Reihenfolge = Abarbeitung).
var _queue: Array[Vector2i] = []
## Kacheln, die gerade im Hintergrund gerechnet werden.
var _baking: Dictionary[Vector2i, bool] = {}
## Kacheln, die während ihrer Berechnung erneut angefordert wurden.
var _dirty_while_baking: Dictionary[Vector2i, bool] = {}
## Kacheln, die noch nie fertig gerechnet wurden.
var _never_baked: Dictionary[Vector2i, bool] = {}
## Gesammelte Änderungsbereiche bis zum Ablauf des Zeitgebers.
var _pending_areas: Array[AABB] = []
## Beim nächsten Zeitgeber-Ablauf alles neu rechnen.
var _pending_full: bool = false
## Sammelt Anfragen und startet danach die Berechnung.
var _rebake_timer: Timer
## Höchstzahl gleichzeitig laufender Kachel-Berechnungen (ein Prozessorkern
## bleibt für das Spiel frei, mindestens aber 2).
var _max_parallel_bakes: int = maxi(2, OS.get_processor_count() - 1)


## Richtet den Zeitgeber ein, abonniert Kartenänderungen und startet die erste Berechnung.
func _ready() -> void:
	_rebake_timer = Timer.new()
	_rebake_timer.one_shot = true
	_rebake_timer.wait_time = REBAKE_DELAY
	_rebake_timer.timeout.connect(_on_rebake_timer)
	add_child(_rebake_timer)
	GameEvents.world_geometry_changed.connect(request_rebake)
	GameEvents.world_geometry_changed_at.connect(request_rebake_area)
	# Erst nach dem Aufbau der Szene einlesen, damit alle Kollisionskörper
	# (auch per Skript erzeugte Gelände-Kollision) bereits existieren.
	_initial_bake.call_deferred()


## Fordert eine vollständige Neuberechnung an (zusammengefasst über
## [constant REBAKE_DELAY] Sekunden).
func request_rebake() -> void:
	_pending_full = true
	_rebake_timer.start()


## Fordert die Neuberechnung aller Kacheln an, die [param area] berühren.
func request_rebake_area(area: AABB) -> void:
	_pending_areas.append(area)
	_rebake_timer.start()


## Anzahl der Kacheln (für Diagnose und Tests).
func get_tile_count() -> int:
	return _tiles.size()


## Liest die Geometrie ein, legt die Kacheln an und stellt alle in die Warteschlange.
func _initial_bake() -> void:
	_parse_source()
	_bounds = bake_bounds if bake_bounds.has_volume() else _source.get_bounds()
	var first := _tile_of(_bounds.position)
	var last := _tile_of(_last_point_of(_bounds))
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var coord := Vector2i(x, z)
			var region := NavigationRegion3D.new()
			region.name = "Tile_%d_%d" % [x, z]
			add_child(region)
			_tiles[coord] = region
			_never_baked[coord] = true
	_enqueue(_tiles.keys())


## Liest die Kollisionsgeometrie unter diesem Knoten (neu) ein.
func _parse_source() -> void:
	_source = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navigation_mesh, _source, self)


## Arbeitet die gesammelten Änderungsmeldungen ab.
func _on_rebake_timer() -> void:
	if _tiles.is_empty():
		return  # Erste Berechnung hat noch nicht begonnen; sie sieht die Änderung ohnehin.
	_parse_source()
	if _pending_full:
		_enqueue(_tiles.keys())
	else:
		var coords: Array[Vector2i] = []
		for area in _pending_areas:
			for coord in _tiles_touching(area):
				if not coords.has(coord):
					coords.append(coord)
		_enqueue(coords)
	_pending_full = false
	_pending_areas.clear()


## Stellt Kacheln in die Warteschlange und startet freie Berechnungen.
func _enqueue(coords: Array) -> void:
	for coord: Vector2i in coords:
		if _baking.has(coord):
			_dirty_while_baking[coord] = true
		elif not _queue.has(coord):
			_queue.append(coord)
	_start_next_bakes()


## Startet Berechnungen bis zur Höchstzahl gleichzeitiger Berechnungen.
func _start_next_bakes() -> void:
	while _baking.size() < _max_parallel_bakes and not _queue.is_empty():
		var coord: Vector2i = _queue.pop_front()
		var mesh := _tile_mesh(coord)
		_baking[coord] = true
		NavigationServer3D.bake_from_source_geometry_data_async(
			mesh, _source, _on_tile_baked.bind(coord, mesh))


## Kopie des Vorlage-Netzes, beschränkt auf eine Kachel.
func _tile_mesh(coord: Vector2i) -> NavigationMesh:
	var mesh: NavigationMesh = navigation_mesh.duplicate()
	# Der Backbereich ist um den Rand größer als die Kachel; border_size schneidet
	# genau diesen Rand wieder ab, sodass das Ergebnis exakt an der Kachelgrenze endet.
	var origin := Vector3(coord.x * TILE_SIZE - TILE_BORDER, _bounds.position.y - 1.0,
		coord.y * TILE_SIZE - TILE_BORDER)
	var size := Vector3(TILE_SIZE + 2.0 * TILE_BORDER, _bounds.size.y + 2.0, TILE_SIZE + 2.0 * TILE_BORDER)
	mesh.filter_baking_aabb = AABB(origin, size)
	mesh.border_size = TILE_BORDER
	# Die Berechnung rundet Radius (auf) und Stufenhöhe (ab) auf das Zellraster
	# und warnt sonst bei jeder Kachel. Das Runden vorab ändert nichts am
	# Ergebnis, vermeidet aber 121 Warnungen pro Durchlauf.
	mesh.agent_radius = ceilf(mesh.agent_radius / mesh.cell_size - 0.001) * mesh.cell_size
	mesh.agent_max_climb = floorf(mesh.agent_max_climb / mesh.cell_height + 0.001) * mesh.cell_height
	return mesh


## Rückruf (eventuell aus einem Hintergrund-Thread): im Hauptthread weiterarbeiten.
func _on_tile_baked(coord: Vector2i, mesh: NavigationMesh) -> void:
	_apply_tile.call_deferred(coord, mesh)


## Übernimmt das fertige Kachel-Netz und startet weitere Berechnungen.
func _apply_tile(coord: Vector2i, mesh: NavigationMesh) -> void:
	if not is_inside_tree():
		return
	_baking.erase(coord)
	_tiles[coord].navigation_mesh = mesh
	_never_baked.erase(coord)
	if _dirty_while_baking.has(coord):
		_dirty_while_baking.erase(coord)
		_queue.append(coord)
	_start_next_bakes()
	if not _is_nav_ready and _never_baked.is_empty():
		_is_nav_ready = true
		nav_ready.emit()
		GameEvents.navigation_ready.emit()


## Kachelkoordinate eines Weltpunkts (x/z).
func _tile_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE_SIZE), floori(point.z / TILE_SIZE))


## Liefert den letzten Punkt, der noch in [param box] liegt: knapp vor dem
## Ende, damit eine Karte bis genau 500 m nicht eine leere Kachelreihe
## dahinter bekommt (das Ende einer Box gehört zur nächsten Kachel).
static func _last_point_of(box: AABB) -> Vector3:
	return box.end - Vector3(0.001, 0.0, 0.001)


## Alle vorhandenen Kacheln, die [param area] (plus Rand) berühren.
func _tiles_touching(area: AABB) -> Array[Vector2i]:
	var grown := area.grow(TILE_BORDER)
	var first := _tile_of(grown.position)
	var last := _tile_of(_last_point_of(grown))
	var result: Array[Vector2i] = []
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var coord := Vector2i(x, z)
			if _tiles.has(coord):
				result.append(coord)
	return result
