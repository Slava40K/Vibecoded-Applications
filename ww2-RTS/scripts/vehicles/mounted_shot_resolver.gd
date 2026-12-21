class_name MountedShotResolver
extends ShotResolver
## Schüsse aus fest eingebauten Waffen: die Kugeln der Panzer-MGs und die
## Flugbahn der Granaten.
##
## Erbt vom [ShotResolver] der Infanterie, damit für die Panzer-MGs genau
## dieselben Regeln gelten: Fehlschüsse fliegen seitlich vorbei, Bäume und
## Zäune fangen Kugeln mit denselben Wahrscheinlichkeiten ab, knappe
## Fehlschüsse halten nieder, und alle Ereignisse laufen über
## [code]GameEvents[/code] (Klang, Leuchtspur, Einschlag kommen von selbst).
## Der Unterschied: Geschossen wird ab der Mündung der Waffe statt ab der
## Augenhöhe eines Soldaten, und Hindernisse im eigenen Fahrzeug zählen nicht.


## Erzeugt den Dienst mit den Sichtlinien [param los] und optional einem
## eigenen Zufallsgenerator [param rng] (für reproduzierbare Tests).
func _init(los: LineOfSight, rng: RandomNumberGenerator = null) -> void:
	super(RealisticHitChance.new(), los, rng)


## Feuert einen Schuss mit [param weapon] von der Mündung [param muzzle] auf
## [param target]. [param chance] ist die Trefferchance (0–1),
## [param own_radius] der Radius um die Mündung, in dem Hindernisse nicht
## zählen (eigenes Fahrzeug), [param shot_index] zählt die Schüsse der Waffe
## (für Leuchtspuren) und [param faction] ist die Partei des Schützen.
func fire_mounted(weapon: WeaponData, muzzle: Vector3, own_radius: float, target: Soldier, chance: float,
		shot_index: int, faction: Faction.Id) -> void:
	var aim := LineOfSight.aim_point_of(target)
	var direction := (aim - muzzle).normalized()
	GameEvents.shot_fired.emit(weapon.id, muzzle, direction, faction)

	var hits := _rng.randf() < chance
	var end_point := aim if hits else _miss_point(muzzle, aim)
	var impact := _first_obstacle(muzzle, end_point, own_radius, LineOfSight.peek_radius_of(target) if hits else 0.0)
	var tracer := shot_index % weapon.tracer_every == 0

	var passing_point := aim
	if impact.is_hit:
		_hit_obstacle(impact, direction)
		end_point = impact.position
		if impact.position.distance_to(muzzle) < muzzle.distance_to(aim) - NEAR_MISS_RADIUS:
			passing_point = impact.position  # Kugel steckt vor dem Ziel fest
	elif hits:
		GameEvents.bullet_impact.emit(aim, Surface.FLESH)
		target.receive_hit(direction)
	GameEvents.bullet_path.emit(muzzle, end_point, weapon.id, tracer)
	_suppress_near(target, passing_point, weapon.suppression_power, faction)


## Liefert das erste Hindernis, das ein Geschoss auf dem Weg von [param from]
## nach [param to] aufhält (leeres Ergebnis = freie Bahn). Hindernisse näher
## als [param near_from] am Start (eigenes Fahrzeug) und näher als
## [param near_to] am Ende (Deckung bzw. Körper des Ziels) zählen nicht; Bäume
## und Zäune halten nur mit ihrer Wahrscheinlichkeit auf.
func first_impact(from: Vector3, to: Vector3, near_from: float, near_to: float) -> RayHit:
	return _first_obstacle(from, to, near_from, near_to)


## Liefert den Punkt, zu dem ein Geschoss fliegt, das das Ziel bei [param aim]
## verfehlt: knapp daran vorbei und weit dahinter.
func miss_point(from: Vector3, aim: Vector3) -> Vector3:
	return _miss_point(from, aim)
