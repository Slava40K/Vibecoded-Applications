class_name NavRegion
extends NavigationRegion3D
## Berechnet das Navigationsnetz (begehbare Fläche) im Hintergrund.
##
## Beim Start wird einmal gerechnet, danach erneut, sobald
## [signal GameEvents.world_geometry_changed] eintrifft (Entwurfsmuster
## [b]Observer[/b]). Mehrere Änderungen kurz hintereinander werden über
## einen Zeitgeber zu einer einzigen Neuberechnung zusammengefasst.

## Wird einmal gesendet, wenn das Netz zum ersten Mal fertig ist.
signal nav_ready

## Wartezeit in Sekunden, in der weitere Änderungen gesammelt werden.
const REBAKE_DELAY: float = 0.75

## [code]true[/code], sobald das Netz mindestens einmal berechnet wurde.
var is_nav_ready: bool:
	get:
		return _is_nav_ready

var _is_nav_ready: bool = false
## Während einer laufenden Berechnung kam eine neue Anfrage herein.
var _rebake_pending: bool = false
## Sammelt Anfragen und startet danach die Berechnung.
var _rebake_timer: Timer


## Richtet den Zeitgeber ein, abonniert Kartenänderungen und startet die erste Berechnung.
func _ready() -> void:
	_rebake_timer = Timer.new()
	_rebake_timer.one_shot = true
	_rebake_timer.wait_time = REBAKE_DELAY
	_rebake_timer.timeout.connect(_start_bake)
	add_child(_rebake_timer)
	bake_finished.connect(_on_bake_finished)
	GameEvents.world_geometry_changed.connect(request_rebake)
	_start_bake()


## Fordert eine Neuberechnung an. Anfragen innerhalb von
## [constant REBAKE_DELAY] Sekunden werden zusammengefasst.
func request_rebake() -> void:
	_rebake_timer.start()


## Startet die Berechnung im Hintergrund oder merkt sie vor, falls gerade gerechnet wird.
func _start_bake() -> void:
	if is_baking():
		_rebake_pending = true
		return
	bake_navigation_mesh(true)


## Meldet die erste Fertigstellung und arbeitet vorgemerkte Anfragen ab.
func _on_bake_finished() -> void:
	if not _is_nav_ready:
		_is_nav_ready = true
		nav_ready.emit()
		GameEvents.navigation_ready.emit()
	if _rebake_pending:
		_rebake_pending = false
		_start_bake()
