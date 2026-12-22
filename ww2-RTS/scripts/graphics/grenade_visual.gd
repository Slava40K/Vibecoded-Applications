extends Node3D
## Optik einer Handgranate (Graphics-Modelling): 0 = Stielhandgranate M24, 1 = F-1,
## 2 = Rauchgranate.
## Ursprung im Schwerpunkt, Längsachse +Y. Physik macht der Eltern-RigidBody3D.

@export var kind: int = 0


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = SoldierMeshes.grenade(kind, func(c: Color) -> Material: return SoldierMeshes.material_for(c))
	mi.layers = 2
	add_child(mi)
