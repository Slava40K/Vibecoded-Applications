class_name AtGunFireControl
extends RefCounted
## Feuerleitung einer Panzerabwehrkanone: Ziel suchen, richten, anvisieren,
## feuern, nachladen.
##
## Der Ablauf ist derselbe wie bei der Kanone eines Panzers
## ([TankWeaponStation], [TankMainGun]) und nutzt dieselben Bausteine: die
## Kenndaten der Kanone ([TankGunData]), den Zustand der Waffe
## ([WeaponHandler]), die Granate im Flug ([TankShell]) und ihre Wirkung
## ([ShellEffect], Strategy).
##
## Munition nach Ziel:
## - [b]Panzer[/b]: Panzergranate. Trefferwurf nach Entfernung
##   ([method TankGunData.vehicle_hit_chance]), dann entscheidet die Panzerung
##   ([ShellPenetratorEffect], [method Tank.receive_shell]). Ein Fehlschuss
##   fliegt knapp vorbei.
## - [b]Soldaten[/b]: Sprenggranate auf den Boden beim Ziel, mit Streuung
##   ([method TankGunData.spread_at]). Nicht auf zu nahe Ziele und nicht
##   neben eigene Soldaten.
##
## Welches Ziel bekämpft wird, entscheidet der [AtGunTargetSelector]
## (Vorgabe: Panzer zuerst, [ArmorFirstTargetSelector]).

## Das Ziel hat gewechselt ([code]null[/code] = kein Ziel).
signal target_changed(target: Node3D)
## Eine Granate wurde abgefeuert und schlägt bei [param impact] ein.
signal shell_fired(impact: Vector3)

## Abstand der Zielsuche in Sekunden.
const SCAN_INTERVAL: float = 0.5
## Grundzeit zum Anvisieren eines neuen Ziels und zufälliger Zuschlag (s).
const AIM_TIME_BASE: float = 0.7
const AIM_TIME_RANDOM: float = 0.6
## Die Streuung der Sprenggranate ist in Schussrichtung um diesen Faktor
## größer als zur Seite (flache Flugbahn: zu kurz oder zu weit).
const RANGE_STRETCH: float = 1.8
## So weit (m) wird die Flugbahn über den Zielpunkt hinaus geprüft, damit die
## Granate den Boden dort sicher findet.
const GROUND_PROBE: float = 4.0
## Eigene Soldaten näher als dieser Anteil des Splitterradius am Ziel
## verhindern den Schuss mit der Sprenggranate.
const FRIEND_SAFETY: float = 0.6
## Nach so vielen Sekunden ohne Ziel fährt das Geschütz in die Ruhelage.
const REST_DELAY: float = 4.0

## Das Geschütz, zu dem die Feuerleitung gehört.
var _owner: AntiTankGun
## Kenndaten der Kanone (Flyweight).
var _gun: TankGunData
## Zustand der Waffe (geladen, Nachladen).
var _handler: WeaponHandler
## Zielwahl-Strategie.
var _selector: AtGunTargetSelector
## Zufallsgenerator.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Aktuelles Ziel oder [code]null[/code]. Untypisiert, weil das Ziel jederzeit
## gelöscht werden kann (siehe [method CombatTarget.is_alive]).
var _target: Variant = null
## Restzeit bis zur nächsten Zielsuche (s).
var _scan_left: float
## Restzeit des Anvisierens (s).
var _aim_left: float = 0.0
## Zeit ohne Ziel (s).
var _idle_time: float = 0.0
## Zahl der abgefeuerten Granaten.
var _shots: int = 0


## Erzeugt die Feuerleitung von [param owner] mit der Kanone [param gun] und
## der Zielwahl [param selector].
func _init(owner: AntiTankGun, gun: TankGunData, selector: AtGunTargetSelector) -> void:
	_owner = owner
	_gun = gun
	_selector = selector
	_rng.randomize()
	_handler = WeaponHandler.new(gun.weapon, _rng)
	_scan_left = _rng.randf_range(0.0, SCAN_INTERVAL)  # Suchen über die Geschütze verteilen


## Ersetzt die Zielwahl durch [param selector].
func set_selector(selector: AtGunTargetSelector) -> void:
	_selector = selector


## Legt den Startwert des Zufalls fest (für Tests).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Ein Schritt der Feuerleitung. [param may_engage] = das Geschütz darf
## feuern (bedient, kein Feuerverbot). [param reload_factor] streckt die
## Ladezeit (1 = volle Bedienung).
func update(delta: float, may_engage: bool, reload_factor: float = 1.0) -> void:
	_handler.update(delta / maxf(reload_factor, 0.01))
	if not may_engage:
		_set_target(null)
		return
	_scan_left -= delta
	var lost := _target != null and not CombatTarget.is_alive(_target)
	if _scan_left <= 0.0 or lost:
		_scan_left = SCAN_INTERVAL
		_set_target(_selector.select(_owner))
	if _target == null:
		_stand_by(delta)
		return
	_idle_time = 0.0
	var target := _target as Node3D
	var laid := _owner.get_mount().aim_towards(CombatTarget.aim_point_of(target), delta)
	_aim_left -= delta
	if laid and _aim_left <= 0.0 and _handler.can_fire() and may_fire_at(target):
		_handler.consume_round()
		_fire_at(target)


## Liefert das aktuelle Ziel ([Soldier] oder [Tank]) oder [code]null[/code].
func get_target() -> Node3D:
	return _target as Node3D if CombatTarget.is_alive(_target) else null


## Liefert den Zustand der Waffe (geladen, Nachladen).
func get_weapon_handler() -> WeaponHandler:
	return _handler


## Liefert die Zahl der bisher abgefeuerten Granaten.
func get_shot_count() -> int:
	return _shots


## Beendet den Kampf (Feuerverbot, keine Bedienung).
func stop() -> void:
	_set_target(null)


## Letzte Prüfung vor dem Schuss: Panzer immer; Soldaten nur, wenn sie nicht
## zu nah am Geschütz stehen und keine eigenen Soldaten im Splitterbereich sind.
func may_fire_at(target: Node3D) -> bool:
	if target is Tank:
		return true
	var point := target.global_position
	if _owner.global_position.distance_to(point) < _gun.min_blast_range:
		return false
	return not _friends_near(point, _gun.blast.wound_radius * FRIEND_SAFETY)


## Ohne Ziel fährt das Geschütz nach einer Weile in die Ruhelage zurück.
func _stand_by(delta: float) -> void:
	_idle_time += delta
	if _idle_time >= REST_DELAY:
		_owner.get_mount().return_to_rest(delta)


## Feuert eine Granate: Panzergranate auf Panzer, Sprenggranate auf Soldaten.
func _fire_at(target: Node3D) -> void:
	var visual := _owner.get_visual()
	var muzzle := visual.get_muzzle_position()
	visual.play_fire()
	_shots += 1
	if target is Tank:
		_fire_armor_piercing(target as Tank, muzzle)
	else:
		_fire_high_explosive(target as Soldier, muzzle)


## Sprenggranate auf den Boden bei [param target], mit Streuung.
func _fire_high_explosive(target: Soldier, muzzle: Vector3) -> void:
	var aim := target.global_position
	var along := aim - muzzle
	along.y = 0.0
	along = along.normalized() if along.length_squared() > 0.0001 else Vector3.FORWARD
	var across := along.cross(Vector3.UP)
	var radius := _gun.spread_at(muzzle.distance_to(aim)) * sqrt(_rng.randf())
	var angle := _rng.randf_range(0.0, TAU)
	var burst := aim + along * cos(angle) * radius * RANGE_STRETCH + across * sin(angle) * radius
	var direction := (burst - muzzle).normalized()
	var impact := _owner.get_shot_resolver().first_impact(_owner.get_visual().get_trunnion_position(),
			burst + direction * GROUND_PROBE, _owner.get_clear_radius(), 0.0)
	var point := impact.position if impact.is_hit else burst
	_launch(muzzle, point, ShellBlastEffect.new(_gun.blast, _rng))


## Panzergranate auf [param target]: Trefferwurf, dann entscheidet die Panzerung.
func _fire_armor_piercing(target: Tank, muzzle: Vector3) -> void:
	var resolver := _owner.get_shot_resolver()
	var aim := target.get_aim_point()
	var hits := _rng.randf() < _gun.vehicle_hit_chance(muzzle.distance_to(aim))
	var end_point := aim if hits else resolver.miss_point(muzzle, aim)
	var impact := resolver.first_impact(_owner.get_visual().get_trunnion_position(), end_point,
			_owner.get_clear_radius(), target.get_bounding_radius() if hits else 0.0)
	if impact.is_hit:
		_launch(muzzle, impact.position, ShellImpactEffect.new(impact.collider))
	elif hits:
		_launch(muzzle, aim, ShellPenetratorEffect.new(target, _gun.penetration))
	else:
		_launch(muzzle, end_point, null)  # fliegt ins Leere


## Meldet den Schuss und schickt die Granate mit der Wirkung [param effect]
## von [param muzzle] nach [param point].
func _launch(muzzle: Vector3, point: Vector3, effect: ShellEffect) -> void:
	var direction := (point - muzzle).normalized()
	GameEvents.shot_fired.emit(_gun.id, muzzle, direction, _owner.get_faction())
	GameEvents.bullet_path.emit(muzzle, point, _gun.id, true)
	TankShell.launch(_owner.get_parent(), muzzle, point, _gun.flight_time(muzzle.distance_to(point)), effect)
	shell_fired.emit(point)


## Liefert [code]true[/code], wenn ein lebender Soldat der eigenen Partei
## näher als [param radius] Meter an [param point] steht.
func _friends_near(point: Vector3, radius: float) -> bool:
	for squad in SquadRegistry.get_squads_of(_owner.get_faction()):
		for soldier in squad.alive_soldiers():
			if soldier.global_position.distance_to(point) < radius:
				return true
	return false


## Setzt ein neues Ziel; bei einem Wechsel wird neu angevisiert.
func _set_target(target: Node3D) -> void:
	if CombatTarget.is_alive(_target) and target == _target:
		return
	if target == null and _target == null:
		return
	_target = target
	_handler.interrupt_burst()
	_aim_left = AIM_TIME_BASE + _rng.randf() * AIM_TIME_RANDOM
	target_changed.emit(target)
