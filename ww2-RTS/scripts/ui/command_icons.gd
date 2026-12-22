class_name CommandIcons
extends RefCounted
## Piktogramme der Befehlsleiste und der Truppleiste.
##
## Die Zeichen stehen als kleine SVG-Bilder im Code (24 × 24 Einheiten, weiße
## Linien) und werden beim ersten Gebrauch in eine Textur umgewandelt. So
## braucht es keine Bilddateien mit Import-Einstellungen. Weiß, damit ein
## [Button] sie in den Farben seines Zustands einfärben kann (gesperrt = blass).
##
## Entwurfsmuster: [b]Flyweight[/b]. Jede Textur gibt es nur einmal je Kennung
## und Größe; alle Knöpfe teilen sie sich.

## Kantenlänge der Piktogramme in der Befehlsleiste (Pixel).
const DEFAULT_SIZE: int = 28

## Linienstil, den alle Zeichen gemeinsam haben.
const _STYLE: String = "fill='none' stroke='#ffffff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'"

## SVG-Inhalt je Kennung (ohne den äußeren svg-Rahmen).
const SHAPES: Dictionary = {
	# Bewegen: ein Pfeil nach vorn.
	&"move": "<path d='M3 12h15M12 6l6 6-6 6'/>",
	# Rennen: zwei Pfeilspitzen und Tempostriche.
	&"run": "<path d='M9 5l7 7-7 7M15 5l7 7-7 7M2 9h4M2 15h4'/>",
	# Angreifen: Fadenkreuz.
	&"attack": "<circle cx='12' cy='12' r='7'/><path d='M12 2v5M12 17v5M2 12h5M17 12h5'/>"
		+ "<circle cx='12' cy='12' r='1.2' fill='#ffffff'/>",
	# Halt: Stoppschild (Achteck mit Balken).
	&"stop": "<path d='M8 3h8l5 5v8l-5 5H8l-5-5V8z'/><path d='M7.5 12h9' stroke-width='3'/>",
	# Feuer halten: Patrone, durchgestrichen.
	&"hold_fire": "<path d='M10 19v-8c0-3 1-5 2-6 1 1 2 3 2 6v8zM10 15h4'/>"
		+ "<circle cx='12' cy='12' r='10'/><path d='M5 19L19 5'/>",
	# Stehen: aufrechte Figur über dem Boden.
	&"stand": "<circle cx='12' cy='4' r='2'/><path d='M12 7v7M12 14l-3 6M12 14l3 6M8 10l4-2 4 2M3 21h18'/>",
	# Hocken: geduckte Figur, ein Knie am Boden.
	&"crouch": "<circle cx='10' cy='8' r='2'/><path d='M10 11l1 5M11 16h5v4M11 16l-3 4M10 12l5 1M3 21h18'/>",
	# Liegen: flach liegende Figur.
	&"prone": "<circle cx='5' cy='15' r='2'/><path d='M8 17h10M18 17l4 1M9 16l4-3h3M2 21h20'/>",
	# Auto: Kreispfeil (Soldaten wählen selbst) um eine kleine Figur.
	&"auto": "<path d='M20 12a8 8 0 1 1-2.3-5.6M20 4v4h-4'/>"
		+ "<circle cx='12' cy='9' r='1.5'/><path d='M12 11v3M10 17l2-3 2 3'/>",
	# Eingliedern: ein einzelner Soldat läuft zurück zu seinem Trupp.
	&"rejoin": "<circle cx='4' cy='12' r='2'/><path d='M7 12h7M11 9l3 3-3 3'/>"
		+ "<circle cx='19' cy='6' r='2'/><circle cx='19' cy='12' r='2'/><circle cx='19' cy='18' r='2'/>",
	# Stellung bauen: Sandsackwall.
	&"build": "<rect x='2' y='16' width='6' height='4' rx='2'/><rect x='9' y='16' width='6' height='4' rx='2'/>"
		+ "<rect x='16' y='16' width='6' height='4' rx='2'/><rect x='5.5' y='12' width='6' height='4' rx='2'/>"
		+ "<rect x='12.5' y='12' width='6' height='4' rx='2'/><rect x='9' y='8' width='6' height='4' rx='2'/>",
	# Räumen: Axt (schräger Stiel, keilförmiges Blatt nach links oben).
	&"clear": "<path d='M3 21L18 6'/><path d='M16.5 7.5L12 1Q8 2 6.5 6L13.5 10.5z' fill='#ffffff'/>",
	# Graben ausheben: Spaten, der in eine Grube sticht (Erdhaufen daneben).
	&"dig": "<path d='M2 20h6l2-4h4l2 4h6'/><path d='M12 15V4M9 4h6'/>"
		+ "<path d='M10 15h4l-2 4z' fill='#ffffff'/>",
	# Ausrichten: Figur von oben mit Blickpfeil, darum ein Drehpfeil.
	&"face": "<circle cx='9' cy='15' r='3'/><path d='M11 13l7-7M13 6h5v5'/>"
		+ "<path d='M3 10a8 8 0 0 1 4-6'/>",
	# Handgranate: Stielhandgranate im Wurfbogen.
	&"grenade": "<path d='M3 20Q8 6 19 5' stroke-dasharray='2 3'/>"
		+ "<rect x='15' y='13' width='6' height='6' rx='1.5' fill='#ffffff'/><path d='M18 13V8'/>",
	# Rauchgranate: quellende Wolke über einer kleinen Dose.
	&"smoke": "<path d='M6 14a4 4 0 0 1-.5-7.9A5 5 0 0 1 15 4.5a4.5 4.5 0 0 1 3.5 9.5z'/>"
		+ "<rect x='9.5' y='17' width='5' height='5' rx='1' fill='#ffffff'/>",
}

## Bereits erzeugte Texturen ("kennung@größe" -> Texture2D).
static var _cache: Dictionary = {}


## Liefert alle Kennungen, für die es ein Zeichen gibt.
static func ids() -> Array:
	return SHAPES.keys()


## Liefert, ob es für [param id] ein Zeichen gibt.
static func has_icon(id: StringName) -> bool:
	return SHAPES.has(id)


## Liefert das SVG-Dokument für [param id] (leer, wenn es keins gibt).
static func svg_for(id: StringName) -> String:
	if not SHAPES.has(id):
		return ""
	return "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24'><g %s>%s</g></svg>" % [_STYLE, SHAPES[id]]


## Liefert das Piktogramm [param id] als quadratische Textur mit der
## Kantenlänge [param pixels] oder [code]null[/code], wenn es keins gibt.
static func texture(id: StringName, pixels: int = DEFAULT_SIZE) -> Texture2D:
	var key := "%s@%d" % [id, pixels]
	if _cache.has(key):
		return _cache[key]
	var svg := svg_for(id)
	if svg == "":
		return null
	var image := Image.new()
	if image.load_svg_from_string(svg, float(pixels) / 24.0) != OK:
		push_error("CommandIcons: Piktogramm „%s“ ließ sich nicht erzeugen" % id)
		return null
	var result := ImageTexture.create_from_image(image)
	_cache[key] = result
	return result
