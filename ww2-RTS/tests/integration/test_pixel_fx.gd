extends "res://tests/framework/test_case.gd"
## Runde 5: Bodenflecken (PixelFX) und Leichenteile (SoldierModel) begrenzen ihre Zahl über
## statische Listen. Wird die Welt mit den Flecken gelöscht (Szenenwechsel, Neustart,
## jede Test-Sandbox), bleiben freigegebene Knoten in der Liste. Beim Kürzen der Liste
## (älteste entfernen) dürfen sie keinen Laufzeitfehler auslösen.


func _world() -> Node3D:
	var w := Node3D.new()
	add_child(w)
	return w


func test_decals_survive_world_change() -> void:
	PixelFX._decals.clear()
	var old := _world()
	for i in 5:
		PixelFX.decal(old, Vector3(i, 0, 0), 0.5, &"blood")
	old.free()  # z. B. Szenenwechsel: die Flecken sind weg, die Liste kennt sie noch
	var fresh := _world()
	for i in PixelFX.MAX_DECALS + 2:
		PixelFX.decal(fresh, Vector3(i * 0.1, 0, 0), 0.5, &"blood")
	assert_true(PixelFX._decals.size() <= PixelFX.MAX_DECALS, "höchstens MAX_DECALS Flecken")
	fresh.free()
	PixelFX._decals.clear()


func test_gibs_survive_world_change() -> void:
	SoldierModel._gibs.clear()
	var old := _world()
	for i in 3:
		var gib := RigidBody3D.new()
		old.add_child(gib)
		SoldierModel._register_gib(gib)
	old.free()
	var fresh := _world()
	for i in SoldierModel.MAX_GIBS + 2:
		var gib := RigidBody3D.new()
		fresh.add_child(gib)
		SoldierModel._register_gib(gib)
	assert_true(SoldierModel._gibs.size() <= SoldierModel.MAX_GIBS, "höchstens MAX_GIBS Teile")
	fresh.free()
	SoldierModel._gibs.clear()
