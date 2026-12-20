shader_type spatial;
// Pixel-Partikel (Graphics-Modelling): runde, ausgefranste Flecken aus wenigen
// großen Pixeln für Blut, Erde, Feuer und Rauch. Undurchsichtig mit Bayer-
// Dithering statt echter Transparenz, deshalb keine Sortierfehler.
// Farbe und Deckkraft kommen vom Partikelsystem (COLOR).
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://assets/shaders/pixel_common.gdshaderinc"

uniform float pixels = 6.0;                 // Pixel über die Breite eines Partikels
uniform float glow = 0.0;                   // > 0 lässt Feuer und Funken leuchten
uniform float ragged : hint_range(0.0, 1.0) = 0.6;  // ausgefranster Rand
uniform bool billboard = true;

varying float seed;

void vertex() {
	seed = float(INSTANCE_ID) * 7.31 + INSTANCE_CUSTOM.x * 3.7;
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 q = (cell + 0.5) / pixels - 0.5;
	float r = length(q) * 2.0;
	float n = px_hash2(cell + vec2(seed, seed * 1.7));
	float shape = 1.0 - r + (n - 0.5) * ragged;
	float a = COLOR.a * smoothstep(0.0, 0.2, shape);
	// Verblassen als zufällig verstreute Pixel (kein Schachbrett)
	if (a < px_hash2(cell * 1.37 + vec2(seed * 0.61, 11.0)) * 0.98 + 0.01) {
		discard;
	}
	float shade = shape > 0.5 ? 1.12 : (shape > 0.22 ? 1.0 : 0.8);
	// Farben vom Partikelsystem sind sRGB, der Shader rechnet linear
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * shade * (1.0 + glow);
}
