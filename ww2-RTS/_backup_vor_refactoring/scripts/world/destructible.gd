class_name Destructible
extends StaticBody3D
## Objekt, das umgeworfen werden kann (Bäume, Zäune).
## Der Ursprung des Objekts muss am Fuß liegen, dort kippt es.

signal destroyed

@export var fall_duration: float = 0.9

var is_destroyed: bool = false


func _ready() -> void:
	# Ebene 3 (Wert 4) = zerstörbare Objekte. Soldaten kollidieren damit, Bodenklicks treffen sie.
	collision_layer = 4


## Wirft das Objekt in Richtung from_direction um und schaltet die Kollision ab.
func knock_down(from_direction: Vector3 = Vector3.FORWARD) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	# Keine Ebene mehr: wird bei der nächsten Navigationsberechnung ignoriert.
	collision_layer = 0

	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)

	var dir := Vector3(from_direction.x, 0.0, from_direction.z)
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	# Drehachse so, dass die Spitze in Richtung dir fällt.
	var axis := Vector3.UP.cross(dir).normalized()
	var start_basis := global_basis

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(
		func(t: float) -> void: global_basis = Basis(axis, t * deg_to_rad(88.0)) * start_basis,
		0.0, 1.0, fall_duration)
	# Danach Wegfindung neu berechnen, damit man über das umgestürzte Objekt laufen kann.
	tween.tween_callback(func() -> void: get_tree().call_group(&"nav_regions", &"request_rebake"))
	destroyed.emit()
