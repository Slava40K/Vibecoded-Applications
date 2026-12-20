class_name PropRandom
extends RefCounted
## Reproduzierbarer Zufall für die Umgebungsgrafik (Graphics-Modelling).
##
## Alle Varianten (Baumart, Haustyp, Lage der Grashalme) hängen nur an der
## Position in der Welt. So sieht die Karte bei jedem Start gleich aus, ohne
## dass in [code]test_map.tscn[/code] etwas gespeichert werden muss, und zwei
## Rechner sehen dieselbe Welt.

## Liefert einen Startwert aus einer Weltposition (auf 10 cm gerundet) und
## einem [param salt], der verschiedene Verwendungen trennt.
static func seed_at(position: Vector3, salt: int = 0) -> int:
	var x := int(round(position.x * 10.0))
	var z := int(round(position.z * 10.0))
	return hash(Vector3i(x, z, salt))


## Liefert einen Zufallsgenerator mit festem Startwert für [param position].
static func generator_at(position: Vector3, salt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_at(position, salt)
	return rng


## Liefert einen Wert 0..1, der nur von der Gitterzelle (ix, iz) und [param salt] abhängt.
static func cell_value(ix: int, iz: int, salt: int = 0) -> float:
	return float(hash(Vector3i(ix, iz, salt)) & 0xFFFF) / 65535.0


## Weiches Rauschen 0..1 mit Flecken von etwa [param scale] Metern.
static func noise(x: float, z: float, scale: float, salt: int = 0) -> float:
	var gx := x / scale
	var gz := z / scale
	var ix := floori(gx)
	var iz := floori(gz)
	var fx := gx - float(ix)
	var fz := gz - float(iz)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(cell_value(ix, iz, salt), cell_value(ix + 1, iz, salt), fx)
	var b := lerpf(cell_value(ix, iz + 1, salt), cell_value(ix + 1, iz + 1, salt), fx)
	return lerpf(a, b, fz)
