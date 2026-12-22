class_name SoldierTreatingState
extends SoldierState
## Zustand "Versorgt Verwundeten": Der Sanitäter kniet neben einem schwer
## Verwundeten. Nach [constant TREAT_TIME] steht der Patient wieder auf
## ([method Soldier.treat]) und der Sanitäter steht bereit. Solange er kniet,
## kämpft er nicht und der Patient blutet nicht weiter.

## Dauer der Versorgung in Sekunden.
const TREAT_TIME: float = 6.0

## Der Patient.
var _patient: Soldier
## Restzeit der Versorgung (s).
var _time_left: float = TREAT_TIME
## Restzeit bis zur nächsten Handbewegung (s).
var _gesture_left: float = 0.0


## Erzeugt den Zustand für den Sanitäter [param soldier] am Verwundeten [param patient].
func _init(soldier: Soldier, patient: Soldier) -> void:
	super(soldier)
	_patient = patient


## Wendet sich dem Patienten zu.
func enter() -> void:
	_soldier.face_towards(_patient.global_position)


## Keine Bewegung; die Versorgung läuft. Stirbt der Patient vorher (z. B. durch
## eine Explosion), endet sie.
func physics_update(delta: float) -> Vector3:
	if not is_instance_valid(_patient) or not _patient.is_downed():
		_soldier.change_state(SoldierIdleState.new(_soldier))
		return Vector3.ZERO
	_gesture_left -= delta
	if _gesture_left <= 0.0:
		_gesture_left = SoldierModel.RELOAD_TIME
		_soldier.call_model(&"play_reload")  # die Hand greift zur Tasche und zurück
	_time_left -= delta
	if _time_left <= 0.0:
		_patient.treat()
		_soldier.change_state(SoldierIdleState.new(_soldier))
	return Vector3.ZERO


## Beim Versorgen kniet der Sanitäter.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.CROUCH


## Wer versorgt, kämpft nicht.
func can_engage() -> bool:
	return false


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Versorgt Verwundeten"
