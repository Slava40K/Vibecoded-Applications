class_name AntiTankGun
extends Node3D
## Eine Panzerabwehrkanone (Pak) als feste Waffe: Sie steht an ihrem Platz,
## schwenkt in einem begrenzten Richtbereich und bekämpft Gegner von selbst.
##
## Zielwahl (Vorgabe des Nutzers vom 22.12.2026): [b]zuerst gegnerische
## Panzer[/b] mit der Panzergranate; ist kein Panzer zu bekämpfen, Infanterie
## mit der Sprenggranate ([ArmorFirstTargetSelector], Strategy).
##
## Bedienung: Das Geschütz feuert nur, solange mindestens ein Soldat der
## eigenen Partei daneben steht ([AtGunCrew]); die Plätze hinter dem Schild
## sind Deckungsplätze ([method get_crew_posts]). Fällt die Bedienung,
## schweigt es, bis ein eigener Trupp nachrückt. Das Geschütz selbst ist
## nicht zerstörbar (offener Punkt, siehe HANDOFF.md).
##
## Aufbau (Kinder entstehen beim Start, bis auf das Modell):
## [codeblock]
## AntiTankGun (Node3D, Gruppe "at_guns")
## ├─ Visual (AtGunVisual)     Modell von "Graphics-Modelling"
## ├─ Body (StaticBody3D)      Körper: sperrt Sicht, Kugeln und Wege, Oberfläche Metall
## └─ CrewPosts                Deckungsplätze der Bedienung (CoverPoint)
## [/codeblock]
## Steht in der Szene schon ein Kind [code]Visual[/code] (so in
## [code]scenes/emplacements/at_gun_*.tscn[/code]), übernimmt das Geschütz
## dessen Typ. Sonst baut es das Modell aus [member kind] ([method create]).
##
## Zusammenarbeit: [AtGunBlueprint] (Maße, Richtbereich, Kanone),
## [TankGuns] (Kampfwerte: Pak 40 wie KwK 40, ZiS-3 wie F-34), [AtGunMount]
## (Richtantrieb), [AtGunFireControl] (Ablauf des Feuerkampfs), [AtGunCrew]
## (Bedienung). Schüsse, Einschläge und Explosionen laufen wie bei den
## Panzern über [code]GameEvents[/code]; Klang und Effekte hören dort zu.
## Die Partei ergibt sich aus dem Typ (Pak 40 deutsch, ZiS-3 sowjetisch).

## Das Ziel hat gewechselt ([code]null[/code] = kein Ziel).
signal target_changed(target: Node3D)
## Eine Granate wurde abgefeuert und schlägt bei [param impact] ein.
signal shell_fired(impact: Vector3)
## Das Geschütz ist jetzt bedient ([param manned] = true) oder verwaist.
signal crew_changed(manned: bool)

## Szenengruppe aller Panzerabwehrkanonen.
const GROUP: StringName = &"at_guns"
## Name des Modell-Kindes.
const VISUAL_NODE: String = "Visual"
## Radius um das Geschütz (m), in dem eigene Schüsse nicht an der eigenen
## Stellung hängen bleiben (Schild, Brustwehr vor dem Rohr).
const CLEAR_RADIUS: float = 3.0
## Schutzwirkung des Schilds für die Bedienung (siehe [member CoverPoint.protection]).
const SHIELD_PROTECTION: float = 0.65

## Geschütztyp. Wird von einem vorhandenen Kind [code]Visual[/code] überschrieben.
@export var kind: AtGunBlueprint.Kind = AtGunBlueprint.Kind.PAK40
## Feuerverbot: Das Geschütz bekämpft keine Ziele, solange es gilt.
@export var hold_fire: bool = false
## Das ganze Geschütz schwenkt mit Lafette um 360° (Drehbettung am Feldquartier).
@export var full_circle: bool = false

## Modell.
var _visual: AtGunVisual
## Körper für Sicht, Kugeln und Wege.
var _body: StaticBody3D
## Kenndaten der Kanone (Flyweight).
var _gun: TankGunData
## Sichtlinien-Dienst der Welt und Schussausführung.
var _los: LineOfSight
var _resolver: MountedShotResolver
## Richtantrieb, Feuerleitung und Bedienung.
var _mount: AtGunMount
var _fire_control: AtGunFireControl
var _crew: AtGunCrew
## Deckungsplätze der Bedienung.
var _crew_posts: Array[CoverPoint] = []


# ================================================================ Erzeugung

## Erzeugt ein Geschütz vom Typ [param gun_kind] (Fabrikmethode). Es muss
## danach noch in die Szene gehängt und platziert werden; es schaut nach −Z.
static func create(gun_kind: AtGunBlueprint.Kind) -> AntiTankGun:
	var gun := AntiTankGun.new()
	gun.kind = gun_kind
	gun.name = "AtGun%s" % String(AtGunBlueprint.for_kind(gun_kind).id).capitalize()
	return gun


## Erzeugt das Geschütz, das die Partei [param faction] aufstellt.
static func create_for(faction: Faction.Id) -> AntiTankGun:
	return create(AtGunBlueprint.kind_of_faction(faction))


## Baut Modell, Körper, Plätze der Bedienung und Feuerleitung auf.
func _ready() -> void:
	add_to_group(GROUP)
	_adopt_or_build_visual()
	_gun = TankGuns.get_gun(get_blueprint().gun_id)
	_build_body()
	_build_crew_posts()
	_los = LineOfSight.new(get_world_3d().direct_space_state)
	_resolver = MountedShotResolver.new(_los)
	_mount = AtGunMount.new(_visual, self if full_circle else null)
	_crew = AtGunCrew.new(self)
	_fire_control = AtGunFireControl.new(self, _gun, ArmorFirstTargetSelector.new())
	_fire_control.target_changed.connect(func(target: Node3D) -> void: target_changed.emit(target))
	_fire_control.shell_fired.connect(func(impact: Vector3) -> void: shell_fired.emit(impact))


## Übernimmt das Modell aus der Szene oder baut es aus [member kind].
func _adopt_or_build_visual() -> void:
	_visual = get_node_or_null(VISUAL_NODE) as AtGunVisual
	if _visual:
		kind = _visual.kind
		return
	_visual = AtGunVisual.new()
	_visual.name = VISUAL_NODE
	_visual.kind = kind
	add_child(_visual)


## Erzeugt den Körper: ein Kasten um Lafette, Räder und Schild auf der Ebene
## [constant PhysicsLayers.WORLD]. Er sperrt Sicht, Kugeln und Wege; Einschläge
## klingen und funken nach Metall.
func _build_body() -> void:
	var bounds := get_blueprint().body_bounds()
	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.collision_layer = PhysicsLayers.WORLD
	_body.collision_mask = 0
	_body.set_meta(&"surface", Surface.METAL)
	var shape := CollisionShape3D.new()
	shape.name = "Carriage"
	var box := BoxShape3D.new()
	box.size = bounds.size
	shape.shape = box
	shape.position = bounds.get_center()
	_body.add_child(shape)
	add_child(_body)


## Legt die Deckungsplätze der Bedienung hinter dem Schild an.
func _build_crew_posts() -> void:
	var root := Node3D.new()
	root.name = "CrewPosts"
	add_child(root)
	var index := 0
	for spot in get_blueprint().crew_posts:
		var post := CoverPoint.new()
		post.name = "Post%d" % index
		post.cover_type = CoverPoint.CoverType.LOW
		post.protection = SHIELD_PROTECTION
		post.position = spot
		root.add_child(post)
		_crew_posts.append(post)
		index += 1


# ================================================================ Befehle

## Verhängt ([param hold] = true) oder hebt das Feuerverbot auf.
func set_hold_fire(hold: bool) -> void:
	hold_fire = hold


## Liefert [code]true[/code], wenn das Geschütz Feuerverbot hat.
func is_holding_fire() -> bool:
	return hold_fire


## Zählt die Bedienung sofort neu, statt auf die nächste Prüfung zu warten
## (z. B. nachdem die Besatzung ihre Plätze bezogen hat).
func refresh_crew() -> void:
	if _crew.refresh():
		crew_changed.emit(_crew.is_manned())


## Ersetzt die Zielwahl durch [param selector] (Strategy).
func set_target_selector(selector: AtGunTargetSelector) -> void:
	_fire_control.set_selector(selector)


# ================================================================ Abfragen

## Liefert die Partei (aus dem Typ).
func get_faction() -> Faction.Id:
	return get_blueprint().faction as Faction.Id


## Liefert den Bauplan des Modells (Maße, Drehpunkte, Richtbereich).
func get_blueprint() -> AtGunBlueprint:
	return AtGunBlueprint.for_kind(kind)


## Liefert das Modell.
func get_visual() -> AtGunVisual:
	return _visual


## Liefert den Körper (für Tests und Werkzeuge).
func get_body() -> StaticBody3D:
	return _body


## Liefert die Kenndaten der Kanone.
func get_gun() -> TankGunData:
	return _gun


## Liefert den Richtantrieb.
func get_mount() -> AtGunMount:
	return _mount


## Liefert die Feuerleitung.
func get_fire_control() -> AtGunFireControl:
	return _fire_control


## Liefert die Bedienung.
func get_crew() -> AtGunCrew:
	return _crew


## Liefert die Deckungsplätze der Bedienung hinter dem Schild.
func get_crew_posts() -> Array[CoverPoint]:
	return _crew_posts.duplicate()


## Liefert [code]true[/code], wenn mindestens ein Soldat das Geschütz bedient.
func is_manned() -> bool:
	return _crew.is_manned()


## Liefert das aktuelle Ziel ([Soldier] oder [Tank]) oder [code]null[/code].
func get_target() -> Node3D:
	return _fire_control.get_target()


## Liefert die größte Kampfentfernung in Metern.
func get_reach() -> float:
	return _gun.weapon.effective_range


## Liefert die Schussausführung des Geschützes.
func get_shot_resolver() -> MountedShotResolver:
	return _resolver


## Liefert den Radius, in dem die eigene Stellung die Schussbahn nicht sperrt.
func get_clear_radius() -> float:
	return CLEAR_RADIUS


## Liefert [code]true[/code], wenn das Geschütz [param target] jetzt
## bekämpfen kann: lebender Gegner, in Reichweite, im Richtbereich, freie
## Schussbahn.
func can_engage(target: Node3D) -> bool:
	if not CombatTarget.is_alive(target) or CombatTarget.faction_of(target) == get_faction():
		return false  # nie auf die eigene Partei
	var aim := CombatTarget.aim_point_of(target)
	if _visual.get_trunnion_position().distance_to(aim) > get_reach() or not _mount.can_reach(aim):
		return false
	return has_line_of_fire(target)


## Liefert [code]true[/code], wenn vom Schildzapfen eine freie Schussbahn zu
## [param target] besteht. Gelände, Gebäude und Panzer sperren; Bäume und
## Zäune zählen als durchlässig (ob sie ein Geschoss abfangen, würfelt die
## Schussausführung).
func has_line_of_fire(target: Node3D) -> bool:
	var hit := _los.trace_between(_visual.get_trunnion_position(), CombatTarget.aim_point_of(target),
			CLEAR_RADIUS, CombatTarget.clear_radius_of(target))
	return not hit.is_hit or hit.collider is Destructible


# ================================================================ Ablauf

## Ein Schritt: Bedienung zählen, dann die Feuerleitung.
func _physics_process(delta: float) -> void:
	if _crew.update(delta):
		crew_changed.emit(_crew.is_manned())
	_fire_control.update(delta, _crew.is_manned() and not hold_fire, _crew.reload_factor())
