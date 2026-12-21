shader_type spatial;
// Pixel-Mündungsfeuer (Graphics-Modelling): eine Stichflamme (shape 0) oder
// ein gezackter Feuerstern (shape 1) aus großen Pixeln in vier Glutfarben.
// Der Ablauf kommt je Instanz über "progress" (0 = Schuss, 1 = erloschen) und
// läuft in "frames" Einzelbildern ab wie eine gezeichnete Animation: Die
// Flamme schießt heraus, zerfasert, kühlt von Weiß über Gelb und Orange zu
// Rot ab und hinterlässt einzelne dunkle Rauchpixel.
// Undurchsichtig mit verstreuten Pixeln statt echter Transparenz (wie
// pixel_particle.gdshader), deshalb keine Sortierfehler.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://assets/shaders/pixel_common.gdshaderinc"

uniform int shape = 0;                      // 0 = Stichflamme entlang u, 1 = Stern
uniform vec2 pixels = vec2(28.0, 14.0);     // Pixel über Länge und Breite
uniform float frames = 7.0;                 // Einzelbilder des Ablaufs
uniform float glow = 1.6;                   // Leuchtkraft der heißen Farben
uniform float spikes = 6.0;                 // Zacken des Sterns
uniform vec3 color_core : source_color = vec3(1.0, 0.98, 0.86);
uniform vec3 color_hot : source_color = vec3(1.0, 0.83, 0.36);
uniform vec3 color_mid : source_color = vec3(1.0, 0.5, 0.12);
uniform vec3 color_edge : source_color = vec3(0.72, 0.2, 0.06);
uniform vec3 color_smoke : source_color = vec3(0.2, 0.18, 0.16);
uniform int facing = 0;                     // 0 = fest, 1 = zur Kamera gedreht (Stern), 2 = um die Rohrachse zur Kamera gedreht (Stichflamme)

instance uniform float progress = 0.0;      // 0..1 Ablauf des Schusses
instance uniform float seed = 0.0;          // Zufall je Schuss

void vertex() {
	if (facing == 1) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	} else if (facing == 2) {
		// Die Fläche liegt entlang der Rohrachse (−z) und dreht sich um diese
		// Achse zur Kamera, damit die Flamme von jeder Seite voll zu sehen ist.
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec3 axis = MODEL_MATRIX[2].xyz;
		vec3 across = cross(normalize(axis), INV_VIEW_MATRIX[3].xyz - origin);
		across = length(across) > 0.0001 ? normalize(across) : normalize(MODEL_MATRIX[0].xyz);
		vec3 world = origin + axis * VERTEX.z + across * VERTEX.x * length(MODEL_MATRIX[0].xyz);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	}
}

// Hitze 0..1 der Stichflamme an der Stelle q (u entlang der Flamme, v quer).
float jet_heat(vec2 q, vec2 cell, float frame, float p) {
	float across = abs(q.y * 2.0 - 1.0);
	// Die Flamme schießt in den ersten Bildern heraus; jede Pixelzeile reicht
	// verschieden weit, das ergibt die Zungen an der Spitze.
	float tongue = px_noise(vec2(cell.y * 0.8 + seed * 7.0, frame * 1.9 + seed));
	float reach = mix(0.45, 1.0, smoothstep(0.0, 0.3, p)) * (0.62 + 0.38 * tongue);
	float s = q.x / reach;
	if (s >= 1.0) {
		return -1.0;
	}
	// Hüllkurve: schmal an der Mündung, bauchig im ersten Drittel, spitz am Ende.
	float envelope = mix(0.22, 1.0, sin(3.14159 * pow(s, 0.55))) * (1.0 - pow(s, 4.0));
	envelope *= 0.82 + 0.3 * px_noise(vec2(cell.x * 0.45 + frame * 2.3, seed * 3.0));
	float heat = (envelope - across) / max(envelope, 0.05);
	// Löcher reißen die Flamme zur Spitze hin auf.
	float tear = px_noise(vec2(cell.x * 0.5 - frame * 1.3, cell.y * 0.7 + seed * 2.0));
	heat -= max(tear - 0.5, 0.0) * 1.5 * s;
	return heat * (0.62 + 0.38 * (1.0 - s));
}

// Hitze 0..1 des Sterns an der Stelle q (Mitte bei 0,5).
float star_heat(vec2 q, float frame, float p) {
	vec2 d = q - 0.5;
	float r = length(d) * 2.0;
	float k = (atan(d.y, d.x) / 6.28318 + 0.5) * spikes + seed;
	float id = floor(k);
	float side = 1.0 - abs(fract(k) - 0.5) * 2.0;
	float long_spike = px_hash2(vec2(mod(id, spikes) + 3.0, floor(seed * 17.0) + frame * 0.37));
	float radius = 0.36 + (0.25 + 0.75 * long_spike) * pow(side, 1.5) * 0.64;
	radius *= mix(0.6, 1.0, smoothstep(0.0, 0.25, p));
	return 1.0 - r / radius;
}

void fragment() {
	float frame = min(floor(progress * frames), frames - 1.0);
	float p = frame / frames;
	vec2 cell = floor(UV * pixels);
	vec2 q = (cell + 0.5) / pixels;
	float heat = shape == 0 ? jet_heat(q, cell, frame, p) : star_heat(q, frame, p);
	if (heat <= 0.0) {
		discard;
	}
	float grain = px_hash2(cell * 1.31 + vec2(seed * 5.0 + frame * 3.7, frame));
	// Abkühlen: erst langsam, dann schnell; die Glut zieht sich zum Kern zurück.
	float glowing = heat - p * p * 1.1 + (grain - 0.5) * 0.14;
	vec3 color;
	float light = 1.0;
	if (glowing > 0.58) {
		color = color_core;
		light = 1.0 + glow;
	} else if (glowing > 0.36) {
		color = color_hot;
		light = 1.0 + glow * 0.8;
	} else if (glowing > 0.15) {
		color = color_mid;
		light = 1.0 + glow * 0.5;
	} else if (glowing > 0.0) {
		color = color_edge;
		light = 1.0 + glow * 0.2;
	} else {
		// Erloschen: nur einzelne Rauchpixel bleiben stehen und werden weniger.
		if (p < 0.55 || grain > (1.0 - p) * 0.9 * smoothstep(-0.45, 0.0, glowing)) {
			discard;
		}
		color = color_smoke;
	}
	ALBEDO = color * light;
}
