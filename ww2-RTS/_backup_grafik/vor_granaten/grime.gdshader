shader_type spatial;
// Schmutziger Pixel-Look für Gebäude, Bäume, Zäune, Gräben, Sandsäcke und Uniformen.
// Aus der Grundfarbe (albedo) wird eine dunkle 4-Farben-Palette abgeleitet und
// als Pixel-Textur (texel_density Pixel pro Meter) aufgetragen, dazu Dreckflecken,
// senkrechte Schlieren und Schlamm von unten. Licht in Stufen mit Bayer-Dithering.
// Keine UVs und keine Bilddateien nötig.

#include "res://assets/shaders/pixel_common.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.5, 0.5, 0.5);
uniform float saturation : hint_range(0.0, 1.5) = 0.65;
uniform float brightness : hint_range(0.0, 2.0) = 0.82;
uniform vec3 dirt_color : source_color = vec3(0.17, 0.14, 0.1);
uniform float dirt_height = 0.6;            // Schlamm bis so hoch über dem Boden (Meter)
uniform float grime_amount : hint_range(0.0, 1.0) = 0.4;
uniform float grime_scale = 1.6;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.2;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
// true = Muster am Objekt festmachen (für bewegte Dinge wie Soldaten, sonst "wandert" es).
uniform bool local_pattern = false;
// Eigenleuchten als Anteil der Farbe: hebt Figuren (Soldaten) vom dunklen Boden ab.
uniform float self_light : hint_range(0.0, 1.0) = 0.0;

group_uniforms Pixel;
uniform float texel_density = 8.0;          // Pixel pro Meter
uniform float dither_amount : hint_range(0.0, 2.0) = 1.0;
uniform int light_steps : hint_range(2, 8) = 4;

// Bodenhöhe unter diesem Objekt; terrain.gd setzt beim Start Materialkopien je 0,5-m-Stufe.
uniform float ground_y = 0.0;

varying vec3 wp;
varying vec3 np;
varying vec3 pn;
varying float light_dither;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	np = local_pattern ? VERTEX : wp;
	pn = local_pattern ? NORMAL : wn;
}

void fragment() {
	// Grundfarbe entsättigen und abdunkeln, Palette ableiten
	vec3 base = albedo;
	float l = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(l), base, saturation) * brightness;
	vec3 c0 = base * vec3(0.66, 0.68, 0.7);
	vec3 c1 = base * 0.8;
	vec3 c2 = base;
	vec3 c3 = mix(base * 1.22, vec3(0.5, 0.47, 0.4), 0.15);

	// Ebene für die Pixel-Textur nach der stärksten Normalenachse wählen
	vec3 an = abs(pn);
	vec2 uv = an.y > max(an.x, an.z) ? np.xz : (an.x > an.z ? np.zy : np.xy);
	vec2 texel = floor(uv * texel_density);
	vec2 p = (texel + 0.5) / texel_density;
	float d = bayer4(texel);
	light_dither = d;

	float tone = px_tone(p * texel_density * 0.25) + (px_hash2(texel) - 0.5) * 0.06;
	// Dreckflecken senken den Ton
	float g = px_noise(p * grime_scale) * 0.6 + px_noise(p * grime_scale * 4.0) * 0.4;
	tone -= smoothstep(1.0 - grime_amount - 0.1, 1.0 - grime_amount + 0.1, g) * 0.35;
	// Schlieren auf Seitenflächen
	float streak = px_noise(vec2(p.x * 6.0, p.y * 0.4));
	tone -= streak_strength * step(0.7, streak) * (1.0 - an.y) * 0.6;
	vec3 col = px_palette4(c0, c1, c2, c3, tone, d, dither_amount);

	// Schlamm von unten, Grenze ausgefranst
	float h = wp.y - ground_y + (g - 0.5) * dirt_height * 0.8 + (d - 0.5) * 0.08;
	float mud = step(h, dirt_height) * step(0.001, dirt_height);
	vec3 m0 = dirt_color * 0.55;
	vec3 m1 = dirt_color * 0.8;
	vec3 m2 = dirt_color;
	vec3 m3 = dirt_color * 1.25;
	col = mix(col, px_palette4(m0, m1, m2, m3, tone, d, dither_amount), mud);

	// Weit weg werden die Pixel kleiner als ein Bildschirmpixel und flimmern.
	// Dann zur mittleren Farbe überblenden und das Licht nicht mehr dithern.
	float px = length(fwidth(uv)) * texel_density;
	float far_fade = smoothstep(0.45, 0.9, px);
	float mud_soft = step(wp.y - ground_y, dirt_height) * step(0.001, dirt_height);
	vec3 flat_col = mix(mix(c1, c2, 0.55), mix(m1, m2, 0.5), mud_soft);
	col = mix(col, flat_col, far_fade);
	light_dither = mix(d, 0.5, far_fade);

	ALBEDO = col;
	EMISSION = col * self_light;
	ROUGHNESS = mix(roughness_value, 0.55, mud * 0.6);
	SPECULAR = 0.25;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float steps = float(light_steps);
	float q = clamp(floor(ndl * steps + mix(0.5, light_dither, dither_amount * 0.4)), 0.0, steps) / steps;
	DIFFUSE_LIGHT += q * LIGHT_COLOR / PI;
}
