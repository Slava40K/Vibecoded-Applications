@abstract
class_name EngineeringWork
extends Node3D
## Pionierarbeit eines Trupps an einem Ort (Feldstellung bauen, Hindernisse
## räumen).
##
## Entwurfsmuster: [b]Template Method[/b]. Der Ablauf ist fest: Die Arbeit
## schreitet nur voran, solange mindestens ein Soldat des Trupps lebt, in
## [constant WORK_RADIUS] steht und sich nicht bewegt. Ist [member duration]
## erreicht, ruft sie [method _complete] auf und verschwindet. Ist niemand
## mehr in der Nähe ([constant ABANDON_TIME] lang) oder der Trupp gefallen,
## wird sie abgebrochen. Unterklassen: [FortificationSite], [ObstacleClearing].

## Fortschritt geändert (0–1).
signal progress_changed(progress: float)
## Arbeit fertig.
signal completed
## Arbeit abgebrochen.
signal abandoned

## Höchstabstand (m) eines arbeitenden Soldaten vom Arbeitsort.
const WORK_RADIUS: float = 12.0
## Nach so vielen Sekunden ohne Arbeiter wird abgebrochen.
const ABANDON_TIME: float = 8.0

## Arbeitszeit in Sekunden (ein Soldat genügt; mehr beschleunigen nicht).
var duration: float = 10.0

## Der arbeitende Trupp.
var _squad: Squad
## Fortschritt 0–1.
var _progress: float = 0.0
## Zeit ohne Arbeiter (s).
var _idle: float = 0.0
## Anzeige über dem Arbeitsort (nur für eigene Trupps).
var _label: Label3D


## Erzeugt die Arbeit für [param squad].
func _init(squad: Squad) -> void:
	_squad = squad


## Baut die Anzeige.
func _ready() -> void:
	if is_instance_valid(_squad) and _squad.is_player_controlled():
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.font_size = 48
		_label.pixel_size = 0.01
		_label.outline_size = 10
		_label.position = Vector3.UP * 2.5
		add_child(_label)
	_update_label()


## Liefert den Fortschritt (0–1).
func get_progress() -> float:
	return _progress


## Liefert den arbeitenden Trupp.
func get_squad() -> Squad:
	return _squad


## Bricht die Arbeit ab.
func cancel() -> void:
	abandoned.emit()
	queue_free()


## Ein Arbeitsschritt.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_squad) or _squad.get_alive_strength() == 0:
		cancel()
		return
	if _has_worker():
		_idle = 0.0
		_progress = minf(1.0, _progress + delta / maxf(duration, 0.01))
		progress_changed.emit(_progress)
		_update_progress_visual()
		_update_label()
		if _progress >= 1.0:
			_complete()
			completed.emit()
			queue_free()
	else:
		_idle += delta
		if _idle >= ABANDON_TIME:
			cancel()


## Liefert [code]true[/code], wenn ein Soldat des Trupps nahe und unbewegt ist.
func _has_worker() -> bool:
	for soldier in _squad.alive_soldiers():
		if not soldier.is_moving() and soldier.global_position.distance_to(global_position) <= WORK_RADIUS:
			return true
	return false


## Schreibt den Fortschritt in die Anzeige.
func _update_label() -> void:
	if _label:
		_label.text = "%s %d %%" % [_get_title(), int(_progress * 100.0)]


## Liefert den Namen der Arbeit für die Anzeige.
@abstract func _get_title() -> String


## Zeigt den Fortschritt im Gelände (optional).
func _update_progress_visual() -> void:
	pass


## Führt die fertige Arbeit aus.
@abstract func _complete() -> void
