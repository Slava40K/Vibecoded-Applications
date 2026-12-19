class_name Weapons
## Waffendaten. Länge in Metern (historisch), die Kampfwerte sind Platzhalter
## und werden in Schritt 3 (Kampf) genutzt und abgestimmt.

const DATA: Dictionary = {
	&"kar98k": {"name": "Karabiner 98k", "kind": &"rifle", "length": 1.11,
		"range": 500.0, "fire_interval": 1.6, "magazine": 5},
	&"mp40": {"name": "MP 40", "kind": &"smg", "length": 0.83,
		"range": 120.0, "fire_interval": 0.12, "magazine": 32},
	&"mg34": {"name": "MG 34", "kind": &"mg", "length": 1.22,
		"range": 800.0, "fire_interval": 0.067, "magazine": 50},
	&"mosin": {"name": "Mosin-Nagant M1891/30", "kind": &"rifle", "length": 1.23,
		"range": 500.0, "fire_interval": 1.8, "magazine": 5},
	&"ppsh41": {"name": "PPSch-41", "kind": &"smg", "length": 0.84,
		"range": 120.0, "fire_interval": 0.06, "magazine": 71},
	&"dp28": {"name": "DP-28", "kind": &"mg", "length": 1.27,
		"range": 800.0, "fire_interval": 0.11, "magazine": 47},
}

# [Fraktion][Rolle] -> Waffe. Fraktion: 0 = deutsch, 1 = sowjetisch.
# Rolle: 0 = Schütze, 1 = Truppführer, 2 = MG-Schütze.
const LOADOUT: Array = [
	[&"kar98k", &"mp40", &"mg34"],
	[&"mosin", &"ppsh41", &"dp28"],
]


static func for_role(faction: int, role: int) -> StringName:
	return LOADOUT[faction][role]


static func get_data(id: StringName) -> Dictionary:
	return DATA[id]
