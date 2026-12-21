class_name PanzerShape
extends RefCounted
## Formmaße eines deutschen Kampfpanzers für den [PanzerMeshBuilder]
## (Graphics-Modelling).
##
## Panzer III und Panzer IV sind gleich aufgebaut (kastenförmige Wanne mit
## Aufbau, Treibrad vorn, Turm mit Kommandantenkuppel und Gepäckkasten) und
## unterscheiden sich nur in den Maßen. Diese Klasse hält die Maße, der
## Baumeister die Bauweise. Seitenansichten sind (z, y), Grundrisse (x, z);
## vorn ist −Z.

## Halbe Breite der Unterwanne zwischen den Ketten.
var tub_half: float = 0.92
## Seitenansicht der Unterwanne: Boden vorn, Bugspitze, Bugoberkante, Fuß der
## Fahrerfront, Heck oben, Heck unten, Boden hinten.
var tub_profile: PackedVector2Array = PackedVector2Array()
## Halbe Breite und Seitenansicht des Aufbaus (Fuß vorn, Dach vorn, Dach hinten, Fuß hinten).
var body_half: float = 1.04
var body_profile: PackedVector2Array = PackedVector2Array()
## Halbe Breite und Seitenansicht der Motorabdeckung.
var deck_half: float = 0.98
var deck_profile: PackedVector2Array = PackedVector2Array()
## Kettenbleche: Höhe, halbe Breite außen, Vorder- und Hinterkante.
var fender_y: float = 1.12
var fender_half: float = 1.47
var fender_front: float = -2.5
var fender_rear: float = 2.6
## Halber Grundriss des Turms unten und am Dach, von vorn nach hinten.
var turret_base: Array[Vector2] = []
var turret_top: Array[Vector2] = []
## Höhe der Turmwände.
var turret_height: float = 0.46
## Kommandantenkuppel: Mitte (z im Turm), Radius, Höhe.
var cupola_z: float = 0.42
var cupola_radius: float = 0.3
var cupola_height: float = 0.26
## Gepäckkasten am Turmheck: Breite, Höhe, Tiefe.
var bin_size: Vector3 = Vector3(0.86, 0.34, 0.4)
## Blende: Breite, Höhe, Dicke; Rohrwiege: Radius hinten und vorn, Länge.
var mantlet_size: Vector3 = Vector3(0.82, 0.4, 0.11)
var sleeve: Vector3 = Vector3(0.12, 0.1, 0.62)
## Rohr als Abschnitte (Abstand vom Schildzapfen, Radius).
var barrel: PackedVector2Array = PackedVector2Array()
## Zahl der letzten Abschnitte von [member barrel], die die Mündungsbremse bilden (0 = keine).
var muzzle_brake_steps: int = 0
## Auspufftöpfe am Heck: je [code]Vector3(x links, x rechts, Radius)[/code].
var mufflers: Array[Vector3] = []
## Ersatzlaufrollen auf dem linken Kettenblech.
var spare_wheels: int = 0
## Laufrollen paarweise an Blattfeder-Schwingen (Panzer IV) statt einzeln an Schwingarmen.
var paired_bogies: bool = false
## Lüftungsgitter seitlich am Aufbau (Panzer IV) statt auf der Motorabdeckung.
var side_louvres: bool = false


## Liefert die Formmaße für den Bauplan [param blueprint].
static func for_blueprint(blueprint: TankBlueprint) -> PanzerShape:
	if blueprint.kind == TankBlueprint.Kind.PANZER_4:
		return _panzer_4(blueprint)
	return _panzer_3(blueprint)


## Panzer III Ausf. L: schmaler Aufbau, niedriger Turm, langes dünnes 5-cm-Rohr.
static func _panzer_3(bp: TankBlueprint) -> PanzerShape:
	var s := PanzerShape.new()
	s.tub_profile = PackedVector2Array([Vector2(-2.3, bp.ground_clearance), Vector2(-2.74, 0.8), Vector2(-2.36, 1.1),
			Vector2(-1.45, 1.18), Vector2(2.46, 1.18), Vector2(2.62, 0.8), Vector2(2.4, bp.ground_clearance)])
	s.body_profile = PackedVector2Array([Vector2(-1.45, 1.18), Vector2(-1.38, 1.62), Vector2(0.92, 1.62), Vector2(0.92, 1.18)])
	s.deck_profile = PackedVector2Array([Vector2(0.92, 1.18), Vector2(0.92, 1.5), Vector2(2.38, 1.4), Vector2(2.52, 1.18)])
	s.turret_base = [Vector2(0.56, -0.74), Vector2(0.8, -0.22), Vector2(0.78, 0.34), Vector2(0.52, 0.8)]
	s.turret_top = [Vector2(0.47, -0.6), Vector2(0.64, -0.16), Vector2(0.62, 0.28), Vector2(0.42, 0.64)]
	s.barrel = PackedVector2Array([Vector2(0.55, 0.054), Vector2(0.95, 0.046), Vector2(bp.muzzle_distance - 0.05, 0.037),
			Vector2(bp.muzzle_distance - 0.04, 0.042), Vector2(bp.muzzle_distance, 0.042)])
	s.mufflers = [Vector3(-0.62, 0.62, 0.115)]
	return s


## Panzer IV Ausf. G: breiter Aufbau über den Ketten, großer Turm, 7,5-cm-Rohr
## mit Kugel-Mündungsbremse, Ersatzlaufrollen auf dem Kettenblech.
static func _panzer_4(bp: TankBlueprint) -> PanzerShape:
	var s := PanzerShape.new()
	s.tub_half = 0.92
	s.tub_profile = PackedVector2Array([Vector2(-2.48, bp.ground_clearance), Vector2(-2.92, 0.86), Vector2(-2.5, 1.16),
			Vector2(-1.58, 1.22), Vector2(2.6, 1.22), Vector2(2.82, 0.82), Vector2(2.6, bp.ground_clearance)])
	s.body_half = 1.14
	s.body_profile = PackedVector2Array([Vector2(-1.58, 1.22), Vector2(-1.52, 1.72), Vector2(1.0, 1.72), Vector2(1.0, 1.22)])
	s.deck_half = 1.14
	s.deck_profile = PackedVector2Array([Vector2(1.0, 1.22), Vector2(1.0, 1.68), Vector2(2.3, 1.64), Vector2(2.42, 1.22)])
	s.fender_y = 1.17
	s.fender_half = 1.44
	s.fender_front = -2.68
	s.fender_rear = 2.82
	s.turret_base = [Vector2(0.6, -0.86), Vector2(0.94, -0.25), Vector2(0.92, 0.45), Vector2(0.62, 1.0)]
	s.turret_top = [Vector2(0.5, -0.7), Vector2(0.74, -0.18), Vector2(0.72, 0.38), Vector2(0.5, 0.82)]
	s.turret_height = 0.52
	s.cupola_z = 0.55
	s.cupola_radius = 0.32
	s.cupola_height = 0.28
	s.bin_size = Vector3(1.0, 0.38, 0.46)
	s.mantlet_size = Vector3(0.64, 0.46, 0.13)
	s.sleeve = Vector3(0.15, 0.11, 0.8)
	var muzzle := bp.muzzle_distance
	s.barrel = PackedVector2Array([Vector2(0.7, 0.072), Vector2(1.1, 0.062), Vector2(muzzle - 0.3, 0.05),
			Vector2(muzzle - 0.28, 0.072), Vector2(muzzle - 0.22, 0.108), Vector2(muzzle - 0.1, 0.108),
			Vector2(muzzle - 0.03, 0.078), Vector2(muzzle, 0.062)])
	s.muzzle_brake_steps = 5
	s.mufflers = [Vector3(-0.78, 0.32, 0.14), Vector3(0.46, 0.88, 0.08)]
	s.spare_wheels = 2
	s.side_louvres = true
	s.paired_bogies = true
	return s
