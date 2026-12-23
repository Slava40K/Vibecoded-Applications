shader_type spatial;
// Gelände im Pixel-Look: dunkle, entsättigte Paletten für Gras, Schlamm/Weg,
// Feld und Krater. Welche Fläche wo liegt, steht in den Vertex-Farben
// (r = Schlamm/Weg, g = Feld, b = Krater, a = Grabenwand), siehe terrain.gd.
// Licht wird in wenigen Stufen mit Bayer-Dithering berechnet.
//
// Grafik-Überarbeitung 20.12.2026: dreimal so feine Pixel (12 statt 4 pro Meter),
// sechs statt vier Farbstufen je Fläche und gezeichnete Einzelheiten: Grashalme,
// trockene und kahle Stellen, Steine, Pfützen, Stoppeln in den Furchen,
// Asche und Erdbrocken in Kratern, nackte Erde an steilen Hängen.
//
// Licht-Überarbeitung 23.12.2026: ruhigerer Boden (weniger Zufall je Pixel,
// dafür großflächige Hell-Dunkel-Felder), feinere Pixel in der Ferne, ein
// Bodenrelief, das auf den Sonnenstand reagiert, und ziehende Wolkenschatten.

#include "res://assets/shaders/pixel_common.gdshaderinc"
#include "res://assets/shaders/cloud_shadow.gdshaderinc"
#include "res://assets/shaders/wetness.gdshaderinc"

group_uniforms Pixel;
uniform float texel_density = 12.0;         // Pixel pro Meter
uniform float dither_amount : hint_range(0.0, 2.0) = 1.0;
uniform int light_steps : hint_range(2, 8) = 5;
// false = keine Flächenmasken (für die Randfläche außerhalb des Geländes)
uniform bool use_masks = true;
// Stärke der gezeichneten Einzelheiten (Halme, Steine, Stoppeln); 0 = nur Farbflecken.
uniform float detail_amount : hint_range(0.0, 1.5) = 1.0;
// Stärke des Zufalls je Pixel (1 = körnig wie vor dem 23.12.2026, 0 = glatt).
// Weniger Körnung lässt Soldaten und Schatten besser vom Boden abheben.
uniform float speckle : hint_range(0.0, 1.0) = 0.4;
// Großflächige Hell-Dunkel-Felder (40 bis 150 m), 0 = keine.
uniform float macro_amount : hint_range(0.0, 1.0) = 0.22;
// Bodenrelief: kleine Wellen kippen die Normale und fangen das Sonnenlicht
// (0 = flach beleuchtet wie vor dem 23.12.2026).
uniform float relief_amount : hint_range(0.0, 2.0) = 0.9;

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

group_uniforms Steine;
uniform vec3 stone_color : source_color = vec3(0.47, 0.46, 0.43);

varying vec3 world_pos;
varying vec3 world_normal;
varying float light_dither;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

// Sechs Farbstufen aus vier Palettenfarben: eine dunklere Stufe unter c0 und
// eine hellere über c3, an den Übergängen gedithert.
vec3 px_palette6(vec3 c0, vec3 c1, vec3 c2, vec3 c3, float tone, float dither, float amount) {
	float idx = clamp(floor(tone * 6.0 + (dither - 0.5) * amount * 0.6), 0.0, 5.0);
	if (idx < 0.5) {
		return c0 * 0.7;
	}
	if (idx < 1.5) {
		return c0;
	}
	if (idx < 2.5) {
		return c1;
	}
	if (idx < 3.5) {
		return c2;
	}
	return idx < 4.5 ? c3 : c3 * 1.1 + vec3(0.02, 0.018, 0.01);
}

// Farbe und Nässe (a) einer Pixel-Stufe mit "dens" Pixeln pro Meter.
// Ton und Zufall hängen nur an der Pixelmitte in Metern, deshalb sieht eine
// gröbere Stufe aus wie die vergrößerte feinere, statt ein neues Muster zu würfeln.
vec4 terrain_level(vec2 xz, float height, float dens, vec3 masks, float wall, float slope, out float dith) {
	vec2 texel = floor(xz * dens);
	vec2 p = (texel + 0.5) / dens;          // Mitte des Pixels in Metern
	vec2 fine = floor(p * texel_density);   // feinstes Pixel unter der Mitte
	float d = bayer4(fine);
	dith = d;
	// Einzelheiten nur zeichnen, solange diese Stufe sie auflösen kann
	float detail = detail_amount * (1.0 - smoothstep(0.12, 0.3, 1.0 / dens));

	// Großflächige Felder, damit die Karte herausgezoomt nicht gleichförmig wirkt
	float macro = px_noise(p * 0.011 + 50.0) * 0.6 + px_noise(p * 0.034 + 80.0) * 0.4;
	// Der Zufall je Pixel schwankt um die Mitte; der feste Anteil 0,05 gleicht aus,
	// was die drei Rauschgrößen gegenüber früher mehr wiegen.
	float tone = px_noise(p * 0.11) * 0.36 + px_noise(p * 0.45 + 7.3) * 0.30
			+ px_noise(p * 1.7 + 2.9) * 0.24 + 0.05 + (px_hash2(fine) - 0.5) * 0.18 * speckle;
	tone += (macro - 0.5) * macro_amount * 2.0;
	// Ausgefranste Ränder: Maske mit Rauschen verschieben, dann hart schneiden.
	float edge = (px_noise(p * 0.8) - 0.5) * 0.5 + (px_noise(p * 3.3 + 1.7) - 0.5) * 0.2 + (d - 0.5) * 0.15;
	float is_crater = step(0.5, masks.b + edge);
	float is_mud = step(0.5, masks.r + edge);
	float is_field = step(0.5, masks.g + edge);

	// Kleine Steine: in einem Raster von 9 × 9 Pixeln liegt hin und wieder einer (2 × 2 Pixel)
	vec2 cell = floor(fine / 9.0);
	vec2 spot = floor(vec2(px_hash2(cell + 1.0), px_hash2(cell + 2.0)) * 7.0);
	vec2 rel = mod(fine, 9.0) - spot;
	float has_stone = step(0.84, px_hash2(cell + 5.0)) * step(0.01, detail);
	float stone = has_stone * step(0.0, rel.x) * step(rel.x, 1.5) * step(0.0, rel.y) * step(rel.y, 1.5);
	float stone_shadow = has_stone * step(0.0, rel.x) * step(rel.x, 2.5) * step(1.5, rel.y) * step(rel.y, 2.5);

	// --- Gras: Halme als kurze Striche, dazu trockene und kahle Stellen
	float lane_shift = floor(px_hash2(vec2(fine.x, 11.0)) * 3.0);
	float blade = px_hash2(vec2(fine.x, floor((fine.y + lane_shift) / 3.0)) + 4.0);
	float grass_tone = tone + (blade - 0.5) * 0.3 * detail * mix(0.45, 1.0, speckle);
	float dry = step(0.64, px_noise(p * 0.085 + 20.0) * 0.8 + px_noise(p * 0.9 + 3.0) * 0.2
			+ (blade - 0.5) * 0.24 * mix(0.4, 1.0, speckle) + (macro - 0.5) * macro_amount);
	float bare = step(0.8, px_noise(p * 0.55 + 40.0) * 0.78 + px_hash2(floor(fine / 2.0)) * 0.22);
	vec3 col = px_palette6(grass0, grass1, grass2, grass3, grass_tone, d, dither_amount);
	vec3 dry_col = px_palette6(mix(grass0, field0, 0.55), mix(grass1, field1, 0.6), mix(grass2, field2, 0.6),
			mix(grass3, field3, 0.6), grass_tone, d, dither_amount);
	col = mix(col, dry_col, dry);
	// Übergang zum Weg: ausgetretener Rand, halb Gras, halb Erde
	float verge = step(0.24, masks.r + edge) * step(0.52, px_hash2(floor(fine / 2.0) + 9.0));
	// Steile Hänge: die Grasnarbe reißt auf
	float scree = step(0.5, slope * 3.2 + (px_noise(p * 1.1 + 13.0) - 0.5) * 0.7);
	bare = max(max(bare, verge), scree);
	col = mix(col, px_palette6(mud0, mud1, mud2, mud3, tone + 0.06, d, dither_amount), bare);
	float wet = 0.0;

	if (is_field > 0.5) {
		// Furchen nur zeichnen, solange ein Pixel kleiner als eine halbe Furche ist,
		// sonst entsteht beim Zoomen ein springendes Streifenmuster.
		float fine_enough = 1.0 - smoothstep(0.1, 0.26, 1.0 / dens);
		float in_furrow = step(0.55, fract(p.x / 0.9));
		float furrow = mix(0.45, in_furrow, fine_enough);
		float field_tone = tone - 0.05 - furrow * 0.2;
		// Stoppeln auf den Kämmen, Erdklumpen in den Furchen
		float stubble = (1.0 - in_furrow) * step(0.8, px_hash2(vec2(floor(fine.x / 2.0), fine.y) + 6.0));
		float clod = in_furrow * step(0.86, px_hash2(floor(fine / 2.0) + 15.0));
		field_tone += (stubble * 0.24 - clod * 0.16) * detail * fine_enough;
		col = px_palette6(field0, field1, field2, field3, field_tone, d, dither_amount);
	}
	if (is_mud > 0.5) {
		// Fahrspuren und Trittsiegel als dunkle, längliche Flecken; in den tiefsten steht Wasser
		float rut = px_noise(vec2(p.x * 2.6, p.y * 0.7) + 31.0) * 0.5 + px_noise(vec2(p.x * 0.7, p.y * 2.6) + 17.0) * 0.5;
		float mud_tone = tone - smoothstep(0.55, 0.75, rut) * 0.2 * detail;
		mud_tone += (px_hash2(floor(fine / 2.0) + 2.0) - 0.5) * 0.1 * detail;
		col = px_palette6(mud0, mud1, mud2, mud3, mud_tone, d, dither_amount);
		// Bei Regen (ground_wetness) füllen sich auch flachere Spuren.
		wet = step(mud_tone, 0.26 + ground_wetness * 0.06);
	}
	if (is_crater > 0.5) {
		float depth_tone = tone - masks.b * 0.2;
		// Ascheflecken in der Mitte, helle Erdbrocken am Rand
		float ash = step(0.9, px_hash2(floor(fine / 2.0) + 23.0)) * step(0.75, masks.b);
		float clods = step(0.88, px_hash2(floor(fine / 3.0) + 27.0)) * (1.0 - step(0.75, masks.b));
		depth_tone += (ash * 0.3 + clods * 0.2) * detail;
		col = px_palette6(crater0, crater1, crater2, crater3, depth_tone, d, dither_amount);
		wet = max(wet, step(depth_tone, 0.07));
	}
	// Grabenwand (vierte Maske im Alpha-Kanal): feuchter, dunkler Lehm in Schichten
	if (step(0.5, wall + edge * 0.5) > 0.5) {
		float layers = (px_hash2(vec2(floor(height * texel_density / 3.0), 5.0)) - 0.5) * 0.16 * detail;
		col = px_palette6(crater0, crater1, mud1, mud2, tone + layers, d, dither_amount);
		stone = 0.0;
		stone_shadow = 0.0;
	}
	// Steine liegen auf allem außer auf Wasser
	col = mix(col, col * 0.62, stone_shadow * (1.0 - wet));
	col = mix(col, stone_color * (0.8 + 0.35 * px_hash2(cell + 8.0)), stone * (1.0 - wet));
	return vec4(col, wet * (1.0 - stone));
}

void fragment() {
	// Pixelgröße an die Entfernung anpassen (wie Mipmaps). Zwischen zwei Stufen
	// wird weich überblendet, damit beim Zoomen nichts springt oder flackert.
	// Die längere der beiden Bildschirm-Ableitungen statt ihrer Summe: bei schrägem
	// Blick bleiben die Pixel in der Ferne feiner.
	float mpp = max(length(dFdx(world_pos.xz)), length(dFdy(world_pos.xz)));
	float lodf = max(0.0, log2(max(mpp * texel_density * 1.6, 1e-4)));
	float l0 = floor(lodf);
	float blend = smoothstep(0.15, 0.85, lodf - l0);
	vec3 masks = use_masks ? COLOR.rgb : vec3(0.0);
	float wall = use_masks ? COLOR.a : 0.0;
	float slope = use_masks ? 1.0 - normalize(world_normal).y : 0.0;
	float d0;
	float d1;
	vec4 a = terrain_level(world_pos.xz, world_pos.y, texel_density / exp2(l0), masks, wall, slope, d0);
	vec4 b = terrain_level(world_pos.xz, world_pos.y, texel_density / exp2(l0 + 1.0), masks, wall, slope, d1);
	vec4 c = mix(a, b, blend);
	light_dither = mix(d0, d1, blend);
	ALBEDO = wet_albedo(c.rgb, 1.0 - c.a);   // Regen: nasser Boden ist dunkler
	if (relief_amount > 0.0) {
		// Bodenrelief: Gefälle der mittleren und kleinen Flecken an der Pixelmitte.
		// Je Pixel eine Normale, damit auch das Relief im Pixelraster bleibt. In der
		// Ferne (grobe Pixel) und auf Wasser blendet es aus.
		float dens = texel_density / exp2(l0);
		vec2 rp = (floor(world_pos.xz * dens) + 0.5) / dens;
		vec2 ex = vec2(0.35, 0.0);
		vec2 ez = vec2(0.0, 0.35);
		float hx = (px_noise((rp + ex) * 0.45 + 7.3) - px_noise((rp - ex) * 0.45 + 7.3)) * 0.6
				+ (px_noise((rp + ex) * 1.7 + 2.9) - px_noise((rp - ex) * 1.7 + 2.9)) * 0.4;
		float hz = (px_noise((rp + ez) * 0.45 + 7.3) - px_noise((rp - ez) * 0.45 + 7.3)) * 0.6
				+ (px_noise((rp + ez) * 1.7 + 2.9) - px_noise((rp - ez) * 1.7 + 2.9)) * 0.4;
		float fade = (1.0 - smoothstep(0.25, 0.8, 1.0 / dens)) * (1.0 - c.a);
		vec3 n_ws = normalize(normalize(world_normal) + vec3(-hx, 0.0, -hz) * relief_amount * fade);
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	}
	ROUGHNESS = mix(wet_roughness(1.0, 1.0), 0.25, c.a);   // Pfützen spiegeln den Himmel
	SPECULAR = mix(0.2, 0.6, c.a);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		ndl *= cloud_shade(world_pos.xz);   // ziehende Wolkenschatten
	}
	float steps = float(light_steps);
	float q = clamp(floor(ndl * steps + mix(0.5, light_dither, dither_amount * 0.4)), 0.0, steps) / steps;
	DIFFUSE_LIGHT += q * LIGHT_COLOR / PI;
}
