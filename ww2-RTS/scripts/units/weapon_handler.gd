class_name WeaponHandler
extends RefCounted
## Zustand der Waffe eines einzelnen Soldaten: Patronen, Nachladen,
## Schussabstand und Feuerstöße.
##
## Entwurfsmuster: extrinsischer Zustand zum [b]Flyweight[/b] [WeaponData].
## Die Kenndaten der Waffe sind geteilt, dieser Zustand gehört dem Soldaten.
## Munitionsvorrat ist im Prototyp unbegrenzt; nur das Magazin zählt.

## Nachladen hat begonnen.
signal reload_started
## Nachladen ist fertig.
signal reload_finished

## Geteilte Waffendaten.
var _weapon: WeaponData
## Patronen im Magazin.
var _rounds: int
## Restzeit bis zum nächsten möglichen Schuss (s).
var _cooldown: float = 0.0
## Restzeit des Nachladens (s), 0 = lädt nicht.
var _reload_left: float = 0.0
## Verbleibende Schüsse im aktuellen Feuerstoß.
var _burst_left: int = 0
## Zufallsgenerator für die Länge der Feuerstöße.
var _rng: RandomNumberGenerator
## Gesamtzahl abgegebener Schüsse (für Leuchtspuren).
var _shots_fired: int = 0


## Erzeugt den Zustand für [param weapon] mit vollem Magazin.
func _init(weapon: WeaponData, rng: RandomNumberGenerator) -> void:
	_weapon = weapon
	_rng = rng
	_rounds = weapon.magazine_size
	_start_burst()


## Lässt die Zeit um [param delta] Sekunden fortschreiten.
func update(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_reload_left = 0.0
			_rounds = _weapon.magazine_size
			reload_finished.emit()


## Liefert [code]true[/code], wenn jetzt ein Schuss möglich ist.
func can_fire() -> bool:
	return _cooldown <= 0.0 and _reload_left <= 0.0 and _rounds > 0


## Verbraucht eine Patrone und plant den nächsten Schuss. Liefert die
## laufende Nummer des Schusses. Ist das Magazin leer, wird nachgeladen.
func consume_round() -> int:
	_rounds -= 1
	_shots_fired += 1
	_burst_left -= 1
	_cooldown = _weapon.fire_interval
	if _burst_left <= 0:
		_cooldown += _weapon.burst_pause
		_start_burst()
	if _rounds <= 0:
		reload()
	return _shots_fired


## Beginnt das Nachladen (falls nicht schon geladen wird).
func reload() -> void:
	if _reload_left > 0.0:
		return
	_reload_left = _weapon.reload_time
	reload_started.emit()


## Liefert [code]true[/code], solange nachgeladen wird.
func is_reloading() -> bool:
	return _reload_left > 0.0


## Liefert die Patronen im Magazin.
func get_rounds() -> int:
	return _rounds


## Bricht den laufenden Feuerstoß ab (z. B. bei Zielwechsel).
func interrupt_burst() -> void:
	_start_burst()


## Würfelt die Länge des nächsten Feuerstoßes.
func _start_burst() -> void:
	_burst_left = _rng.randi_range(_weapon.burst_min, _weapon.burst_max)
