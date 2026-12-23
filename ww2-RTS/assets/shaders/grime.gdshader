shader_type spatial;
// Schmutziger Pixel-Look für Gebäude, Bäume, Zäune, Gräben, Sandsäcke und Uniformen.
// Aus der Grundfarbe (albedo) wird eine dunkle 4-Farben-Palette abgeleitet und
// als Pixel-Textur (texel_density Pixel pro Meter) aufgetragen, dazu Dreckflecken,
// senkrechte Schlieren und Schlamm von unten. Licht in Stufen mit Bayer-Dithering.
// Keine UVs und keine Bilddateien nötig.

#include "res://assets/shaders/pixel_common.gdshaderinc"
#include "res://assets/shaders/cloud_shadow.gdshaderinc"
#include "res://assets/shaders/wetness.gdshaderinc"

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
// Abdunkeln nach Vertex-Farbe (Rot-Kanal, 1 = hell): Falten, Nähte, Ritzen der Soldatenmodelle.
uniform float vertex_tone : hint_range(0.0, 1.0) = 0.0;
// true = Grundfarbe aus der Vertex-Farbe (RGB, sRGB) statt aus albedo, Helligkeit für
// vertex_tone dann im Alpha-Kanal. So braucht ein Modell mit vielen Farben nur eine
// Fläche und einen Draw-Call (Soldaten und Waffen, MeshKit.vertex_albedo).
uniform bool vertex_albedo = false;

group_uniforms Pixel;
uniform float texel_density = 8.0;          // Pixel pro Meter
uniform float dither_amount : hint_range(0.0, 2.0) = 1.0;
uniform int light_steps : hint_range(2, 8) = 4;
// > 0: Pixel werden nie kleiner als so viele Bildschirmpixel (wie beim Gelände,
// mit weicher Überblendung zwischen den Stufen). Für kleine Figuren wie Soldaten,
// damit der Pixel-Look auch aus der Ferne sichtbar bleibt. 0 = feste Pixelgröße.
uniform float min_texel_px = 0.0;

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

// Pixel-Muster einer Stufe mit "dens" Pixeln pro Meter. Rauschen und Zufall
// hängen an der Pixelmitte in Metern, damit gröbere Stufen zur feineren passen.
vec3 grime_level(vec2 uv, float dens, vec3 an, vec3 base, float vtone, out float d) {
	vec3 c0 = base * vec3(0.66, 0.68, 0.7);
	vec3 c1 = base * 0.8;
	vec3 c2 = base;
	vec3 c3 = mix(base * 1.22, vec3(0.5, 0.47, 0.4), 0.15);
	vec2 texel = floor(uv * dens);
	vec2 p = (texel + 0.5) / dens;
	vec2 fine = floor(p * texel_density);
	d = bayer4(fine);

	float tone = px_tone(p * texel_density * 0.25) + (px_hash2(fine) - 0.5) * 0.06;
	tone -= vtone;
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
	return mix(col, px_palette4(m0, m1, m2, m3, tone, d, dither_amount), mud);
}

void fragment() {
	// Grundfarbe entsättigen und abdunkeln
	vec3 base = albedo;
	float vertex_light = COLOR.r;
	if (vertex_albedo) {
		vec3 c = COLOR.rgb;
		base = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
		vertex_light = COLOR.a;
	}
	float l = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(l), base, saturation) * brightness;
	float vtone = (1.0 - vertex_light) * vertex_tone;

	// Ebene für die Pixel-Textur nach der stärksten Normalenachse wählen
	vec3 an = abs(pn);
	vec2 uv = an.y > max(an.x, an.z) ? np.xz : (an.x > an.z ? np.zy : np.xy);
	float mpp = length(fwidth(uv));
	vec3 col;
	float d;
	if (min_texel_px > 0.0) {
		float lodf = max(0.0, log2(max(mpp * texel_density * min_texel_px, 1e-4)));
		float l0 = floor(lodf);
		float blend = smoothstep(0.15, 0.85, lodf - l0);
		float d0;
		float d1;
		vec3 a = grime_level(uv, texel_density / exp2(l0), an, base, vtone, d0);
		vec3 b = grime_level(uv, texel_density / exp2(l0 + 1.0), an, base, vtone, d1);
		col = mix(a, b, blend);
		d = mix(d0, d1, blend);
	} else {
		col = grime_level(uv, texel_density, an, base, vtone, d);
		// Weit weg werden die Pixel kleiner als ein Bildschirmpixel und flimmern.
		// Dann zur mittleren Farbe überblenden und das Licht nicht mehr dithern.
		float far_fade = smoothstep(0.45, 0.9, mpp * texel_density);
		float mud_soft = step(wp.y - ground_y, dirt_height) * step(0.001, dirt_height);
		vec3 flat_col = mix(base * 0.88, dirt_color * 0.9, mud_soft);
		col = mix(col, flat_col, far_fade);
		d = mix(d, 0.5, far_fade);
	}
	light_dither = d;

	col = wet_albedo(col, 0.5);   // Regen: nasser Stoff und nasses Blech sind dunkler
	ALBEDO = col;
	EMISSION = col * self_light;
	ROUGHNESS = wet_roughness(roughness_value, 0.5);
	SPECULAR = 0.25;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		ndl *= cloud_shade(wp.xz);   // ziehende Wolkenschatten
	}
	float steps = float(light_steps);
	float q = clamp(floor(ndl * steps + mix(0.5, light_dither, dither_amount * 0.4)), 0.0, steps) / steps;
	DIFFUSE_LIGHT += q * LIGHT_COLOR / PI;
}
