// Gemeinsame Hilfsfunktionen für den Pixel-Look (Graphics-Modelling).
// Pixel-Texturen entstehen aus Rauschen auf einem eingerasterten Gitter
// (texel_density Pixel pro Meter). Gegen Banding (siehe Referenzbild):
// mehrere Rauschgrößen mischen und an den Stufen mit Bayer-Muster dithern.

const float BAYER4[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float bayer4(vec2 texel) {
	ivec2 i = ivec2(mod(floor(texel), 4.0));
	return (BAYER4[i.x + i.y * 4] + 0.5) / 16.0;
}

float px_hash2(vec2 p_in) {
	vec2 p = fract(p_in * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float px_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(px_hash2(i), px_hash2(i + vec2(1.0, 0.0)), u.x),
			   mix(px_hash2(i + vec2(0.0, 1.0)), px_hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Ton 0..1 aus großen, mittleren und kleinen Flecken (verschiedene Größen gegen Banding).
float px_tone(vec2 p) {
	return px_noise(p * 0.12) * 0.45 + px_noise(p * 0.5 + 7.3) * 0.33 + px_hash2(floor(p)) * 0.22;
}

// Wählt eine von 4 Palettenfarben, an den Übergängen gedithert.
vec3 px_palette4(vec3 c0, vec3 c1, vec3 c2, vec3 c3, float tone, float dither, float dither_amount) {
	// Dithering nur in einem schmalen Streifen an den Stufen, sonst wirkt alles wie ein Schachbrett.
	float idx = clamp(floor(tone * 4.0 + (dither - 0.5) * dither_amount * 0.45), 0.0, 3.0);
	return idx < 0.5 ? c0 : (idx < 1.5 ? c1 : (idx < 2.5 ? c2 : c3));
}

// Zahl der feinen Lichtstufen unterhalb der ersten groben Stufe.
const float PX_LOW_LIGHT_STEPS = 4.0;

// Rastet die Lichtmenge ndl (0..1) in steps Stufen ein; dither (0..1) entscheidet an den Kanten, welche Stufe
// ein Pixel bekommt. Unterhalb der ersten Stufe gibt es PX_LOW_LIGHT_STEPS feinere: Bei tiefer Sonne (Morgen,
// Abend) liegt der ganze ebene Boden dort, und mit nur „Sonne an" und „Sonne aus" stünde ein grobes
// Schachbrettmuster im Gelände. Ab der ersten Stufe ist das Ergebnis wie ohne die feinen Stufen.
float px_light_level(float ndl, float steps, float dither) {
	float x = ndl * steps;
	if (x < 1.0) {
		return clamp(floor(x * PX_LOW_LIGHT_STEPS + dither), 0.0, PX_LOW_LIGHT_STEPS) / (PX_LOW_LIGHT_STEPS * steps);
	}
	return min(floor(x + dither), steps) / steps;
}
