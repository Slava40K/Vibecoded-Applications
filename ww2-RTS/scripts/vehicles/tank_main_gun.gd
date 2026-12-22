class_name TankMainGun
extends TankWeaponStation
## Die Kanone im Turm: dreht den Turm auf das Ziel und verschießt Granaten.
##
## Gegen Soldaten verschießt sie Sprenggranaten ([ShellBlastEffect]). Gezielt
## wird auf den Boden beim Ziel; der Einschlag streut mit der Entfernung
## ([method TankGunData.spread_at]), in Schussrichtung stärker als zur Seite.
## Die Granate explodiert am ersten Hindernis auf ihrem Weg. Zu nah am eigenen
## Panzer oder an eigenen Soldaten wird nicht gefeuert; der Turm bleibt
## trotzdem auf dem Ziel, damit das achsparallele MG schießen kann.
##
## Gegen Panzer verschießt sie Panzergranaten: Trefferwurf nach Entfernung
## ([method TankGunData.vehicle_hit_chance]), dann entscheidet die Panzerung
## des Ziels ([ShellPenetratorEffect], [method Tank.receive_shell]). Ein
## Fehlschuss fliegt knapp vorbei und schlägt dahinter ein.
##
## Geladen wird Schuss für Schuss ([member WeaponData.reload_time]); der
## Munitionsvorrat ist wie bei den Soldaten unbegrenzt.

## Eine Granate wurde abgefeuert und schlägt bei [param impact] ein.
signal shell_fired(impact: Vector3)

## Die Streuung der Sprenggranate ist in Schussrichtung um diesen Faktor
## größer als zur Seite (flache Flugbahn: zu kurz oder zu weit).
const RANGE_STRETCH: float = 1.8
## So weit (m) wird die Flugbahn über den Zielpunkt hinaus geprüft, damit die
## Granate den Boden dort sicher findet.
const GROUND_PROBE: float = 4.0
## Eigene Soldaten näher als dieser Anteil des Splitterradius am Ziel
## verhindern den Schuss mit der Sprenggranate.
const FRIEND_SAFETY: float = 0.6
## Nach so vielen Sekunden ohne Ziel dreht der Turm in die Ruhelage zurück.
const REST_DELAY: float = 4.0

## Kenndaten der Kanone.
var _gun: TankGunData
## Zielwahl-Strategie.
var _selector: TankTargetSelector
## Zeit ohne Ziel (s).
var _idle_time: float = 0.0


## Erzeugt die Kanone von [param tank] mit der Zielwahl [param selector].
func _init(tank: Tank, selector: TankTargetSelector) -> void:
	_gun = tank.get_spec().gun
	_selector = selector
	super(tank, _gun.weapon)


## Liefert die Kenndaten der Kanone.
func get_gun() -> TankGunData:
	return _gun


## Die Kanone bekämpft auch Panzer.
func engages_vehicles() -> bool:
	return true


## Liefert die Mündung der Kanone in Weltkoordinaten.
func get_muzzle_position() -> Vector3:
	return _tank.get_visual().get_muzzle_position()


## Wählt das Ziel über die Strategie.
func _choose_target() -> Node3D:
	return _selector.select(self)


## Dreht Turm und Rohr auf das Ziel.
func _lay_on(target: Node3D, delta: float) -> bool:
	_idle_time = 0.0
	return _tank.get_turret().aim_towards(CombatTarget.aim_point_of(target), delta)


## Der Turm dreht rundum; nur die Höhe des Rohrs ist begrenzt.
func _covers(aim: Vector3) -> bool:
	return _tank.get_turret().can_reach(aim)


## Die Schussbahn wird ab dem Schildzapfen geprüft: Die Mündung kann schon in
## einem Hindernis stecken, neben dem der Panzer steht.
func _line_origin() -> Vector3:
	return _tank.get_visual().get_trunnion_position()


## Keine Sprenggranate auf zu nahe Ziele oder neben eigene Soldaten.
func _may_fire_at(target: Node3D) -> bool:
	if target is Tank:
		return true
	var point := target.global_position
	if _tank.global_position.distance_to(point) < _gun.min_blast_range:
		return false
	return not _friends_near(point, _gun.blast.wound_radius * FRIEND_SAFETY)


## Ohne Ziel dreht der Turm nach einer Weile in die Ruhelage zurück.
func _stand_by(delta: float) -> void:
	_idle_time += delta
	if _idle_time >= REST_DELAY:
		_tank.get_turret().return_to_rest(delta)


## Feuert eine Granate: Panzergranate auf Panzer, Sprenggranate auf Soldaten.
func _fire_at(target: Node3D, _shot_index: int) -> void:
	var visual := _tank.get_visual()
	var muzzle := visual.get_muzzle_position()
	visual.play_fire()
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
	var radius := _gun.spread_at(muzzle.distance_to(aim)) / _tank.get_fire_stability() * sqrt(_rng.randf())
	var angle := _rng.randf_range(0.0, TAU)
	var burst := aim + along * cos(angle) * radius * RANGE_STRETCH + across * sin(angle) * radius
	var direction := (burst - muzzle).normalized()
	var impact := _tank.get_shot_resolver().first_impact(_line_origin(), burst + direction * GROUND_PROBE,
			_tank.get_bounding_radius(), 0.0)
	var point := impact.position if impact.is_hit else burst
	_launch(muzzle, point, ShellBlastEffect.new(_gun.blast, _rng))


## Panzergranate auf [param target]: Trefferwurf, dann entscheidet die Panzerung.
func _fire_armor_piercing(target: Tank, muzzle: Vector3) -> void:
	var resolver := _tank.get_shot_resolver()
	var aim := target.get_aim_point()
	var hits := _rng.randf() < _gun.vehicle_hit_chance(muzzle.distance_to(aim)) * _tank.get_fire_stability()
	var end_point := aim if hits else resolver.miss_point(muzzle, aim)
	var impact := resolver.first_impact(_line_origin(), end_point, _tank.get_bounding_radius(),
			target.get_bounding_radius() if hits else 0.0)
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
	GameEvents.shot_fired.emit(_gun.id, muzzle, direction, _tank.get_faction())
	GameEvents.bullet_path.emit(muzzle, point, _gun.id, true)
	TankShell.launch(_tank.get_parent(), muzzle, point, _gun.flight_time(muzzle.distance_to(point)), effect,
			_tank.get_faction())
	shell_fired.emit(point)


## Liefert [code]true[/code], wenn ein lebender Soldat der eigenen Partei
## näher als [param radius] Meter an [param point] steht.
func _friends_near(point: Vector3, radius: float) -> bool:
	for squad in SquadRegistry.get_squads_of(_tank.get_faction()):
		for soldier in squad.alive_soldiers():
			if soldier.global_position.distance_to(point) < radius:
				return true
	return false
