class_name NavRegion
extends NavigationRegion3D
## Berechnet das Navigationsnetz (begehbare Fläche) beim Start im Hintergrund
## und erneut, wenn sich die Karte ändert (z. B. umgestürzte Bäume oder Zäune).

signal nav_ready

var is_nav_ready: bool = false
var _rebake_pending: bool = false
var _rebake_timer: Timer


func _ready() -> void:
	add_to_group(&"nav_regions")
	_rebake_timer = Timer.new()
	_rebake_timer.one_shot = true
	_rebake_timer.wait_time = 0.75
	_rebake_timer.timeout.connect(_start_bake)
	add_child(_rebake_timer)
	bake_finished.connect(_on_bake_finished)
	_start_bake()


## Mehrere Anfragen kurz hintereinander werden zu einer Neuberechnung zusammengefasst.
func request_rebake() -> void:
	_rebake_timer.start()


func _start_bake() -> void:
	if is_baking():
		_rebake_pending = true
		return
	bake_navigation_mesh(true)


func _on_bake_finished() -> void:
	if not is_nav_ready:
		is_nav_ready = true
		nav_ready.emit()
	if _rebake_pending:
		_rebake_pending = false
		_start_bake()
