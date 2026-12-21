@tool
class_name TankVisual
extends Node3D
## Sichtbares Modell eines Panzers mit drehbarem Turm, schwenkbarem Rohr und
## laufenden Ketten (Graphics-Modelling).
##
## Der Knoten ist reine Optik ohne Kollision und ohne Spiellogik, vergleichbar
## mit [code]SoldierModel[/code]. Er setzt sich beim Start aus den geteilten
## Bauteilen der [TankMeshLibrary] zusammen und legt dafür diese Kinder an
## (sie werden nicht in der Szene gespeichert):
## [codeblock]
## Hull (MeshInstance3D)         Wanne, Laufwerk, Anbauteile
## TrackLeft, TrackRight         Ketten
## BowMg (Marker3D)              Mündung des Bug-MGs
## Turret (Node3D)               dreht um y
##   TurretMesh
##   Gun (Node3D)                schwenkt um x (Schildzapfen)
##     Mantlet, Barrel           Blende; das Rohr läuft beim Schuss zurück
##     Muzzle (Marker3D)         Mündung der Kanone
##     CoaxMuzzle (Marker3D)     Mündung des achsparallelen MGs
## Fire (TankFire)               Brand, nur nach [method ignite]
## [/codeblock]
## Der Panzer schaut nach −Z, der Ursprung liegt am Boden unter der Wannenmitte.
##
## Schnittstelle für die Spiellogik (Vorschlag, siehe PANZER_MODELLE.md):
## [method build], [method set_turret_yaw], [method set_gun_elevation],
## [method aim_at], [method aim_angles_to], [method set_track_travel],
## [method play_fire], [method play_mg_fire], [method ignite],
## [method extinguish], [method get_muzzle_position], [method get_muzzle_direction],
## [method get_trunnion_position], [method get_coax_muzzle_position],
## [method get_bow_mg_position], [method get_blueprint].
##
## Das Mündungsfeuer ([TankMuzzleBlast]) und der Brand ([TankFire]) sind
## eigene Klassen; dieser Knoten setzt sie nur an die richtige Stelle.

## Wird nach jedem (Neu-)Aufbau gesendet.
signal rebuilt

## Neigung des verrutschten Turms eines Wracks (Grad).
const WRECK_TURRET_TILT: float = 4.0
## Dauer von Rücklauf und Vorlauf des Rohrs in Sekunden.
const RECOIL_BACK_TIME: float = 0.05
const RECOIL_RETURN_TIME: float = 0.45
## Brandherde eines Wracks: Breite und Höhe der Flammen über dem Motor, der
## zwei kleineren Flammen daneben (mit ihrem Versatz) und in der Turmluke (Meter).
const FIRE_ENGINE_SIZE: Vector2 = Vector2(1.7, 2.9)
const FIRE_SIDE_SIZE: Vector2 = Vector2(1.1, 1.8)
const FIRE_SIDE_OFFSET: Vector3 = Vector3(0.5, -0.05, 0.4)
const FIRE_HATCH_SIZE: Vector2 = Vector2(0.95, 2.2)

## Panzertyp.
@export var kind: TankBlueprint.Kind = TankBlueprint.Kind.T34:
	set(value):
		kind = value
		_rebuild_if_ready()
## Ausführung (Anbauteile, Schäden an den Kettenblechen): 0 bis
## [constant TankMeshBuilder.VARIANTS] − 1, oder −1 = aus der Position wählen.
@export_range(-1, 2) var variant: int = -1:
	set(value):
		variant = value
		_rebuild_if_ready()
## Ausgebranntes Wrack statt fahrbereitem Panzer (als Kulisse).
@export var wrecked: bool = false:
	set(value):
		wrecked = value
		_rebuild_if_ready()
## Das Modell brennt von Anfang an (für Wracks als Kulisse); im Spiel zündet
## [method ignite] das Feuer. Im Editor ist der Brand nicht zu sehen.
@export var burning: bool = false:
	set(value):
		burning = value
		_apply_burning()
## Drehung des Turms gegenüber der Wanne in Grad (0 = nach vorn, positiv = nach links).
@export_range(-180.0, 180.0, 0.5) var turret_yaw_degrees: float = 0.0:
	set(value):
		turret_yaw_degrees = value
		_apply_pose()
## Rohrstellung in Grad (positiv = nach oben); wird auf die Grenzen des Typs begrenzt.
@export_range(-15.0, 35.0, 0.5) var gun_elevation_degrees: float = 0.0:
	set(value):
		gun_elevation_degrees = value
		_apply_pose()

## Bauteile des gezeigten Panzers (geteilt, nicht verändern).
var _parts: TankParts
## Tatsächlich gewählte Ausführung.
var _chosen_variant: int = 0
## Kinder (siehe Klassenbeschreibung).
var _hull: MeshInstance3D
var _track_left: MeshInstance3D
var _track_right: MeshInstance3D
var _turret: Node3D
var _turret_mesh: MeshInstance3D
var _gun: Node3D
var _mantlet: MeshInstance3D
var _barrel: MeshInstance3D
var _muzzle: Marker3D
var _coax_muzzle: Marker3D
var _bow_mg: Marker3D
## Zurückgelegter Weg der linken (x) und rechten (y) Kette in Metern.
var _track_travel: Vector2 = Vector2.ZERO
## Laufender Rücklauf des Rohrs.
var _recoil: Tween
## Brand des Panzers oder [code]null[/code], solange er nie gebrannt hat.
var _fire: TankFire


## Baut das Modell beim Betreten der Szene.
func _ready() -> void:
	rebuild()
	_apply_burning()


## Stellt Typ, Ausführung und Zustand auf einmal ein und baut das Modell neu.
func build(tank_kind: TankBlueprint.Kind, tank_variant: int = -1, is_wrecked: bool = false) -> void:
	kind = tank_kind
	variant = tank_variant
	wrecked = is_wrecked
	if not is_node_ready():
		rebuild()


## Holt die Bauteile aus der [TankMeshLibrary] und setzt den Panzer zusammen.
func rebuild() -> void:
	_ensure_nodes()
	_chosen_variant = variant
	if variant < 0:
		_chosen_variant = TankMeshLibrary.choose_variant(global_position if is_inside_tree() else position)
	_parts = TankMeshLibrary.get_parts(kind, _chosen_variant, wrecked)
	var bp := _parts.blueprint
	_hull.mesh = _parts.hull
	_turret.position = bp.turret_pivot
	_turret_mesh.mesh = _parts.turret
	_gun.position = bp.gun_pivot
	_mantlet.mesh = _parts.mantlet
	_barrel.mesh = _parts.barrel
	_barrel.position = Vector3.ZERO
	_muzzle.position = bp.muzzle_local()
	_coax_muzzle.position = _parts.coax_muzzle
	_bow_mg.position = _parts.bow_mg_muzzle
	_track_left.position = Vector3(-bp.track_center, 0.0, 0.0)
	_track_right.position = Vector3(bp.track_center, 0.0, 0.0)
	_apply_pose()
	_apply_tracks()
	_place_fire_seats()
	rebuilt.emit()


## Liefert den Bauplan des gezeigten Typs (Maße, Drehpunkte, Grenzen).
func get_blueprint() -> TankBlueprint:
	return TankBlueprint.for_kind(kind)


## Liefert die gewählte Ausführung (0 … [constant TankMeshBuilder.VARIANTS] − 1).
func get_variant() -> int:
	return _chosen_variant


## Liefert die Zahl der Dreiecke des ganzen Panzers.
func get_triangle_count() -> int:
	return _parts.triangle_count if _parts else 0


## Dreht den Turm gegenüber der Wanne (Bogenmaß; 0 = nach vorn, positiv = nach links).
func set_turret_yaw(radians: float) -> void:
	turret_yaw_degrees = rad_to_deg(wrapf(radians, -PI, PI))


## Liefert die Drehung des Turms gegenüber der Wanne im Bogenmaß.
func get_turret_yaw() -> float:
	return deg_to_rad(turret_yaw_degrees)


## Hebt oder senkt das Rohr (Bogenmaß, positiv = nach oben). Der Wert wird auf
## [member TankBlueprint.elevation_min] bis [member TankBlueprint.elevation_max] begrenzt.
func set_gun_elevation(radians: float) -> void:
	var bp := get_blueprint()
	gun_elevation_degrees = clampf(rad_to_deg(radians), bp.elevation_min, bp.elevation_max)


## Liefert die Rohrstellung im Bogenmaß (nach der Begrenzung).
func get_gun_elevation() -> float:
	var bp := get_blueprint()
	return deg_to_rad(clampf(gun_elevation_degrees, bp.elevation_min, bp.elevation_max))


## Richtet Turm und Rohr sofort auf den Punkt [param target] (Weltkoordinaten).
## Liefert [code]false[/code], wenn das Ziel außerhalb des Höhenrichtbereichs
## liegt (das Rohr bleibt dann am Anschlag). Wie schnell der Turm schwenkt,
## entscheidet die Spiellogik: sie kann stattdessen [method set_turret_yaw]
## schrittweise aufrufen.
func aim_at(target: Vector3) -> bool:
	var bp := get_blueprint()
	var angles := aim_angles_to(target)
	set_turret_yaw(angles.x)
	set_gun_elevation(angles.y)
	var wanted := rad_to_deg(angles.y)
	return wanted >= bp.elevation_min and wanted <= bp.elevation_max


## Liefert, wie Turm und Rohr stehen müssten, um auf den Punkt [param target]
## (Weltkoordinaten) zu zeigen: [code]x[/code] = Turmdrehung, [code]y[/code] =
## Rohrerhöhung, beide im Bogenmaß und unbegrenzt. Die Spiellogik fährt diese
## Winkel mit ihrer Richtgeschwindigkeit an ([method set_turret_yaw],
## [method set_gun_elevation]).
func aim_angles_to(target: Vector3) -> Vector2:
	var bp := get_blueprint()
	var local := to_local(target) - bp.turret_pivot
	var reach := maxf(Vector2(local.x, local.z).length() + bp.gun_pivot.z, 0.01)
	return Vector2(atan2(-local.x, -local.z), atan2(local.y - bp.gun_pivot.y, reach))


## Stellt die Ketten nach dem zurückgelegten Weg in Metern (links, rechts;
## vorwärts wächst der Wert). Beim Wenden auf der Stelle laufen sie gegenläufig.
func set_track_travel(left: float, right: float) -> void:
	_track_travel = Vector2(left, right)
	_apply_tracks()


## Liefert den Weg beider Ketten in Metern (links, rechts) aus
## [method set_track_travel].
func get_track_travel() -> Vector2:
	return _track_travel


## Spielt den Schuss der Kanone: Rücklauf des Rohrs und Mündungsfeuer (kein Ton).
func play_fire() -> void:
	if wrecked or _barrel == null:
		return
	if is_inside_tree():
		var bp := get_blueprint()
		_muzzle.add_child(TankMuzzleBlast.for_cannon(bp.caliber, bp.muzzle_brake))
	if _recoil and _recoil.is_valid():
		_recoil.kill()
	_recoil = create_tween()
	_recoil.tween_property(_barrel, ^"position:z", get_blueprint().recoil, RECOIL_BACK_TIME)
	_recoil.tween_property(_barrel, ^"position:z", 0.0, RECOIL_RETURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Zeigt das kleine Mündungsfeuer eines MGs: [param coaxial] wahr = das
## achsparallele MG neben der Kanone, sonst das Bug-MG.
func play_mg_fire(coaxial: bool) -> void:
	var marker := _coax_muzzle if coaxial else _bow_mg
	if wrecked or marker == null or not is_inside_tree():
		return
	marker.add_child(TankMuzzleBlast.for_machine_gun())


## Setzt den Panzer in Brand: Flammen über dem Motor und aus der Turmluke,
## Rauchsäule, Funken und Licht ([TankFire]). [param burn_time] und
## [param smolder_time] in Sekunden ersetzen die Vorgaben, wenn sie nicht
## negativ sind. Liefert den Brand oder [code]null[/code] (im Editor und
## außerhalb der Szene).
func ignite(burn_time: float = -1.0, smolder_time: float = -1.0) -> TankFire:
	if Engine.is_editor_hint() or not is_inside_tree() or _parts == null:
		return null
	if _fire == null:
		_fire = TankFire.new()
		add_child(_fire)
		_place_fire_seats()
	_fire.ignite(burn_time, smolder_time)
	return _fire


## Löscht den Brand sofort.
func extinguish() -> void:
	if _fire:
		_fire.extinguish()


## Liefert [code]true[/code], solange Flammen aus dem Panzer schlagen.
func is_burning() -> bool:
	return _fire != null and _fire.is_burning()


## Liefert den Brand oder [code]null[/code], wenn der Panzer nie gebrannt hat.
func get_fire() -> TankFire:
	return _fire


## Liefert die Mündung in Weltkoordinaten (für Mündungsfeuer und Geschossbahn).
func get_muzzle_position() -> Vector3:
	if _muzzle == null:
		return global_position if is_inside_tree() else position
	return _muzzle.global_position if is_inside_tree() else _turret.transform * (_gun.transform * _muzzle.position)


## Liefert die Schussrichtung in Weltkoordinaten (Einheitsvektor).
func get_muzzle_direction() -> Vector3:
	if _gun == null or not is_inside_tree():
		return Vector3.FORWARD
	return -_gun.global_basis.z.normalized()


## Liefert den Schildzapfen in Weltkoordinaten: den Punkt, um den das Rohr
## schwenkt. Von hier prüft die Spiellogik die Schusslinie.
func get_trunnion_position() -> Vector3:
	if _gun == null or not is_inside_tree():
		return global_position if is_inside_tree() else position
	return _gun.global_position


## Liefert die Mündung des achsparallelen MGs in Weltkoordinaten. Es schießt
## in dieselbe Richtung wie die Kanone ([method get_muzzle_direction]).
func get_coax_muzzle_position() -> Vector3:
	if _coax_muzzle == null or not is_inside_tree():
		return get_muzzle_position()
	return _coax_muzzle.global_position


## Liefert die Mündung des Bug-MGs in Weltkoordinaten. Es sitzt fest in der
## Wanne; seinen Schwenkbereich kennt die Spiellogik.
func get_bow_mg_position() -> Vector3:
	if _bow_mg == null or not is_inside_tree():
		return global_position if is_inside_tree() else position
	return _bow_mg.global_position


## Baut neu, sobald der Knoten in der Szene steht (für die Setter der Exporte).
func _rebuild_if_ready() -> void:
	if is_node_ready():
		rebuild()


## Legt die Kinder an, falls es sie noch nicht gibt.
func _ensure_nodes() -> void:
	if _hull != null:
		return
	_hull = _add_mesh(self, "Hull")
	_track_left = _add_mesh(self, "TrackLeft")
	_track_right = _add_mesh(self, "TrackRight")
	_turret = Node3D.new()
	_turret.name = "Turret"
	add_child(_turret)
	_turret_mesh = _add_mesh(_turret, "TurretMesh")
	_gun = Node3D.new()
	_gun.name = "Gun"
	_turret.add_child(_gun)
	_mantlet = _add_mesh(_gun, "Mantlet")
	_barrel = _add_mesh(_gun, "Barrel")
	_muzzle = _add_marker(_gun, "Muzzle")
	_coax_muzzle = _add_marker(_gun, "CoaxMuzzle")
	_bow_mg = _add_marker(self, "BowMg")


## Hängt ein leeres Mesh-Kind mit dem Namen [param node_name] an [param parent].
func _add_mesh(parent: Node, node_name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	parent.add_child(instance)
	return instance


## Hängt eine Markierung mit dem Namen [param node_name] an [param parent].
func _add_marker(parent: Node, node_name: String) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = node_name
	parent.add_child(marker)
	return marker


## Zündet oder löscht den Brand nach [member burning] (nicht im Editor).
func _apply_burning() -> void:
	if not is_node_ready() or Engine.is_editor_hint():
		return
	if burning:
		ignite()
	else:
		extinguish()


## Setzt die Brandherde an Motorabdeckung und Turmluke des gezeigten Modells.
func _place_fire_seats() -> void:
	if _fire == null or _parts == null:
		return
	var bp := _parts.blueprint
	_fire.clear_seats()
	_fire.add_seat(bp.engine_deck, FIRE_ENGINE_SIZE.x, FIRE_ENGINE_SIZE.y)
	_fire.add_seat(bp.engine_deck + FIRE_SIDE_OFFSET, FIRE_SIDE_SIZE.x, FIRE_SIDE_SIZE.y)
	_fire.add_seat(bp.engine_deck + FIRE_SIDE_OFFSET * Vector3(-1.2, 1.0, -0.6), FIRE_SIDE_SIZE.x * 0.85, FIRE_SIDE_SIZE.y * 0.8)
	_fire.add_seat(_turret.transform * bp.turret_hatch, FIRE_HATCH_SIZE.x, FIRE_HATCH_SIZE.y)


## Überträgt Turmdrehung und Rohrstellung auf die Knoten. Ein Wrack bleibt in
## seiner Ruhelage: Turm verdreht und verrutscht, Rohr gesenkt.
func _apply_pose() -> void:
	if _turret == null or _parts == null:
		return
	if wrecked:
		_turret.rotation = Vector3(0.0, _parts.rest_turret_yaw, deg_to_rad(WRECK_TURRET_TILT))
		_gun.rotation = Vector3(_parts.rest_gun_elevation, 0.0, 0.0)
		return
	_turret.rotation = Vector3(0.0, deg_to_rad(turret_yaw_degrees), 0.0)
	_gun.rotation = Vector3(get_gun_elevation(), 0.0, 0.0)


## Wählt für beide Ketten die Phase, die zum zurückgelegten Weg passt. Am
## Wrack ist die linke Kette abgeworfen.
func _apply_tracks() -> void:
	if _track_left == null or _parts == null:
		return
	_track_right.mesh = _phase_mesh(_track_travel.y)
	_track_left.mesh = _parts.track_broken if wrecked and _parts.track_broken else _phase_mesh(_track_travel.x)


## Liefert das Ketten-Mesh für den Weg [param travel] in Metern.
func _phase_mesh(travel: float) -> ArrayMesh:
	var phases := _parts.track_phases
	if phases.is_empty():
		return null
	var index := int(floor(fposmod(travel / maxf(_parts.track_pitch, 0.01), 1.0) * float(phases.size())))
	return phases[clampi(index, 0, phases.size() - 1)]
