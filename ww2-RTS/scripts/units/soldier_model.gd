class_name SoldierModel
extends Node3D
## Soldat mit detailliertem prozeduralem Modell (SoldierMeshes) und prozeduraler
## Animation (Graphics-Modelling). Skelett: Hüfte, Oberkörper, Kopf, Ober-/Unterschenkel,
## Ober-/Unterarme mit Ellbogen. Die Hände greifen per IK (Zwei-Knochen-Lösung)
## immer an die Waffe, egal wie sie gehalten wird.
##
## Animationen: stehen (Atmen, Umsehen, Gewicht verlagern), gehen, rennen,
## hocken, in der Hocke schleichen, liegen, robben, auf der Stelle drehen,
## zielen, Rückstoß, nachladen, Treffer, drei Todesarten.
##
## Schnittstelle (Vertrag mit Gameplay-Logic, siehe HANDOFF.md):
## build(), update_pose(stance, speed, delta), play_fire(), play_hit(),
## play_death(direction), get_muzzle_position().
## Optional: set_running(on), set_aiming(on), play_reload().
## Granaten und Gore: play_throw(target, smoke), get_hand_position(), THROW_RELEASE,
## dismember(part, direction), tear_apart(direction), play_hit(direction).
## Schwer Verwundete: play_downed(direction), set_bleeding(progress), play_recover(),
## get_head_position() (für die Markierung im HUD).
##
## Eigenheiten: Jeder Soldat bekommt beim Bauen eine eigene Ausprägung (Schrittphase,
## Schritttakt, Atem- und Wipprhythmus, Haltung, Reaktionszeit beim Haltungswechsel),
## damit die Soldaten eines Trupps nicht synchron wie Roboter laufen. Für Tests
## macht build(..., variation_seed) die Ausprägung reproduzierbar.
##
## Achsen: Das Modell schaut nach -Z. Positive X-Drehung eines Beins schwingt
## es nach vorne, negative X-Drehung des Oberkörpers beugt ihn nach vorne.

const THIGH: float = 0.46
const SHIN: float = 0.46
const STAND_HIP: float = 0.92
const UPPER_ARM: float = 0.29
const FOREARM: float = 0.28
## Ab dieser Geschwindigkeit (m/s) beginnt der Laufstil "rennen", voll ab RUN_FULL.
const RUN_START: float = 2.4
const RUN_FULL: float = 3.3
const SHOULDERS: Array[Vector3] = [Vector3(-0.25, 0.48, 0.0), Vector3(0.25, 0.48, 0.0)]
## Ellbogen zeigen nach unten, außen und etwas nach hinten.
const ELBOW_POLES: Array[Vector3] = [Vector3(-0.7, -1.0, 0.35), Vector3(0.7, -1.0, 0.5)]

const UNIFORMS: Array = [
	{  # Wehrmacht: feldgrau, Stahlhelm M35
		"tunic": Color(0.40, 0.43, 0.36), "trousers": Color(0.35, 0.37, 0.33),
		"helmet": Color(0.29, 0.32, 0.28), "boots": Color(0.07, 0.06, 0.05),
		"gear": Color(0.10, 0.09, 0.08), "collar": Color(0.24, 0.29, 0.24),
		"boards": Color(0.3, 0.33, 0.28), "bag": Color(0.36, 0.34, 0.26), "canister": Color(0.27, 0.3, 0.25),
	},
	{  # Rote Armee: khaki Gimnastjorka, Helm SSch-40
		"tunic": Color(0.57, 0.52, 0.35), "trousers": Color(0.46, 0.43, 0.29),
		"helmet": Color(0.29, 0.35, 0.22), "boots": Color(0.15, 0.11, 0.08),
		"gear": Color(0.38, 0.29, 0.18), "roll": Color(0.42, 0.37, 0.28),
		"bag": Color(0.47, 0.42, 0.3), "puttees": Color(0.4, 0.37, 0.27),
	},
]
## Uniform-Variation (22.12.2026): Jeder Soldat bekommt eine von [constant BODY_LOOKS]
## Ausprägungen für Uniform und Ausrüstung und eine von [constant HEAD_LOOKS] für Helm und
## Haare (siehe [method uniform_for]). Die Zahl ist begrenzt, damit sich viele Soldaten
## dieselben Meshes teilen und beim Aufstellen eines Trupps nur wenige neu gebaut werden.
const BODY_LOOKS: int = 6
const HEAD_LOOKS: int = 6
## Auswahl je Fraktion. tunic: [Rock, Kragen]. Wahrscheinlichkeiten für Zusätze in chance.
const UNIFORM_VARIANTS: Array = [
	{  # Wehrmacht
		"tunic": [
			[Color(0.40, 0.43, 0.36), Color(0.24, 0.29, 0.24)],   # Feldbluse M40, dunkler Kragen
			[Color(0.37, 0.41, 0.33), Color(0.2, 0.27, 0.21)],    # M36, grünlicher, dunkelgrüner Kragen
			[Color(0.42, 0.43, 0.39), Color(0.4, 0.41, 0.37)],    # M43, grauer, Kragen in Tuchfarbe
			[Color(0.44, 0.44, 0.37), Color(0.41, 0.41, 0.35)],   # ausgeblichen
			[Color(0.35, 0.38, 0.32), Color(0.3, 0.33, 0.28)],    # abgetragen, dunkel
		],
		"trousers": [Color(0.35, 0.37, 0.33), Color(0.38, 0.38, 0.36), Color(0.31, 0.33, 0.3), Color(0.37, 0.39, 0.33)],
		"helmet": [Color(0.29, 0.32, 0.28), Color(0.25, 0.27, 0.24), Color(0.33, 0.34, 0.31), Color(0.35, 0.33, 0.26)],
		"hair": [Color(0.17, 0.12, 0.07), Color(0.11, 0.08, 0.05), Color(0.27, 0.2, 0.11), Color(0.07, 0.055, 0.045)],
		"gear": [Color(0.10, 0.09, 0.08), Color(0.13, 0.11, 0.09)],
		"bag": [Color(0.36, 0.34, 0.26), Color(0.41, 0.39, 0.3), Color(0.31, 0.31, 0.25)],
		"pouch": [Color(0.42, 0.38, 0.27), Color(0.34, 0.35, 0.29)],
		"flask": [Color(0.25, 0.22, 0.16), Color(0.3, 0.26, 0.18)],
		"zeltbahn_color": [Color(0.42, 0.4, 0.3), Color(0.33, 0.36, 0.27)],
		"gaiter_color": [Color(0.36, 0.35, 0.28), Color(0.33, 0.34, 0.29)],
		"chance": {"helmet_band": 0.35, "mess_tin": 0.55, "zeltbahn": 0.3, "gaiters": 0.3},
	},
	{  # Rote Armee
		"tunic": [
			[Color(0.57, 0.52, 0.35), Color(0.57, 0.52, 0.35)],
			[Color(0.52, 0.5, 0.34), Color(0.52, 0.5, 0.34)],
			[Color(0.6, 0.56, 0.41), Color(0.6, 0.56, 0.41)],
			[Color(0.49, 0.45, 0.3), Color(0.49, 0.45, 0.3)],
		],
		"trousers": [Color(0.46, 0.43, 0.29), Color(0.42, 0.41, 0.3), Color(0.5, 0.46, 0.33)],
		"helmet": [Color(0.29, 0.35, 0.22), Color(0.25, 0.3, 0.2), Color(0.33, 0.36, 0.27)],
		"hair": [Color(0.12, 0.09, 0.06), Color(0.2, 0.14, 0.08), Color(0.07, 0.055, 0.045)],
		"gear": [Color(0.38, 0.29, 0.18), Color(0.3, 0.24, 0.16)],
		"bag": [Color(0.47, 0.42, 0.3), Color(0.43, 0.4, 0.3)],
		"roll": [Color(0.42, 0.37, 0.28), Color(0.38, 0.35, 0.3)],
		"pouch": [Color(0.44, 0.4, 0.27), Color(0.4, 0.38, 0.27)],
		"chance": {"roll_on": 0.65},
	},
]
## Anteil der Soldaten mit Mütze statt Helm (Feldmütze M43 bzw. Pilotka); nicht bei
## Fallschirmjägern. Mützen haben [constant CAP_LOOKS] eigene Kopf-Ausprägungen.
const CAP_CHANCE: float = 0.15
const CAP_LOOKS: int = 2
const CAP_COLORS: Array = [
	[Color(0.38, 0.41, 0.34), Color(0.33, 0.36, 0.3)],   # Feldmütze M43: feldgrau, dunkler
	[Color(0.58, 0.55, 0.42), Color(0.52, 0.48, 0.33)],   # Pilotka: ausgeblichen, khaki
]
## Fallschirmjäger (Elite der Wehrmacht, Vorlage des Nutzers vom 22.12.2026): Knochensack
## in Splitter- oder Sumpftarn, Sprunghose, Springerstiefel, Helm M38 blank, mit Tarnbezug,
## Netz oder Laub, häufig mit Bandelier. Farben der Hose, Helme und Lederzeug zur Auswahl.
const FJ_VARIANTS: Dictionary = {
	"camo": [0, 1],
	"trousers": [Color(0.4, 0.42, 0.36), Color(0.37, 0.39, 0.33), Color(0.43, 0.43, 0.37)],
	"helmet": [Color(0.32, 0.34, 0.31), Color(0.28, 0.3, 0.27)],
	"helmet_camo": [-1, 2, 0, 1],
	"bandolier_color": [Color(0.36, 0.38, 0.29), Color(0.42, 0.4, 0.3)],
	"chance": {"helmet_band": 0.35, "helmet_foliage": 0.3},
}
## Sowjetischer Sturmtrupp (Vorlage des Nutzers, Frontsoldat 1943): Kirsa-Stiefel statt
## Wickelgamaschen, immer mit Mantelrolle, Gasmaskentasche.
const STURM_BOOTS: Color = Color(0.07, 0.065, 0.06)
const SKIN: Color = Color(0.86, 0.70, 0.57)
const WOOD: Color = Color(0.40, 0.25, 0.13)
const METAL: Color = Color(0.13, 0.13, 0.14)

## Haltungen der Waffe im Raum des Oberkörpers: Position des Griffs und Drehung (Euler).
const HOLD_LOW := [Vector3(0.1, 0.24, -0.26), Vector3(-0.4, 0.15, 0.0)]       # schussbereit gesenkt
const HOLD_AIM := [Vector3(0.1, 0.43, -0.14), Vector3(0.0, 0.0, 0.0)]         # im Anschlag
const HOLD_RUN := [Vector3(0.02, 0.32, -0.22), Vector3(0.75, 0.55, 0.35)]     # quer vor der Brust
const HOLD_RELOAD := [Vector3(0.06, 0.22, -0.3), Vector3(-0.15, 0.5, 0.9)]    # gekippt zum Nachladen
## Im Liegen liegt die Brust bei z = -0.13 des Oberkörpers auf dem Boden (+z zeigt
## dann nach oben). Der Griff sitzt knapp über Schulterhöhe, damit Schaft, Lauf und
## Abzugsbügel über dem Boden bleiben; nur Magazine und Zweibeine reichen bis an
## den Boden. Im Anschlag liegt der Lauf waagerecht.
const HOLD_PRONE := [Vector3(0.1, 0.5, 0.02), Vector3(PI / 2.0 - 0.08, 0.0, 0.0)]
const HOLD_PRONE_AIM := [Vector3(0.1, 0.64, 0.03), Vector3(PI / 2.0, 0.0, 0.0)]
const RELOAD_TIME: float = 2.2
## Dauer der Wurfanimation; die Granate verlässt die Hand nach THROW_RELEASE Sekunden.
const THROW_TIME: float = 1.0
const THROW_RELEASE: float = 0.55
## Wurfhand im Raum des Oberkörpers: ausholen, loslassen, nachschwingen.
const THROW_WINDUP := Vector3(0.3, 0.62, 0.32)
const THROW_OUT := Vector3(0.12, 0.74, -0.32)
const THROW_FOLLOW := Vector3(-0.06, 0.3, -0.36)
## Höchstzahl abgerissener Körperteile, die noch fliegen oder rollen; kommen mehr
## dazu, verschwinden die ältesten davon. Liegt ein Teil still (nach
## [constant GIB_REST_TIME] s), wird es eingefroren und zählt nicht mehr mit:
## Es bleibt bis zum Rundenende liegen.
const MAX_GIBS := 40
## Nach so vielen Sekunden liegt ein abgerissenes Teil still und wird eingefroren.
const GIB_REST_TIME: float = 6.0
## So lange (s) nach dem Tod werden die Teile des Körpers zu einem einzigen Mesh
## zusammengefasst ([CorpseBaker]): nach dem Fallen, dem Ablegen der Glieder und
## der Blutlache. Danach kostet die Leiche kaum noch Rechenzeit.
const CORPSE_BAKE_DELAY: float = 3.0
## Schatten der Leichen (wie bei lebenden Soldaten an; aus spart weitere Zeit).
const CORPSE_SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
## Durchmesser der Blutlache unter einem Toten (m, von–bis).
const POOL_SIZE := Vector2(1.2, 1.8)
## Faktor für den Durchmesser der Blutlache, wenn eine Explosion Teile abreißt.
const BLAST_POOL_FACTOR: float = 2.0
## Körperteile, die [method dismember] abtrennen kann.
const LIMBS: Array[StringName] = [&"head", &"arm_l", &"arm_r", &"leg_l", &"leg_r"]
const AIM_HOLD_TIME: float = 2.5
## Schwer verwundet: Dauer (s) des Hinfallens und des Herumrollens auf den Rücken.
const DOWN_TIME: float = 0.7
const ROLL_OVER_TIME: float = 1.1
## Durchmesser (m, von–bis) und Wachstumszeit (s) der Blutlache unter einem
## schwer Verwundeten; stirbt er, kommt die größere des Toten dazu.
const DOWNED_POOL_SIZE := Vector2(0.7, 1.0)
const DOWNED_POOL_TIME: float = 30.0
## Ablage der Waffe neben einem schwer Verwundeten (m, zur Seite und Höhe).
const DROP_SIDE: float = 0.75
const DROP_HEIGHT: float = 0.05
## Spannweite der Eigenheiten je Soldat (siehe _roll_variation).
const CADENCE_RANGE := Vector2(0.9, 1.1)        # Schritttakt (× Schritte pro Meter)
const STANCE_DELAY_RANGE := Vector2(0.04, 0.32) # Reaktionszeit beim Haltungswechsel (s)

## Untypisiert: nach einem Weltwechsel können hier freigegebene Knoten liegen.
static var _gibs: Array = []

var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _upper_arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _weapon_holder: Node3D
var _muzzle: Node3D
var _grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # links, rechts (im Raum der Waffe)

var _walk_phase: float = 0.0
var _lie: float = 0.0
var _run: float = 0.0
var _aim: float = 0.0
var _aim_timer: float = 0.0
var _forced_run: int = -1   # -1 = nach Geschwindigkeit, 0 = nein, 1 = ja
var _forced_aim: bool = false
var _reload_t: float = -1.0
var _recoil: float = 0.0
var _hit: float = 0.0
var _hit_side: float = 1.0
var _dead: bool = false
var _time: float = 0.0
var _look_yaw: float = 0.0
var _look_target: float = 0.0
var _next_look: float = 2.0
var _last_yaw: float = 0.0
var _hold_pos: Vector3 = HOLD_LOW[0]
var _hold_quat: Quaternion = Quaternion.from_euler(HOLD_LOW[1])
var _faction: int = 0
var _throw_t: float = -1.0
var _hand_grenade: MeshInstance3D
var _lost: Dictionary = {}
var _pool_factor: float = 1.0

# Eigenheiten dieses Soldaten (einmal je Soldat gewürfelt, siehe _roll_variation)
var _rng := RandomNumberGenerator.new()
var _cadence: float = 1.0       # Schritttakt
var _swing: float = 1.0         # Ausschlag der Beine und des Oberkörpers
var _breath_rate: float = 1.7   # Atemzüge (rad/s)
var _sway_rate: float = 0.45    # Gewicht verlagern (rad/s)
var _sway_phase: float = 0.0
var _sway_amp: float = 1.0
var _lean: float = 0.0          # Grundneigung des Oberkörpers nach vorne/hinten
var _tilt: float = 0.0          # Kopf leicht schräg
var _look_range: float = 0.7    # wie weit er sich umsieht
var _blend: float = 12.0        # wie schnell er in eine neue Pose geht
var _hold_offset: Vector3 = Vector3.ZERO
var _prone_splay: Array[float] = [0.25, 0.25]
var _kneel_lean: float = 0.0
# Schwer verwundet am Boden (siehe play_downed)
var _downed: bool = false
var _wounded_pose: WoundedPose
var _down: float = 0.0                 # 0 = normale Haltung, 1 = liegt verwundet
var _down_backwards: bool = true       # auf den Rücken gefallen (sonst nach vorne)
var _roll_over: float = 0.0            # nach vorne gefallen: 0 = Bauch, 1 = Rücken
var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _weapon_tween: Tween
# Haltungswechsel kommen mit einer kleinen, je Soldat eigenen Verzögerung im Bild an.
var _shown_stance: int = -1
var _wanted_stance: int = -1
var _stance_wait: float = 0.0
## Uniform und Ausrüstung dieses Soldaten (Ergebnis von [method uniform_for] in [method build]).
var _uniform: Dictionary = {}


# ---------------------------------------------------------------- Aufbau

## [param variation_seed] ≥ 0 macht die Eigenheiten des Soldaten reproduzierbar (Tests),
## sonst werden sie zufällig gewürfelt.
## [param squad_type] (Kennung aus [SquadTypes], leer = Standard) wählt die Ausstattung:
## deutsche Elite als Fallschirmjäger, sowjetische Sturm- und Elitetrupps als Sturmtruppen,
## Sanitätstrupps mit Rotkreuz-Armbinden.
func build(faction: int, weapon_id: StringName, variation_seed: int = -1, squad_type: StringName = &"") -> void:
	_faction = faction
	_roll_variation(variation_seed)
	var looks := RandomNumberGenerator.new()
	if variation_seed >= 0:
		looks.seed = hash(variation_seed * 7919 + 17)
	else:
		looks.randomize()
	var body_look := looks.randi_range(0, BODY_LOOKS - 1)
	var head_look := looks.randi_range(0, HEAD_LOOKS - 1)
	if style_for(faction, squad_type) != &"fj" and looks.randf() < CAP_CHANCE:
		head_look = HEAD_LOOKS + looks.randi_range(0, CAP_LOOKS - 1)
	var u := uniform_for(faction, weapon_id, body_look, head_look, squad_type)
	_uniform = u
	_body = _pivot(self, Vector3.ZERO)
	_hips = _pivot(_body, Vector3(0.0, STAND_HIP, 0.0))
	_part(_hips, &"hips", u)

	for side: float in [-1.0, 1.0]:
		var thigh := _pivot(_hips, Vector3(0.1 * side, 0.0, 0.0))
		_part(thigh, &"thigh", u)
		var shin := _pivot(thigh, Vector3(0.0, -THIGH, 0.0))
		_part(shin, &"shin", u)
		_thighs.append(thigh)
		_shins.append(shin)

	_torso = _pivot(_hips, Vector3.ZERO)
	_part(_torso, &"torso", u)
	_head = _pivot(_torso, Vector3(0.0, 0.55, 0.0))
	_part(_head, &"head", u)

	for i in 2:
		var upper := _pivot(_torso, SHOULDERS[i])
		_part(upper, &"upper_arm", u)
		var fore := _pivot(upper, Vector3(0.0, -UPPER_ARM, 0.0))
		_part(fore, &"forearm_l" if i == 0 else &"forearm_r", u)
		_upper_arms.append(upper)
		_forearms.append(fore)

	# Granate in der Wurfhand (nur während des Wurfs sichtbar)
	_hand_grenade = MeshInstance3D.new()
	_hand_grenade.mesh = SoldierMeshes.grenade(0 if faction == 0 else 1, material_for)
	_hand_grenade.position = Vector3(0.0, -0.31, 0.0)
	_hand_grenade.rotation = Vector3(0.0, 0.0, PI)
	_hand_grenade.layers = 2
	_hand_grenade.visible = false
	_forearms[1].add_child(_hand_grenade)

	_weapon_holder = _pivot(_torso, HOLD_LOW[0])
	_build_weapon(_weapon_holder, weapon_id)
	var length := weapon_length(weapon_id)
	_grips[1] = Vector3(0.0, -0.04, 0.02)                        # rechte Hand am Griff
	_grips[0] = Vector3(0.0, -0.03, -minf(0.42, length * 0.4))   # linke Hand vorne am Schaft
	_last_yaw = global_rotation.y if is_inside_tree() else 0.0


## Würfelt die Eigenheiten: Phasen und Rhythmen streuen so weit, dass Soldaten
## im Gleichschritt nach wenigen Schritten auseinanderlaufen, Posen nur so wenig,
## dass Zielen, Deckung und Mündungsposition unverändert funktionieren.
func _roll_variation(variation_seed: int) -> void:
	if variation_seed >= 0:
		_rng.seed = variation_seed
	else:
		_rng.randomize()
	_time = _rng.randf() * 100.0
	_walk_phase = _rng.randf() * TAU
	_cadence = _rng.randf_range(CADENCE_RANGE.x, CADENCE_RANGE.y)
	_swing = _rng.randf_range(0.88, 1.12)
	_breath_rate = _rng.randf_range(1.4, 2.0)
	_sway_rate = _rng.randf_range(0.32, 0.62)
	_sway_phase = _rng.randf() * TAU
	_sway_amp = _rng.randf_range(0.6, 1.4)
	_lean = _rng.randf_range(-0.035, 0.035)
	_tilt = _rng.randf_range(-0.06, 0.06)
	_look_range = _rng.randf_range(0.45, 0.85)
	_next_look = _rng.randf_range(0.3, 5.0)
	_blend = _rng.randf_range(9.0, 15.0)
	_hold_offset = Vector3(_rng.randf_range(-0.015, 0.015), _rng.randf_range(-0.02, 0.02), _rng.randf_range(-0.015, 0.015))
	_prone_splay = [_rng.randf_range(0.17, 0.33), _rng.randf_range(0.17, 0.33)]
	_kneel_lean = _rng.randf_range(-0.06, 0.06)


## Liefert Uniform und Ausrüstung dieses Soldaten (leer vor [method build]),
## z. B. [code]"style"[/code], [code]"headgear"[/code], [code]"kit"[/code]. Nur lesen.
func get_uniform() -> Dictionary:
	return _uniform


## Uniform und Ausrüstung eines Soldaten: Grundfarben aus [constant UNIFORMS], dazu die
## Ausprägung [param body_look] (Rock, Hose, Lederzeug, Beutel, Zeltbahn, Kochgeschirr,
## Gamaschen, Mantelrolle) und [param head_look] (Helmfarbe, Tarnband, Haare; ab
## [constant HEAD_LOOKS] eine Mütze statt Helm). Die Taschen am Koppel richten sich nach der
## Waffe (Schlüssel "kit": rifle, smg, mg), die Ausstattung nach [param squad_type] (siehe
## [method style_for]). Gleiche Eingaben ergeben immer dasselbe Wörterbuch.
static func uniform_for(faction: int, weapon_id: StringName, body_look: int, head_look: int,
		squad_type: StringName = &"") -> Dictionary:
	var u: Dictionary = (UNIFORMS[faction] as Dictionary).duplicate()
	var opts: Dictionary = UNIFORM_VARIANTS[faction]
	var chance: Dictionary = opts["chance"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(faction * 1000 + body_look)
	var tunic: Array = opts["tunic"][rng.randi() % (opts["tunic"] as Array).size()]
	u["tunic"] = tunic[0]
	u["collar"] = tunic[1]
	u["boards"] = (tunic[0] as Color).darkened(0.22)
	for f: String in ["trousers", "gear", "bag", "pouch", "flask", "zeltbahn_color", "gaiter_color", "roll"]:
		if opts.has(f):
			var list: Array = opts[f]
			u[f] = list[rng.randi() % list.size()]
	for f: String in ["mess_tin", "zeltbahn", "gaiters", "roll_on"]:
		if chance.has(f):
			u[f] = rng.randf() < float(chance[f])
	rng.seed = hash(faction * 1000 + 500 + head_look)
	var helmets: Array = opts["helmet"]
	var hair: Array = opts["hair"]
	u["helmet"] = helmets[rng.randi() % helmets.size()]
	u["hair"] = hair[rng.randi() % hair.size()]
	if chance.has("helmet_band"):
		u["helmet_band"] = rng.randf() < float(chance["helmet_band"])
	u["kit"] = gear_kit(weapon_id)
	var style := style_for(faction, squad_type)
	u["style"] = style
	if style == &"fj":
		_apply_fj(u, body_look, head_look)
	elif style == &"sturm":
		u["boot_style"] = "march"
		u["boots"] = STURM_BOOTS
		u["roll_on"] = true
		u["gasmask"] = true
	if squad_type == &"medic":
		u["medic_band"] = true
	if head_look >= HEAD_LOOKS:
		u["headgear"] = &"cap_m43" if faction == 0 else &"pilotka"
		var caps: Array = CAP_COLORS[faction]
		u["cap"] = caps[(head_look - HEAD_LOOKS) % caps.size()]
		u.erase("helmet_band")
	return u


## Ausstattung eines Soldaten: &"fj" (deutsche Elite: Fallschirmjäger), &"sturm"
## (sowjetische Sturm- und Elitetrupps) oder &"line" (alle anderen).
static func style_for(faction: int, squad_type: StringName) -> StringName:
	if faction == 0 and squad_type == &"elite":
		return &"fj"
	if faction == 1 and (squad_type == &"assault" or squad_type == &"elite"):
		return &"sturm"
	return &"line"


## Fallschirmjäger-Ausstattung aus [constant FJ_VARIANTS] in [param u] eintragen.
static func _apply_fj(u: Dictionary, body_look: int, head_look: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(7000 + body_look)
	var camo: int = FJ_VARIANTS["camo"][body_look % 2]
	u["camo"] = camo
	u["tunic"] = SoldierMeshes.CAMO[camo][0]
	u["collar"] = u["tunic"]
	u["boards"] = u["tunic"]
	var trousers: Array = FJ_VARIANTS["trousers"]
	u["trousers"] = trousers[rng.randi() % trousers.size()]
	var bandolier: Array = FJ_VARIANTS["bandolier_color"]
	u["bandolier_color"] = bandolier[rng.randi() % bandolier.size()]
	var chance: Dictionary = FJ_VARIANTS["chance"]
	u["bandolier"] = body_look % 3 != 2  # zwei Drittel der Ausprägungen
	u["boot_style"] = "jump"
	u["boots"] = Color(0.1, 0.08, 0.06)
	u["zeltbahn"] = false
	u["gaiters"] = false
	rng.seed = hash(7500 + head_look)
	u["headgear"] = &"m38"
	var hc: Array = FJ_VARIANTS["helmet_camo"]
	var cover: int = hc[rng.randi() % hc.size()]
	u["helmet_camo"] = cover
	var helmets: Array = FJ_VARIANTS["helmet"]
	u["helmet"] = helmets[rng.randi() % helmets.size()] if cover < 0 else SoldierMeshes.CAMO[cover][0] * Color(0.92, 0.92, 0.92)
	u["helmet_band"] = rng.randf() < float(chance["helmet_band"])
	u["helmet_foliage"] = rng.randf() < float(chance["helmet_foliage"])


## Taschen am Koppel für eine Waffe: &"smg" (MP und Sturmgewehr: Magazintaschen),
## &"mg" (MG-Schütze: Pistolen- und Werkzeugtasche), sonst &"rifle" (Patronentaschen).
static func gear_kit(weapon_id: StringName) -> StringName:
	var kind: StringName = Weapons.get_data(weapon_id)["kind"] if Weapons.has_weapon(weapon_id) else &"rifle"
	match kind:
		&"smg", &"assault_rifle": return &"smg"
		&"mg": return &"mg"
	return &"rifle"


## Länge der Waffe in Metern: aus den Spieldaten, sonst aus der Tabelle der Modelle.
static func weapon_length(weapon_id: StringName) -> float:
	if Weapons.has_weapon(weapon_id):
		return Weapons.get_data(weapon_id)["length"]
	return SoldierMeshes.WEAPON_LENGTHS.get(weapon_id, 1.1)


func _part(parent: Node3D, name: StringName, u: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = SoldierMeshes.part(_faction, name, u, material_for)
	mi.layers = 2   # Visuelle Ebene 2: Blut- und Brandflecken am Boden färben Soldaten nicht
	parent.add_child(mi)
	return mi


func _build_weapon(parent: Node3D, weapon_id: StringName) -> void:
	var length := weapon_length(weapon_id)
	var rear := 0.25           # Kolbenende liegt hinter dem Halter (+Z)
	var front := rear - length # Mündung (-Z)
	_muzzle = _pivot(parent, Vector3(0.0, 0.015, front))
	var mi := MeshInstance3D.new()
	mi.mesh = SoldierMeshes.weapon(weapon_id, length, material_for)
	mi.layers = 2
	parent.add_child(mi)


# ---------------------------------------------------------------- Animation

## stance: 0 = stehen, 1 = hocken, 2 = liegen. speed in m/s.
func update_pose(stance: int, speed: float, delta: float) -> void:
	if _dead or _body == null or delta <= 0.0:
		return
	if _downed:
		_update_downed(delta)
		return
	_time += delta
	stance = _delayed_stance(stance, delta)
	var moving := speed > 0.1

	# Drehen auf der Stelle erkennen: dann kleine Trippelschritte
	var yaw := global_rotation.y
	var turn_rate := absf(angle_difference(_last_yaw, yaw)) / delta
	_last_yaw = yaw
	var shuffle := not moving and stance != 2 and turn_rate > 0.8

	# Rennen und Zielen weich überblenden
	var run_target := 0.0
	if stance == 0 and moving:
		run_target = float(_forced_run) if _forced_run >= 0 else smoothstep(RUN_START, RUN_FULL, speed)
	_run = move_toward(_run, run_target, delta * 4.0)
	_aim_timer = maxf(_aim_timer - delta, 0.0)
	var aim_target := 1.0 if (_aim_timer > 0.0 or _forced_aim) else 0.0
	aim_target *= 1.0 - _run
	if moving and stance != 2:
		aim_target *= 0.6
	if _reload_t >= 0.0 or _throw_t >= 0.0:
		aim_target = 0.0
	_aim = move_toward(_aim, aim_target, delta * 5.0)
	var throw_w := 0.0
	var throw_k := 0.0
	if _throw_t >= 0.0:
		_throw_t += delta
		throw_k = clampf(_throw_t / THROW_TIME, 0.0, 1.0)
		throw_w = smoothstep(0.0, 0.15, throw_k) * (1.0 - smoothstep(0.85, 1.0, throw_k))
		_hand_grenade.visible = _throw_t < THROW_RELEASE
		if _throw_t >= THROW_TIME:
			_throw_t = -1.0
			_hand_grenade.visible = false

	# Schrittphase: Schrittlänge je Gangart
	var stride := 0.75
	match stance:
		0:
			stride = lerpf(0.75, 1.15, _run)
		1:
			stride = 0.5
		2:
			stride = 0.32
	stride /= _cadence
	if moving:
		_walk_phase += delta * speed * PI / stride
	elif shuffle:
		_walk_phase += delta * minf(turn_rate, 6.0) * 2.5
	var ph := _walk_phase
	var gait := (1.0 if moving else (0.35 if shuffle else 0.0)) * _swing
	var breath := sin(_time * _breath_rate)
	var sway := sin(_time * _sway_rate + _sway_phase) * _sway_amp

	# Umsehen im Stand
	if not moving and _aim < 0.1:
		_next_look -= delta
		if _next_look <= 0.0:
			_next_look = _rng.randf_range(2.0, 6.0)
			_look_target = _rng.randf_range(-_look_range, _look_range) if _rng.randf() < 0.6 else 0.0
	else:
		_look_target = 0.0
	_look_yaw = lerpf(_look_yaw, _look_target, 1.0 - exp(-3.0 * delta))

	var hip_y := STAND_HIP
	var hip_x := 0.0
	var hip_yaw := 0.0
	var thigh := [0.0, 0.0]
	var thigh_z := [-0.04, 0.04]
	var shin := [0.0, 0.0]
	var torso := Vector3.ZERO
	var head := Vector3(0.0, _look_yaw, _tilt)
	var lie := 0.0

	match stance:
		0:
			var amp := lerpf(0.45, 0.85, _run) * gait
			var knee := lerpf(0.7, 1.7, _run) * gait
			for i in 2:
				var p := ph + PI * float(i)
				thigh[i] = amp * sin(p) + 0.15 * _run * gait
				shin[i] = -0.12 * gait - knee * maxf(0.0, cos(p))
			hip_y = STAND_HIP - lerpf(0.02, 0.07, _run) * gait - lerpf(0.02, 0.05, _run) * absf(sin(ph)) * gait
			hip_yaw = -lerpf(0.06, 0.12, _run) * sin(ph) * gait
			torso.x = lerpf(-0.05, -0.32, _run) * gait - 0.03 + _lean + 0.015 * breath
			torso.y = lerpf(0.08, 0.16, _run) * sin(ph) * gait
			if not moving:
				hip_x = 0.025 * sway   # Gewicht verlagern
				torso.z = -0.02 * sway
		1:
			if moving:
				for i in 2:
					var p := ph + PI * float(i)
					thigh[i] = 0.65 + 0.4 * sin(p)
					shin[i] = -1.05 - 0.4 * maxf(0.0, cos(p))
				hip_y = 0.7 - 0.03 * absf(sin(ph))
				torso.x = -0.45 + _lean
				torso.y = 0.06 * sin(ph)
			else:
				thigh = [1.4, -0.09]     # links Knie oben, rechts kniet
				shin = [-1.75, -1.48]
				hip_y = 0.53
				torso.x = -0.18 + _kneel_lean + 0.02 * breath
				torso.z = 0.015 * sway
		2:
			lie = 1.0
			for i in 2:
				var p := ph + PI * float(i)
				thigh[i] = 0.1 + 0.25 * sin(p) * gait
				thigh_z[i] = (_prone_splay[i] + 0.3 * maxf(0.0, sin(p)) * gait) * (-1.0 if i == 0 else 1.0)
				shin[i] = -0.25 - 0.9 * maxf(0.0, sin(p)) * gait
			torso.z = 0.08 * sin(ph) * gait
			torso.x = 0.01 * breath
			head.x = 0.6   # Kopf heben, nach vorne schauen

	# Zielen: Kopf an die Waffe
	head.x += -0.12 * _aim * (1.0 - lie)
	head.y = lerpf(head.y, 0.08, _aim)
	head.z = 0.1 * _aim * (1.0 - lie)

	var w := 1.0 - exp(-_blend * delta)
	_hips.position.y = lerpf(_hips.position.y, hip_y, w)
	_hips.position.x = lerpf(_hips.position.x, hip_x, w)
	_hips.rotation.y = lerpf(_hips.rotation.y, hip_yaw, w)
	for i in 2:
		_thighs[i].rotation.x = lerpf(_thighs[i].rotation.x, thigh[i], w)
		_thighs[i].rotation.z = lerpf(_thighs[i].rotation.z, thigh_z[i], w)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, shin[i], w)

	# Rückstoß und Zusammenzucken klingen schnell ab
	_recoil *= exp(-22.0 * delta)
	_hit *= exp(-5.0 * delta)
	torso.x += (0.05 * _recoil + 0.4 * _hit) * (1.0 - lie)
	torso.z += 0.25 * _hit * _hit_side
	head.x += 0.3 * _hit
	# Wurf: Oberkörper dreht nach rechts hinten, dann kräftig nach vorne
	if throw_w > 0.0:
		var twist := lerpf(0.55, -0.45, smoothstep(0.4, 0.62, throw_k))
		var lean := lerpf(0.12, -0.3, smoothstep(0.4, 0.65, throw_k))
		torso.y += twist * throw_w * (1.0 - lie)
		torso.x += lean * throw_w * (1.0 - lie)
		head.y -= twist * 0.6 * throw_w
	_torso.rotation = _torso.rotation.lerp(torso, w)
	_head.rotation = _head.rotation.lerp(head, w)

	# Liegen: ganzen Körper an den Füßen nach vorne kippen und zur Mitte schieben.
	_lie = lerpf(_lie, lie, 1.0 - exp(-6.0 * delta))
	_body.rotation = Vector3(-PI / 2.0 * _lie, 0.0, 0.0)
	_body.position = Vector3(0.0, 0.13 * _lie, 0.85 * _lie)
	if _down > 0.0:
		# Nach der Versorgung aus der Verwundetenlage aufstehen
		_down = move_toward(_down, 0.0, delta / ROLL_OVER_TIME)
		_blend_body_down()

	_update_weapon(delta, ph, gait, w, throw_w, breath)
	_solve_arms(throw_w, throw_k)


## Haltungswechsel (Hinlegen, Aufstehen) erreichen jeden Soldaten mit eigener
## kurzer Verzögerung, so fällt ein Trupp nicht im selben Bild zu Boden.
## Die erste Haltung gilt sofort.
func _delayed_stance(stance: int, delta: float) -> int:
	if _shown_stance < 0:
		_shown_stance = stance
		_wanted_stance = stance
		return stance
	if stance != _wanted_stance:
		_wanted_stance = stance
		_stance_wait = _rng.randf_range(STANCE_DELAY_RANGE.x, STANCE_DELAY_RANGE.y)
	if _wanted_stance != _shown_stance:
		_stance_wait -= delta
		if _stance_wait <= 0.0:
			_shown_stance = _wanted_stance
	return _shown_stance


## Haltung, die das Modell gerade zeigt (mit Reaktionsverzögerung, −1 vor dem ersten Bild).
func get_shown_stance() -> int:
	return _shown_stance


## Waffe zwischen den Haltungen überblenden, dazu Nachladen und Rückstoß.
func _update_weapon(delta: float, ph: float, gait: float, w: float, throw_w := 0.0, breath := 0.0) -> void:
	var pos: Vector3
	var quat: Quaternion
	var standing := 1.0 - _lie
	var low_pos: Vector3 = HOLD_LOW[0].lerp(HOLD_AIM[0], _aim).lerp(HOLD_RUN[0], _run)
	var low_q := Quaternion.from_euler(HOLD_LOW[1]).slerp(Quaternion.from_euler(HOLD_AIM[1]), _aim).slerp(Quaternion.from_euler(HOLD_RUN[1]), _run)
	var prone_pos: Vector3 = HOLD_PRONE[0].lerp(HOLD_PRONE_AIM[0], _aim)
	var prone_q := Quaternion.from_euler(HOLD_PRONE[1]).slerp(Quaternion.from_euler(HOLD_PRONE_AIM[1]), _aim)
	pos = prone_pos.lerp(low_pos, standing)
	quat = prone_q.slerp(low_q, standing)
	# Eigene Haltung der Waffe; im Anschlag liegt sie bei allen gleich an der Schulter.
	pos += _hold_offset * (1.0 - _aim)
	pos.y += 0.005 * breath * (1.0 - _aim)

	# Schritt-Wippen der Waffe
	pos.y += 0.015 * sin(ph * 2.0) * gait * standing
	if _lie > 0.5:
		pos.y += 0.06 * sin(ph) * gait   # beim Robben nach vorne schieben

	if _reload_t >= 0.0:
		_reload_t += delta
		var k := clampf(_reload_t / RELOAD_TIME, 0.0, 1.0)
		var r := sin(k * PI)
		pos = pos.lerp(HOLD_RELOAD[0] if standing > 0.5 else pos + Vector3(0.0, -0.1, 0.0), r)
		if standing > 0.5:
			quat = quat.slerp(Quaternion.from_euler(HOLD_RELOAD[1]), r)
		if _reload_t >= RELOAD_TIME:
			_reload_t = -1.0

	# Beim Wurf hält die linke Hand die Waffe gesenkt an der Seite
	if throw_w > 0.0:
		pos = pos.lerp(Vector3(-0.2, 0.1, -0.18), throw_w)
		quat = quat.slerp(Quaternion.from_euler(Vector3(-0.9, 0.3, 0.2)), throw_w)

	_hold_pos = _hold_pos.lerp(pos, w)
	_hold_quat = _hold_quat.slerp(quat, w)
	var b := Basis(_hold_quat)
	_weapon_holder.transform = Transform3D(b.rotated(b.x, 0.12 * _recoil), _hold_pos + b.z * 0.07 * _recoil)


## Arme per Zwei-Knochen-IK an die Griffpunkte der Waffe legen.
func _solve_arms(throw_w := 0.0, throw_k := 0.0) -> void:
	for i in 2:
		var target: Vector3 = _weapon_holder.transform * _grips[i]
		if i == 0 and throw_w > 0.0:
			target = _weapon_holder.transform * Vector3(0.0, -0.04, -0.12)
		if i == 1 and throw_w > 0.0:
			var t := throw_k * THROW_TIME
			var path: Vector3
			if t < 0.45:
				path = target.lerp(THROW_WINDUP, smoothstep(0.0, 0.45, t))
			elif t < THROW_RELEASE:
				path = THROW_WINDUP.lerp(THROW_OUT, smoothstep(0.45, THROW_RELEASE, t))
			else:
				path = THROW_OUT.lerp(THROW_FOLLOW, smoothstep(THROW_RELEASE, 0.8, t))
			target = target.lerp(path, throw_w)
		if i == 0 and _reload_t >= 0.0:
			# Linke Hand holt Munition aus der Tasche am Gürtel und kommt zurück
			var k := clampf(_reload_t / RELOAD_TIME, 0.0, 1.0)
			var pouch := Vector3(-0.1, 0.08, -0.16)
			target = target.lerp(pouch, smoothstep(0.1, 0.4, k) * (1.0 - smoothstep(0.6, 0.9, k)))
		_solve_arm(i, target)


func _solve_arm(i: int, target: Vector3) -> void:
	var s: Vector3 = SHOULDERS[i]
	var to := target - s
	var reach := UPPER_ARM + FOREARM - 0.002
	var d := clampf(to.length(), 0.08, reach)
	var dir := to.normalized() if to.length_squared() > 1e-8 else Vector3.DOWN
	var pole: Vector3 = ELBOW_POLES[i].normalized()
	var pole_dir := pole - dir * dir.dot(pole)
	if pole_dir.length_squared() < 1e-6:
		pole_dir = Vector3.BACK
	pole_dir = pole_dir.normalized()
	var cos_a := (UPPER_ARM * UPPER_ARM + d * d - FOREARM * FOREARM) / (2.0 * UPPER_ARM * d)
	var a := acos(clampf(cos_a, -1.0, 1.0))
	var elbow := s + (dir * cos(a) + pole_dir * sin(a)) * UPPER_ARM
	var hand := s + dir * d
	var upper_t := Transform3D(_limb_basis(elbow - s, pole_dir), s)
	var fore_t := Transform3D(_limb_basis(hand - elbow, pole_dir), elbow)
	_upper_arms[i].transform = upper_t
	_forearms[i].transform = upper_t.affine_inverse() * fore_t


## Basis für ein Glied, das entlang seiner lokalen -Y-Achse zeigt.
func _limb_basis(segment: Vector3, hint: Vector3) -> Basis:
	var y := -segment.normalized()
	var x := y.cross(hint)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


# ---------------------------------------------------------------- Kampf und Befehle

## Optional: Laufstil vorgeben (true = rennen, false = gehen). Ohne Aufruf
## entscheidet die Geschwindigkeit (ab RUN_START m/s).
func set_running(on: bool) -> void:
	_forced_run = 1 if on else 0


## Optional: Waffe dauerhaft im Anschlag halten (z. B. solange ein Ziel bekämpft wird).
func set_aiming(on: bool) -> void:
	_forced_aim = on


## Optional: Nachlade-Animation (etwa 2,2 s).
func play_reload() -> void:
	if not _dead:
		_reload_t = 0.0


## Rückstoß bei jedem Schuss (beim MG bis zu 15-mal pro Sekunde). Hebt die Waffe in den Anschlag.
func play_fire() -> void:
	if _dead:
		return
	_recoil = 1.0
	_aim_timer = AIM_HOLD_TIME
	_aim = maxf(_aim, 0.7)


## Zusammenzucken bei einer Verwundung. Mit direction (Flugrichtung der Kugel,
## Welt) spritzt zusätzlich Blut aus der Wunde.
func play_hit(direction: Vector3 = Vector3.ZERO) -> void:
	if _dead:
		return
	_hit = 1.0
	_hit_side = -1.0 if randf() < 0.5 else 1.0
	if direction.length_squared() > 1e-6 and _torso:
		var wound := _torso.global_transform * Vector3(randf_range(-0.12, 0.12), randf_range(0.15, 0.45), 0.0)
		PixelFX.blood_burst(_world(), wound, direction, 0.35)


## Schwer verwundet: Fällt in Richtung der Kugel ([param direction] in
## Weltkoordinaten), lässt die Waffe fallen, dreht sich auf den Rücken und windet
## sich vor Schmerzen ([WoundedPose]), bis [method play_death] oder
## [method play_recover] folgt. [method update_pose] läuft währenddessen weiter.
func play_downed(direction: Vector3) -> void:
	if _dead or _downed or _body == null:
		return
	_downed = true
	_wounded_pose = WoundedPose.new(_rng)
	_throw_t = -1.0
	_reload_t = -1.0
	_recoil = 0.0
	_hand_grenade.visible = false
	# Wer schon liegt oder von hinten getroffen wird, fällt nach vorne und rollt herum
	_down_backwards = _lie < 0.5 and (global_basis.inverse() * direction).z >= 0.0
	_down = 0.0
	_roll_over = 0.0
	for i in 2:
		_hands[i] = _weapon_holder.transform * _grips[i]
	if not is_inside_tree():
		return
	PixelFX.blood_burst(_world(), _torso.global_transform * Vector3(0.0, 0.2, 0.0), direction, 0.5)
	get_tree().create_timer(1.2).timeout.connect(_spawn_downed_pool)
	_drop_weapon()


## Anteil der Zeit bis zum Verbluten, der verstrichen ist (0 bis 1): Der
## Verwundete bewegt sich immer schwächer.
func set_bleeding(progress: float) -> void:
	if _wounded_pose:
		_wounded_pose.bleeding = clampf(progress, 0.0, 1.0)


## Der schwer Verwundete wurde versorgt: nimmt die Waffe wieder auf und steht auf.
func play_recover() -> void:
	if _dead or not _downed:
		return
	_downed = false
	if _weapon_tween:
		_weapon_tween.kill()
	_weapon_holder.top_level = false
	_hold_pos = _weapon_holder.position
	_hold_quat = _weapon_holder.quaternion
	_lie = 0.0 if _down_backwards else 1.0


## Bild eines schwer Verwundeten: hinfallen, dann sich winden.
func _update_downed(delta: float) -> void:
	_down = move_toward(_down, 1.0, delta / DOWN_TIME)
	if _down >= 1.0:
		_roll_over = move_toward(_roll_over, 1.0, delta / ROLL_OVER_TIME)
	_wounded_pose.advance(delta)
	var w := 1.0 - exp(-7.0 * delta)
	_hips.position = _hips.position.lerp(Vector3(0.0, STAND_HIP, 0.0), w)
	_hips.rotation.y = lerpf(_hips.rotation.y, 0.0, w)
	for i in 2:
		_thighs[i].rotation.x = lerpf(_thighs[i].rotation.x, _wounded_pose.thigh[i], w)
		_thighs[i].rotation.z = lerpf(_thighs[i].rotation.z, 0.1 * (-1.0 if i == 0 else 1.0), w)
		_shins[i].rotation.x = lerpf(_shins[i].rotation.x, _wounded_pose.shin[i], w)
	_torso.rotation = _torso.rotation.lerp(_wounded_pose.torso, w)
	_head.rotation = _head.rotation.lerp(_wounded_pose.head, w)
	for i in 2:
		_hands[i] = _hands[i].lerp(_wounded_pose.hands[i], w)
		_solve_arm(i, _hands[i])
	_body.rotation = Vector3(-PI / 2.0 * _lie, 0.0, 0.0)
	_body.position = Vector3(0.0, 0.13 * _lie, 0.85 * _lie)
	_blend_body_down()


## Überblendet die Lage des ganzen Körpers von der normalen Haltung zur Lage
## eines schwer Verwundeten (Anteil [member _down]). Rückwärts gefallen zeigt der
## Kopf nach hinten, sonst nach vorne; dann rollt er noch vom Bauch auf den Rücken.
func _blend_body_down() -> void:
	var side := 1.0 if _down_backwards else -1.0
	var turned := _wounded_pose.roll
	if not _down_backwards:
		turned = lerpf(0.0, PI + _wounded_pose.roll, smoothstep(0.0, 1.0, _roll_over))
	var lying := Quaternion(Vector3.RIGHT, side * PI / 2.0) * Quaternion(Vector3.UP, turned)
	# Auf der Seite liegt die Körpermitte höher als auf dem Rücken
	var spot := Vector3(0.0, 0.13 + 0.1 * absf(sin(turned)), -0.85 * side)
	var fall := _down * _down   # beschleunigt fallen
	_body.quaternion = _body.quaternion.slerp(lying, fall)
	_body.position = _body.position.lerp(spot, fall)


## Die Waffe fällt neben den Verwundeten und bleibt dort auf der Seite liegen.
func _drop_weapon() -> void:
	_weapon_holder.top_level = true
	var side := DROP_SIDE * (1.0 if _rng.randf() < 0.5 else -1.0)
	var spot := global_transform * Vector3(side, 0.0, _rng.randf_range(-0.4, 0.4))
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP, spot + Vector3.DOWN * 2.0, PhysicsLayers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		spot = hit["position"]
	var yaw := global_rotation.y + _rng.randf_range(-0.8, 0.8)
	var lying := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, PI / 2.0)
	_weapon_tween = create_tween().set_parallel(true)
	_weapon_tween.tween_property(_weapon_holder, "position", spot + Vector3.UP * DROP_HEIGHT, 0.5) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_weapon_tween.tween_property(_weapon_holder, "quaternion", lying, 0.5)


## Fällt in Richtung der Kugel ([param direction] in Weltkoordinaten), in einer
## von drei Arten: nach hinten/vorne kippen, in die Knie sacken, sich wegdrehen.
## Danach wird update_pose nicht mehr aufgerufen; der Körper bleibt liegen.
func play_death(direction: Vector3) -> void:
	if _dead or _body == null:
		return
	_dead = true
	_throw_t = -1.0
	if _hand_grenade:
		_hand_grenade.visible = false
	# Blutlache unter dem Körper, wächst langsam; danach den Körper zusammenfassen
	if is_inside_tree():
		get_tree().create_timer(1.2).timeout.connect(_spawn_pool)
		get_tree().create_timer(CORPSE_BAKE_DELAY).timeout.connect(_bake_corpse)
	var local := global_basis.inverse() * direction
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3(0.0, 0.0, 1.0)
	local = local.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5))

	var tween := create_tween().set_parallel(true)
	for i in 2:
		var arm_end := Vector3(randf_range(1.2, 2.6), 0.0, 0.6 * (-1.0 if i == 0 else 1.0))
		tween.tween_property(_upper_arms[i], "rotation", arm_end, 0.6)
		tween.tween_property(_forearms[i], "rotation", Vector3(randf_range(-0.8, -0.2), 0.0, 0.0), 0.6)
	tween.tween_property(_head, "rotation", Vector3(randf_range(-0.3, 0.5), randf_range(-0.8, 0.8), 0.0), 0.6)
	if _downed:
		# Lag schon verwundet am Boden: erschlafft nur noch, die Waffe liegt daneben
		tween.tween_property(_torso, "rotation", Vector3(0.0, 0.0, randf_range(-0.15, 0.15)), 0.8)
		for i in 2:
			tween.tween_property(_thighs[i], "rotation", Vector3(0.05, 0.0, 0.2 * (-1.0 if i == 0 else 1.0)), 0.8)
			tween.tween_property(_shins[i], "rotation:x", -0.1, 0.8)
		_wounded_pose.roll = 0.0
		_down = 1.0
		_roll_over = 1.0
		var lying := _body.transform
		_blend_body_down()
		var rest := _body.transform
		_body.transform = lying
		tween.tween_property(_body, "quaternion", rest.basis.get_rotation_quaternion(), 0.8)
		tween.tween_property(_body, "position", rest.origin, 0.8)
		tween.chain().tween_callback(_settle_limbs)
		return
	# Waffe rutscht aus den Händen
	tween.tween_property(_weapon_holder, "rotation", _weapon_holder.rotation + Vector3(0.0, 0.3, 1.3), 0.5).set_delay(0.2)
	tween.tween_property(_weapon_holder, "position", _weapon_holder.position + Vector3(0.25, -0.2, 0.1), 0.5).set_delay(0.2)

	if _lie > 0.5:
		# Liegt schon: nur zusammensacken
		tween.tween_property(_torso, "rotation", Vector3(0.15, 0.0, randf_range(-0.2, 0.2)), 0.4)
		for i in 2:
			tween.tween_property(_thighs[i], "rotation:z", 0.15 * (-1.0 if i == 0 else 1.0), 0.4)
		tween.chain().tween_callback(_settle_limbs)
		return

	var kind := randi() % 3
	var axis := Vector3.UP.cross(local).normalized()
	var fall := Quaternion(axis, PI / 2.0 - 0.08)
	var t := 0.75 if _hips.position.y > 0.7 else 0.5
	var delay := 0.0
	match kind:
		1:
			# In die Knie sacken, dann nach vorne kippen
			delay = 0.35
			fall = Quaternion(Vector3.RIGHT, -PI / 2.0 + 0.1)
			tween.tween_property(_hips, "position:y", 0.45, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			for i in 2:
				tween.tween_property(_thighs[i], "rotation:x", 1.3, 0.35)
				tween.tween_property(_shins[i], "rotation:x", -2.0, 0.35)
			tween.tween_property(_torso, "rotation:x", -0.4, 0.35)
		2:
			# Wegdrehen und seitlich fallen
			var spin := randf_range(1.0, 2.0) * (-1.0 if randf() < 0.5 else 1.0)
			fall = Quaternion(Vector3.UP, spin) * fall
			tween.tween_property(_torso, "rotation:y", spin * 0.3, t)
		_:
			tween.tween_property(_hips, "position:y", 0.75, t * 0.5)
			tween.tween_property(_torso, "rotation:x", -0.25 if local.z < 0.0 else 0.2, t)
			for i in 2:
				tween.tween_property(_thighs[i], "rotation:x", 0.35 if i == 0 else 0.05, t)
				tween.tween_property(_shins[i], "rotation:x", -0.6 if i == 0 else -0.15, t)
	tween.tween_property(_body, "quaternion", fall, t).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_body, "position", Vector3(0.0, 0.12, 0.0), t).set_delay(delay)
	if kind == 1:
		for i in 2:
			tween.tween_property(_thighs[i], "rotation:x", 0.2, t).set_delay(delay)
			tween.tween_property(_shins[i], "rotation:x", -0.5, t).set_delay(delay)
	tween.chain().tween_callback(_settle_limbs)


## Nach dem Fallen: Arme und Beine, die in die Luft ragen, auf den Boden legen.
## Jedes Glied (Knochenachse lokal −Y) wird so gedreht, dass es waagerecht und
## leicht nach unten zeigt; Kinder werden nach dem Elternteil berechnet.
func _settle_limbs() -> void:
	if _body == null or not is_inside_tree():
		return
	var along := _body.global_basis * Vector3.DOWN   # Richtung Füße
	along.y = 0.0
	if along.length_squared() < 0.01:
		along = global_basis * Vector3.BACK
	along = along.normalized()
	var chains: Array = []
	for i in 2:
		chains.append([_upper_arms[i], _forearms[i]])
		chains.append([_thighs[i], _shins[i]])
	var nodes: Array[Node3D] = []
	var saved: Array[Transform3D] = []
	var targets: Array[Quaternion] = []
	for chain in chains:
		for node: Node3D in chain:
			if not is_instance_valid(node) or not node.is_visible_in_tree():
				continue
			nodes.append(node)
			saved.append(node.transform)
			var d := (node.global_basis * Vector3.DOWN).normalized()
			if d.y < -0.15:
				targets.append(node.quaternion)
				continue
			var h := Vector3(d.x, 0.0, d.z)
			h = h.normalized() if h.length_squared() > 0.04 else along
			var goal := (h + Vector3(0.0, -0.15, 0.0)).normalized()
			var rot := Basis(Quaternion(d, goal))
			var gb := node.global_basis
			node.global_basis = (rot * gb.orthonormalized()).scaled_local(gb.get_scale())
			targets.append(node.quaternion)
	for k in range(nodes.size() - 1, -1, -1):
		nodes[k].transform = saved[k]
	if nodes.is_empty():
		return
	var tw := create_tween().set_parallel(true)
	for k in nodes.size():
		tw.tween_property(nodes[k], "quaternion", targets[k], 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Wurfanimation (THROW_TIME s). Die Granate verlässt die Hand nach THROW_RELEASE s;
## Gameplay erzeugt sie dann an get_hand_position(). target dient nur der Optik,
## smoke zeigt eine Rauchgranate in der Hand.
func play_throw(_target: Vector3 = Vector3.ZERO, smoke: bool = false) -> void:
	if _dead or _body == null or _lost.has(&"arm_r"):
		return
	_hand_grenade.mesh = SoldierMeshes.grenade(2 if smoke else (0 if _faction == 0 else 1))
	_throw_t = 0.0
	_reload_t = -1.0
	_aim_timer = 0.0


## Wurfhand (rechts) in Weltkoordinaten.
func get_hand_position() -> Vector3:
	if _forearms.size() > 1 and _forearms[1].is_inside_tree():
		return _forearms[1].global_transform * Vector3(0.0, -0.3, 0.0)
	return global_position + Vector3(0.0, 1.5, 0.0)


## Kopf in Weltkoordinaten (auch im Liegen).
func get_head_position() -> Vector3:
	if _head and _head.is_inside_tree():
		return _head.global_position
	return global_position + Vector3(0.0, 1.6, 0.0)


## Reißt ein Körperteil ab: &"head", &"arm_l", &"arm_r", &"leg_l", &"leg_r".
## Das Teil fliegt als Physik-Stück (Ebene 0, Maske 1) in Richtung direction
## (Welt) davon, dazu Blut, Blutstrahl aus dem Stumpf und Flecken am Boden.
## false, wenn das Teil schon fehlt. Vor play_death aufrufen.
func dismember(part: StringName, direction: Vector3) -> bool:
	if _body == null or _lost.has(part) or not is_inside_tree():
		return false
	var node: Node3D
	var stump_parent: Node3D
	var stump_pos: Vector3
	var stump_up: Vector3
	match part:
		&"head":
			node = _head
			stump_parent = _torso
			stump_pos = Vector3(0.0, 0.6, 0.0)
			stump_up = Vector3.UP
		&"arm_l", &"arm_r":
			var i := 0 if part == &"arm_l" else 1
			node = _upper_arms[i]
			stump_parent = _torso
			stump_pos = SHOULDERS[i] + Vector3(0.03 * (1.0 if i == 0 else -1.0), -0.03, 0.0)
			stump_up = Vector3(-1.0 if i == 0 else 1.0, 0.2, 0.0).normalized()
			if i == 1:
				_hand_grenade.visible = false
				_throw_t = -1.0
		&"leg_l", &"leg_r":
			var j := 0 if part == &"leg_l" else 1
			node = _thighs[j]
			stump_parent = _hips
			stump_pos = node.position + Vector3(0.0, -0.08, 0.0)
			stump_up = Vector3.DOWN
		_:
			return false
	_lost[part] = true
	_pool_factor = BLAST_POOL_FACTOR
	var world := _world()
	var dir := direction
	if dir.length_squared() < 1e-6:
		dir = global_basis.z
	dir = dir.normalized()

	# Abgerissenes Teil als Physik-Körper mit Kopien der Meshes
	var gib := _gib_of(node, 4.0 if part == &"head" else 6.0)
	var cap := _wound()
	var shape := CollisionShape3D.new()
	if part == &"head":
		cap.rotation = Vector3(PI, 0.0, 0.0)
		cap.position = Vector3(0.0, -0.02, 0.0)
		var sphere := SphereShape3D.new()
		sphere.radius = 0.13
		shape.shape = sphere
		shape.position = Vector3(0.0, 0.1, 0.0)
	else:
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.065
		capsule.height = 0.6 if part.begins_with("arm") else 0.95
		shape.shape = capsule
		shape.position = Vector3(0.0, -capsule.height * 0.45, 0.0)
	gib.add_child(cap)
	gib.add_child(shape)
	_fling(gib, node, dir)
	PixelFX.blood_spurt(cap, 0.8)

	# Am Körper: Teil ausblenden, Stumpf zeigen, Blut
	node.visible = false
	var stump := _wound()
	stump_parent.add_child(stump)
	stump.position = stump_pos
	stump.basis = Basis(Vector3.RIGHT, PI) if stump_up.y < -0.99 else Basis(Quaternion(Vector3.UP, stump_up))
	var joint := stump.global_position
	PixelFX.blood_burst(world, joint, dir, 1.0)
	PixelFX.blood_spurt(stump, 2.5)
	return true


## Zerreißt den ganzen Körper (direkter Treffer einer Granate): Kopf, Arme,
## Beine, Rumpf, Becken und Waffe fliegen als einzelne Physik-Stücke in Richtung
## [param direction] (Welt) auseinander; vom Körper bleibt nur die Blutlache.
## Vor [method play_death] aufrufen.
func tear_apart(direction: Vector3) -> void:
	if _body == null or not _hips.visible or not is_inside_tree():
		return
	var dir := direction if direction.length_squared() > 1e-6 else global_basis.z
	dir = dir.normalized()
	for part in LIMBS:
		dismember(part, _scattered(dir))
	_fling_piece(_weapon_holder, 4.0, dir)
	# Bauchwunde an beiden Hälften, dann erst der Rumpf und zuletzt das Becken
	for half: Node3D in [_torso, _hips]:
		var wound := _wound()
		half.add_child(wound)
		wound.position = Vector3(0.0, 0.08, 0.0)
		if half == _torso:
			wound.position.y = -0.17
			wound.rotation.x = PI
		wound.scale = Vector3(3.2, 1.6, 2.0)
	PixelFX.blood_burst(_world(), _torso.global_position, dir, 1.0)
	_fling_piece(_torso, 25.0, dir)
	_fling_piece(_hips, 15.0, dir)


## Wirft [param node] mit allem, was daran noch sichtbar ist, als Physik-Stück
## davon und blendet ihn am Körper aus.
func _fling_piece(node: Node3D, mass: float, dir: Vector3) -> void:
	var gib := _gib_of(node, mass)
	var box := AABB()
	for child in gib.get_children():
		var mi := child as MeshInstance3D
		var part_box := mi.transform * mi.mesh.get_aabb()
		box = box.merge(part_box) if box.has_volume() else part_box
	var shape := CollisionShape3D.new()
	if box.get_longest_axis_index() == Vector3.AXIS_Y:
		# Der Rumpf soll umfallen und liegen, nicht auf den Schultern stehen
		var capsule := CapsuleShape3D.new()
		capsule.radius = minf(box.size.x, box.size.z) * 0.5
		capsule.height = box.size.y
		shape.shape = capsule
	else:
		var solid := BoxShape3D.new()
		solid.size = box.size.maxf(0.04)
		shape.shape = solid
	shape.position = box.get_center()
	gib.add_child(shape)
	_fling(gib, node, _scattered(dir))
	node.visible = false


## Streut die Flugrichtung [param dir] der Teile eines zerrissenen Körpers.
func _scattered(dir: Vector3) -> Vector3:
	return (dir + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))).normalized()


## Physik-Stück mit Kopien aller Meshes, die unter [param node] noch sichtbar
## sind (schon abgerissene Teile nicht), im Raum von [param node].
func _gib_of(node: Node3D, mass: float) -> RigidBody3D:
	var gib := RigidBody3D.new()
	gib.collision_layer = 0
	gib.collision_mask = 1
	gib.mass = mass
	gib.angular_damp = 1.5
	gib.linear_damp = 0.3
	var inv := node.global_transform.affine_inverse()
	var open: Array[Node] = node.get_children()
	while not open.is_empty():
		var child := open.pop_back() as Node3D
		if child == null or not child.visible or child == _hand_grenade:
			continue
		open.append_array(child.get_children())
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.layers = 2
		copy.transform = inv * mi.global_transform
		gib.add_child(copy)
	return gib


## Hängt [param gib] an der Stelle von [param node] in die Welt und schleudert
## es in Richtung [param dir].
func _fling(gib: RigidBody3D, node: Node3D, dir: Vector3) -> void:
	_world().add_child(gib)
	gib.global_transform = node.global_transform
	gib.linear_velocity = dir * randf_range(3.0, 6.5) + Vector3.UP * randf_range(2.0, 4.5)
	gib.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-8, 8), randf_range(-12, 12))
	_register_gib(gib)


## Neue Wundfläche (Stumpf), zeigt nach +Y.
func _wound() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = SoldierMeshes.part(_faction, &"stump", {}, material_for)
	mi.layers = 2
	return mi


static func _register_gib(gib: RigidBody3D) -> void:
	_gibs = _gibs.filter(is_instance_valid)
	_gibs.append(gib)
	while _gibs.size() > MAX_GIBS:
		var old: Variant = _gibs.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	# Nach dem Liegenbleiben einfrieren (spart Physik-Rechenzeit) und aus der
	# Höchstzahl nehmen: Liegende Teile bleiben bis zum Rundenende.
	gib.get_tree().create_timer(GIB_REST_TIME).timeout.connect(_settle_gib.bind(gib))


## Ein abgerissenes Teil liegt still: einfrieren, nicht mehr mitzählen, dann
## wie eine Leiche zu einem Mesh zusammenfassen (ein Zeichenaufruf je Teil).
static func _settle_gib(gib: Variant) -> void:
	if not is_instance_valid(gib):
		return
	(gib as RigidBody3D).freeze = true
	_gibs.erase(gib)
	_bake_gib(gib)


## Fasst die Meshes eines liegenden Teils zusammen, höchstens so viele je Bild
## wie [CorpseBaker] erlaubt; sonst kurz darauf noch einmal.
static func _bake_gib(gib: Variant) -> void:
	if not is_instance_valid(gib):
		return
	var body := gib as RigidBody3D
	if CorpseBaker.take_frame_slot():
		CorpseBaker.bake(body, CORPSE_SHADOW)
	elif body.is_inside_tree():
		body.get_tree().create_timer(0.02).timeout.connect(_bake_gib.bind(body))


## Blutlache unter dem Toten, wächst langsam. Sie gehört zur Leiche und bleibt
## liegen (zählt nicht zur Höchstzahl der Bodenflecken). Hat eine Explosion
## Teile abgerissen, ist sie [constant BLAST_POOL_FACTOR]-mal so breit.
func _spawn_pool() -> void:
	var world := _world()
	if world and _torso:
		PixelFX.decal(world, _torso.global_position, randf_range(POOL_SIZE.x, POOL_SIZE.y) * _pool_factor, &"pool", 6.0, true)


## Kleine Blutlache unter einem schwer Verwundeten, wächst sehr langsam.
func _spawn_downed_pool() -> void:
	if _downed and not _dead and is_inside_tree():
		PixelFX.decal(_world(), _torso.global_position, randf_range(DOWNED_POOL_SIZE.x, DOWNED_POOL_SIZE.y),
				&"pool", DOWNED_POOL_TIME)


## Leiche fertig: alle sichtbaren Teile zu einem Mesh zusammenfassen
## ([CorpseBaker]). Sind schon andere Leichen in diesem Bild dran, im nächsten.
func _bake_corpse() -> void:
	if not is_inside_tree() or _body == null:
		return
	if not CorpseBaker.take_frame_slot():
		get_tree().process_frame.connect(_bake_corpse, CONNECT_ONE_SHOT)
		return
	CorpseBaker.bake(self, CORPSE_SHADOW)


## Knoten, unter den Effekte und Körperteile gehängt werden (die laufende Szene).
func _world() -> Node3D:
	if not is_inside_tree():
		return null
	var scene := get_tree().current_scene as Node3D
	if scene:
		return scene
	return get_parent() as Node3D


## Mündung der Waffe in Weltkoordinaten (Start von Leuchtspur und Mündungsblitz).
func get_muzzle_position() -> Vector3:
	if _muzzle and _muzzle.is_inside_tree():
		return _muzzle.global_position
	return global_position + Vector3(0.0, 1.4, 0.0)


# ---------------------------------------------------------------- Hilfsfunktionen

## Schmutz-Shader (siehe assets/shaders/grime.gdshader): entsättigt, Dreck, Schlamm bis zu den Knien.


## Material für eine Farbe (siehe SoldierMeshes.material_for).
static func material_for(c: Color) -> ShaderMaterial:
	return SoldierMeshes.material_for(c)


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n
