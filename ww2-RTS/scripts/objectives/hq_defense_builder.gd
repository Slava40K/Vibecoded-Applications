class_name HQDefenseBuilder
extends RefCounted
## Stellt die feste Verteidigung eines Feldquartiers ([FieldHQ]) auf
## (Entwurfsmuster [b]Builder[/b], Director ist [GameSetup]).
##
## Zwei Bauschritte nach [code]konzepte/field_hq.md[/code], Abschnitt 5:
## 1. [method with_fortification]: die Befestigung ([HQFortification]) mit
##    Haus, Sandsackwällen, MG-Nestern, Deckungsplätzen und der
##    Panzerabwehrkanone der Partei. Sie kommt unter die Wegfindung.
## 2. [method with_garrison]: die [b]Besatzung[/b] aus einem vorhandenen
##    Trupptyp (Vorgabe MG-Trupp). Mit Befestigung stellt der Builder je
##    Abteilung des Grundrisses ([constant FieldHQLayout.SECTIONS]) einen
##    Trupp auf und setzt jeden Soldaten auf seinen Platz: MG-Schützen in die
##    Nester vorn und im Dach, zwei Mann an die Panzerabwehrkanone, die
##    übrigen an die Brustwehr. Ohne Befestigung gibt es einen Trupp, der am
##    Feldquartier Deckung sucht.
##
## Die Besatzung ist fest ([method Squad.is_garrison]): Weder der Spieler
## noch die Gegner-KI schickt sie weg, sie zählt nicht zur Höchstzahl der
## Trupps und kostet keine Punkte. Fällt sie, kommt sie nicht von selbst wieder.
##
## Beispiel:
## [codeblock]
## var builder := HQDefenseBuilder.new().for_headquarters(hq).facing(Vector3.FORWARD) \
##     .with_fortification(nav_region).with_garrison(&"mg")
## var first := builder.build(units_root)   # erste Abteilung
## var all := builder.get_garrison()        # alle Trupps der Besatzung
## [/codeblock]

## Name der Besatzung in Anzeigen (erste Abteilung) und der weiteren Abteilungen.
const GARRISON_NAME: String = "Besatzung Feldquartier"
const SECTION_NAMES: PackedStringArray = ["Besatzung Feldquartier", "Wache Feldquartier"]

## Das Feldquartier, das verteidigt wird.
var _hq: FieldHQ = null
## Richtung zum Feind (waagerecht).
var _facing: Vector3 = Vector3.FORWARD
## Trupptyp der Besatzung ([code]&""[/code] = keine Besatzung).
var _garrison_type: StringName = &"mg"
## Knoten, unter den die Befestigung kommt ([code]null[/code] = keine Befestigung).
var _fortification_parent: Node = null
## Ergebnis des letzten [method build]: Befestigung und Trupps der Besatzung.
var _fortification: HQFortification = null
var _garrison: Array[Squad] = []


## Legt das Feldquartier fest, das verteidigt wird.
func for_headquarters(hq: FieldHQ) -> HQDefenseBuilder:
	_hq = hq
	return self


## Setzt die Richtung zum Feind (dorthin schaut die Besatzung).
func facing(enemy_direction: Vector3) -> HQDefenseBuilder:
	_facing = enemy_direction
	return self


## Legt den Trupptyp der Besatzung fest (Kennung aus [SquadTypes]);
## [code]&""[/code] = keine Besatzung.
func with_garrison(type_id: StringName) -> HQDefenseBuilder:
	_garrison_type = type_id
	return self


## Baut zusätzlich die Befestigung ([HQFortification]) und hängt sie unter
## [param parent], in der Regel die Wegfindung ([NavRegion]), damit die Wege
## um Haus und Wälle herumführen. [code]null[/code] = keine Befestigung.
func with_fortification(parent: Node) -> HQDefenseBuilder:
	_fortification_parent = parent
	return self


## Stellt die Verteidigung auf: zuerst die Befestigung, dann die Besatzung
## unter [param units_root]. Liefert den Trupp der ersten Abteilung
## ([code]null[/code] ohne Feldquartier oder ohne Besatzung); alle Trupps
## liefert [method get_garrison].
func build(units_root: Node) -> Squad:
	_fortification = null
	_garrison = []
	if _hq == null:
		return null
	if _fortification_parent:
		_fortification = _build_fortification()
	if _garrison_type == &"" or not SquadTypes.has_type(_garrison_type):
		return null
	var sections := FieldHQLayout.SECTIONS if _fortification else 1
	for section in sections:
		var squad := SquadBuilder.new().named(SECTION_NAMES[mini(section, SECTION_NAMES.size() - 1)]).of_faction(_hq.faction) \
			.player_controlled(false).as_garrison().facing(_facing) \
			.of_type(SquadTypes.get_type(_garrison_type)).at(_hq.global_position + _muster_offset(section)).build(units_root)
		if _fortification:
			_man_posts(squad, _fortification.get_section_covers(section))
		else:
			_occupy(squad)
		_garrison.append(squad)
	if _fortification:
		_fortification.get_at_gun().refresh_crew()
	return _garrison[0]


## Liefert die Befestigung des letzten [method build] oder [code]null[/code].
func get_fortification() -> HQFortification:
	return _fortification


## Liefert alle Trupps der Besatzung des letzten [method build].
func get_garrison() -> Array[Squad]:
	return _garrison.duplicate()


## Baut die Befestigung, richtet sie wie das Feldquartier aus und meldet der
## Wegfindung die neue Geometrie.
func _build_fortification() -> HQFortification:
	var fortification := HQFortification.create(_hq.faction)
	var parent_3d := _fortification_parent as Node3D
	var world := _hq.global_transform
	# Lage vor dem Einfügen setzen, damit kein Körper je am Ursprung steht.
	fortification.transform = parent_3d.global_transform.affine_inverse() * world if parent_3d and parent_3d.is_inside_tree() else world
	_fortification_parent.add_child(fortification)
	fortification.announce()
	return fortification


## Liefert den Sammelplatz der Abteilung [param section] hinter dem Haus,
## relativ zum Feldquartier (dort entstehen die Soldaten, bevor sie ihre
## Plätze beziehen; mitten im Haus stünden sie in den Mauern).
func _muster_offset(section: int) -> Vector3:
	if _fortification == null:
		return Vector3.ZERO
	var local := Vector3(-6.0 + 12.0 * float(section), 0.0, FieldHQLayout.HOUSE_HALF_WIDTH + 2.5)
	return _hq.global_basis * local


## Setzt die Soldaten von [param squad] sofort auf die Plätze [param posts]
## (Anfangsaufstellung, kein Befehl): MG-Schützen auf die MG-Plätze, die
## übrigen der Reihe nach auf die freien Plätze. Wer keinen Platz bekommt,
## sucht sich Deckung am Feldquartier.
func _man_posts(squad: Squad, posts: Array[CoverPoint]) -> void:
	var free := posts.filter(func(post: CoverPoint) -> bool: return post != null and post.is_free())
	var waiting: Array[Soldier] = []
	for soldier in squad.alive_soldiers():
		var post := _mg_post_in(free) if soldier.get_weapon().kind == &"mg" else null
		if post:
			free.erase(post)
			_post_soldier(soldier, post)
		else:
			waiting.append(soldier)
	for soldier in waiting:
		var post := _plain_post_in(free)
		if post == null and not free.is_empty():
			post = free[0]
		if post:
			free.erase(post)
			_post_soldier(soldier, post)
		else:
			squad.execute_member_move(soldier, _hq.global_position + _muster_offset(0), _facing, true, false)
			soldier.settle_at_destination()


## Liefert aus [param posts] den ersten MG-Platz oder [code]null[/code].
func _mg_post_in(posts: Array) -> CoverPoint:
	for post: CoverPoint in posts:
		if _role_of(post) == FieldHQLayout.Role.MACHINE_GUN:
			return post
	return null


## Liefert aus [param posts] den ersten Platz, der kein MG-Platz ist, oder
## [code]null[/code].
func _plain_post_in(posts: Array) -> CoverPoint:
	for post: CoverPoint in posts:
		if _role_of(post) != FieldHQLayout.Role.MACHINE_GUN:
			return post
	return null


## Liefert die Aufgabe am Deckungsplatz [param cover] laut Grundriss.
func _role_of(cover: CoverPoint) -> FieldHQLayout.Role:
	for post in FieldHQLayout.posts():
		if _fortification.get_cover(post.name) == cover:
			return post.role
	return FieldHQLayout.Role.RIFLE


## Stellt [param soldier] sofort auf den Deckungsplatz [param post].
func _post_soldier(soldier: Soldier, post: CoverPoint) -> void:
	soldier.release_cover()
	soldier.set_stance_override(Stance.AUTOMATIC)
	soldier.move_to(post.global_position, post.get_facing(), post)
	soldier.settle_at_destination()


## Setzt die Besatzung sofort auf die Deckungsplätze am Feldquartier
## (Anfangsaufstellung, kein Befehl, daher ohne Meldung): Deckungssuche wie
## bei einem Marschbefehl, dann steht jeder Soldat gleich an seinem Platz.
func _occupy(squad: Squad) -> void:
	squad.execute_move(_hq.global_position, _facing, true)
	for soldier in squad.alive_soldiers():
		soldier.settle_at_destination()
