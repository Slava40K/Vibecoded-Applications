@abstract
class_name TankMachineGun
extends TankWeaponStation
## Maschinengewehr eines Panzers (gemeinsame Basis von [TankCoaxialMg] und
## [TankBowMg]).
##
## Die Panzer-MGs sind bewusst wie die MGs der Trupps gebaut: dieselben
## Waffendaten aus [Weapons] (MG 34, DP-28), derselbe [WeaponHandler]
## (Feuerstöße, Gurt bzw. Magazin, Nachladen), dieselbe Rechnung der
## Trefferchance ([MountedHitChance]) und dieselbe Schussausführung
## ([MountedShotResolver]: Fehlschüsse, Hindernisse, Niederhaltung,
## Leuchtspur jede dritte Kugel). Sie schießen nur auf Soldaten.

## Trefferchance-Modell für eingebaute Waffen.
var _hit_chance: MountedHitChance = MountedHitChance.new()


## Gibt einen Schuss auf den Soldaten [param target] ab.
func _fire_at(target: Node3D, shot_index: int) -> void:
	var soldier := target as Soldier
	var muzzle := get_muzzle_position()
	_play_muzzle_flash()
	_tank.get_shot_resolver().fire_mounted(_weapon, muzzle, _tank.get_bounding_radius(), soldier,
			_hit_chance.chance(_weapon, muzzle, soldier) * _tank.get_fire_stability(), shot_index, _tank.get_faction())


## Hook: zeigt das Mündungsfeuer dieses MGs am Modell.
@abstract func _play_muzzle_flash() -> void
