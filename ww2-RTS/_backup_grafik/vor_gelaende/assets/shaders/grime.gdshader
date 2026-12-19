shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Schmutz-Shader für Gebäude, Bäume, Zäune, Gräben, Sandsäcke und Uniformen.
// Entsättigt die Grundfarbe, legt Dreckflecken und senkrechte Schlieren darüber
// und spritzt Schlamm von unten bis dirt_height (Meter über dem Boden) hoch.
// Alles in Weltkoordinaten, daher braucht es keine UVs und keine Texturen.

uniform vec3 albedo : source_color = vec3(0.5, 0.5, 0.5);
uniform float saturation : hint_range(0.0, 1.5) = 0.65;
uniform float brightness : hint_range(0.0, 2.0) = 0.82;
uniform vec3 dirt_color : source_color = vec3(0.17, 0.14, 0.1);
uniform float dirt_height = 0.6;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.4;
uniform float grime_scale = 1.6;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.2;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
// true = Dreckmuster am Objekt festmachen (für bewegte Dinge wie Soldaten, sonst "wandert" es).
uniform bool local_pattern = false;

varying vec3 wp;
varying vec3 wn;
varying vec3 np;

float hash3(vec3 p_in) {
	vec3 p = fract(p_in * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
				   mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			   mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
				   mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	np = local_pattern ? VERTEX : wp;
}

void fragment() {
	vec3 c = albedo;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * brightness;

	// Dreckflecken
	float n = noise3(np * grime_scale) * 0.6 + noise3(np * grime_scale * 4.0) * 0.4;
	float g = smoothstep(1.0 - grime_amount - 0.15, 1.0 - grime_amount + 0.15, n);
	c = mix(c, c * 0.55 + dirt_color * 0.25, g);

	// Senkrechte Schlieren (Regen, Ruß) auf Wänden
	float streak = noise3(vec3(np.x * 6.0, np.y * 0.4, np.z * 6.0));
	c *= 1.0 - streak_strength * smoothstep(0.55, 0.9, streak) * (1.0 - abs(wn.y));

	// Schlamm von unten
	float mud = 1.0 - smoothstep(0.0, max(dirt_height, 0.01), wp.y + (n - 0.5) * dirt_height * 0.6);
	c = mix(c, dirt_color, mud * 0.75);

	// Staub auf nach oben zeigenden Flächen
	c = mix(c, c * 0.8 + vec3(0.06, 0.055, 0.045), max(wn.y, 0.0) * 0.25);

	ALBEDO = c;
	ROUGHNESS = mix(roughness_value, 0.6, mud * 0.5); // nasser Schlamm glänzt leicht
	SPECULAR = 0.3;
}
