shader_type spatial;
// Fahnentuch im Pixel-Look (Graphics-Modelling): weht im Wind (Vertex-Welle),
// Abzeichen prozedural (0 keins, 1 Balkenkreuz, 2 Stern), Licht in Stufen.
render_mode cull_disabled;

#include "res://assets/shaders/pixel_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.8, 0.78, 0.72);
uniform vec3 emblem_color : source_color = vec3(0.08, 0.08, 0.08);
uniform vec3 border_color : source_color = vec3(0.85, 0.85, 0.82);
uniform int emblem = 0;
uniform vec2 pixels = vec2(32.0, 20.0);
uniform float wind = 1.0;

varying float light_dither;

void vertex() {
	float t = UV.x;   // 0 am Mast, 1 am freien Ende
	float w = sin(t * 7.0 - TIME * 4.2) * 0.13 + sin(t * 13.0 - TIME * 6.3 + UV.y * 2.0) * 0.04;
	VERTEX.z += w * t * wind;
	VERTEX.y -= t * t * 0.12;
	NORMAL = normalize(NORMAL + vec3(-cos(t * 7.0 - TIME * 4.2) * 0.6 * t, 0.0, 0.0));
}

bool in_star(vec2 p, float R) {
	// Fünfzackiger Stern (Spitze nach oben), Test in Polarkoordinaten
	float r = length(p);
	if (r > R) return false;
	float ri = R * 0.382;
	float seg = TAU / 5.0;
	float ang = atan(p.x, p.y);              // 0 = oben
	float phi = abs(mod(ang + seg * 0.5, seg) - seg * 0.5);
	vec2 q = r * vec2(cos(phi), sin(phi));
	vec2 A = vec2(R, 0.0);
	vec2 B = ri * vec2(cos(seg * 0.5), sin(seg * 0.5));
	vec2 e = B - A;
	float side_q = e.x * (q.y - A.y) - e.y * (q.x - A.x);
	float side_o = e.x * (-A.y) - e.y * (-A.x);
	return side_q * side_o >= 0.0;
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 uv = (cell + 0.5) / pixels;
	vec2 p = (uv - 0.5) * vec2(1.6, 1.0);
	p.y = -p.y;
	vec3 col = base_color;
	if (emblem == 1) {
		float arm = 0.07;
		float len = 0.34;
		float rim = 0.035;
		float d = min(max(abs(p.x) - len, abs(p.y) - arm), max(abs(p.y) - len, abs(p.x) - arm));
		float d2 = min(max(abs(p.x) - len - rim, abs(p.y) - arm - rim), max(abs(p.y) - len - rim, abs(p.x) - arm - rim));
		if (d2 < 0.0) col = border_color;
		if (d < 0.0) col = emblem_color;
	} else if (emblem == 2) {
		if (in_star(p + vec2(0.0, 0.02), 0.3)) col = emblem_color;
	}
	float d = bayer4(cell);
	light_dither = d;
	// Schmutz und Falten
	float n = px_noise(uv * vec2(9.0, 6.0)) * 0.6 + px_hash2(cell) * 0.4;
	col *= 0.82 + 0.22 * floor(n * 3.0 + (d - 0.5) * 0.5) / 2.0;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	BACKLIGHT = col * 0.3;
}

void light() {
	float ndl = abs(dot(NORMAL, LIGHT)) * ATTENUATION;
	float q = clamp(floor(ndl * 4.0 + mix(0.5, light_dither, 0.4)), 0.0, 4.0) / 4.0;
	DIFFUSE_LIGHT += (0.35 + q * 0.65) * LIGHT_COLOR / PI;
}
