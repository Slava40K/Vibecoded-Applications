shader_type spatial;
// Gelände im Pixel-Look: dunkle, entsättigte 4-Farben-Paletten für Gras,
// Schlamm/Weg, Feld und Krater. Welche Fläche wo liegt, steht in den
// Vertex-Farben (r = Schlamm/Weg, g = Feld, b = Krater), siehe terrain.gd.
// Licht wird in wenigen Stufen mit Bayer-Dithering berechnet.

#include "res://assets/shaders/pixel_common.gdshaderinc"

group_uniforms Pixel;
uniform float texel_density = 4.0;          // Pixel pro Meter
uniform float dither_amount : hint_range(0.0, 2.0) = 1.0;
uniform int light_steps : hint_range(2, 8) = 4;
// false = keine Flächenmasken (für die Randfläche außerhalb des Geländes)
uniform bool use_masks = true;

group_uniforms Gras;
uniform vec3 grass0 : source_color = vec3(0.172, 0.203, 0.133);
uniform vec3 grass1 : source_color = vec3(0.265, 0.312, 0.187);
uniform vec3 grass2 : source_color = vec3(0.374, 0.406, 0.250);
uniform vec3 grass3 : source_color = vec3(0.484, 0.452, 0.296);

group_uniforms Schlamm;
uniform vec3 mud0 : source_color = vec3(0.140, 0.118, 0.094);
uniform vec3 mud1 : source_color = vec3(0.234, 0.196, 0.149);
uniform vec3 mud2 : source_color = vec3(0.343, 0.288, 0.218);
uniform vec3 mud3 : source_color = vec3(0.452, 0.390, 0.296);

group_uniforms Feld;
uniform vec3 field0 : source_color = vec3(0.265, 0.234, 0.156);
uniform vec3 field1 : source_color = vec3(0.406, 0.359, 0.234);
uniform vec3 field2 : source_color = vec3(0.530, 0.468, 0.296);
uniform vec3 field3 : source_color = vec3(0.640, 0.562, 0.359);

group_uniforms Krater;
uniform vec3 crater0 : source_color = vec3(0.113, 0.101, 0.090);
uniform vec3 crater1 : source_color = vec3(0.204, 0.181, 0.148);
uniform vec3 crater2 : source_color = vec3(0.317, 0.271, 0.216);
uniform vec3 crater3 : source_color = vec3(0.452, 0.384, 0.294);

varying vec3 world_pos;
varying float light_dither;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Farbe und Nässe (a) einer Pixel-Stufe mit "dens" Pixeln pro Meter.
// Ton und Zufall hängen nur an der Pixelmitte in Metern, deshalb sieht eine
// gröbere Stufe aus wie die vergrößerte feinere, statt ein neues Muster zu würfeln.
vec4 terrain_level(vec2 xz, float dens, vec3 masks, float wall, out float dith) {
	vec2 texel = floor(xz * dens);
	vec2 p = (texel + 0.5) / dens;          // Mitte des Pixels in Metern
	float d = bayer4(floor(p * texel_density));
	dith = d;

	float tone = px_tone(p) + (px_hash2(floor(p * texel_density)) - 0.5) * 0.06;
	// Ausgefranste Ränder: Maske mit Rauschen verschieben, dann hart schneiden.
	float edge = (px_noise(p * 0.8) - 0.5) * 0.5 + (d - 0.5) * 0.15;
	float is_crater = step(0.5, masks.b + edge);
	float is_mud = step(0.5, masks.r + edge);
	float is_field = step(0.5, masks.g + edge);

	vec3 col = px_palette4(grass0, grass1, grass2, grass3, tone, d, dither_amount);
	float wet = 0.0;
	if (is_field > 0.5) {
		// Furchen nur zeichnen, solange ein Pixel kleiner als eine halbe Furche ist,
		// sonst entsteht beim Zoomen ein springendes Streifenmuster.
		float fine = 1.0 - smoothstep(0.25, 0.45, 1.0 / dens);
		float furrow = mix(0.45, step(0.55, fract(p.x / 0.9)), fine);
		col = px_palette4(field0, field1, field2, field3, tone - furrow * 0.3, d, dither_amount);
	}
	if (is_mud > 0.5) {
		col = px_palette4(mud0, mud1, mud2, mud3, tone, d, dither_amount);
		wet = step(tone, 0.28);
	}
	if (is_crater > 0.5) {
		float depth_tone = tone - masks.b * 0.2;
		col = px_palette4(crater0, crater1, crater2, crater3, depth_tone, d, dither_amount);
		wet = max(wet, step(depth_tone, 0.05));
	}
	// Grabenwand (vierte Maske im Alpha-Kanal): feuchter, dunkler Lehm
	if (step(0.5, wall + edge * 0.5) > 0.5) {
		col = px_palette4(crater0, crater1, mud1, mud2, tone - 0.1, d, dither_amount);
	}
	return vec4(col, wet);
}

void fragment() {
	// Pixelgröße an die Entfernung anpassen (wie Mipmaps). Zwischen zwei Stufen
	// wird weich überblendet, damit beim Zoomen nichts springt oder flackert.
	float mpp = length(fwidth(world_pos.xz));
	float lodf = max(0.0, log2(max(mpp * texel_density * 1.5, 1e-4)));
	float l0 = floor(lodf);
	float blend = smoothstep(0.15, 0.85, lodf - l0);
	vec3 masks = use_masks ? COLOR.rgb : vec3(0.0);
	float wall = use_masks ? COLOR.a : 0.0;
	float d0;
	float d1;
	vec4 a = terrain_level(world_pos.xz, texel_density / exp2(l0), masks, wall, d0);
	vec4 b = terrain_level(world_pos.xz, texel_density / exp2(l0 + 1.0), masks, wall, d1);
	vec4 c = mix(a, b, blend);
	light_dither = mix(d0, d1, blend);
	ALBEDO = c.rgb;
	ROUGHNESS = mix(1.0, 0.25, c.a);   // Pfützen spiegeln den Himmel
	SPECULAR = mix(0.2, 0.6, c.a);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float steps = float(light_steps);
	float q = clamp(floor(ndl * steps + mix(0.5, light_dither, dither_amount * 0.4)), 0.0, steps) / steps;
	DIFFUSE_LIGHT += q * LIGHT_COLOR / PI;
}
