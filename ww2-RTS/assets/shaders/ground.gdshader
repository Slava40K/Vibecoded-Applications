shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Boden-Shader ohne Texturen: mischt Farben mit Rauschen in Weltkoordinaten,
// damit große Flächen nicht einfarbig wirken. Für Gras, Wege und Felder.
// Wege und Felder (flache Ebenen unter "Decals") bekommen ausgefranste Ränder:
// Dafür muss am Knoten der Instanz-Parameter plane_size = Größe der PlaneMesh gesetzt sein.

group_uniforms Farben;
uniform vec3 color_base : source_color = vec3(0.33, 0.40, 0.22);
uniform vec3 color_alt : source_color = vec3(0.42, 0.44, 0.25);
uniform vec3 color_patch : source_color = vec3(0.38, 0.33, 0.22);

group_uniforms Muster;
uniform float noise_scale = 0.03;      // großflächige Farbwechsel (1/Meter)
uniform float patch_scale = 0.04;      // Flecken (z. B. Erde im Gras)
uniform float patch_amount : hint_range(0.0, 1.0) = 0.25;
uniform float patch_roughness : hint_range(0.0, 1.0) = 1.0; // < 1 = nasser, glänzender Schlamm
uniform float detail_scale = 1.0;      // feine Körnung
uniform float detail_strength : hint_range(0.0, 1.0) = 0.18;
uniform int stripe_mode : hint_range(0, 2) = 0; // 0 keine, 1 Ackerfurchen, 2 Fahrspuren
uniform float stripe_spacing = 1.0;    // Abstand der Furchen in Metern
uniform float stripe_strength : hint_range(0.0, 1.0) = 0.0;

group_uniforms Rand;
uniform float edge_width = 0.0;        // 0 = kein ausgefranster Rand
uniform float edge_noise = 1.5;        // wie unregelmäßig der Rand ist (Meter)
instance uniform vec2 plane_size = vec2(0.0, 0.0);

varying vec3 world_pos;
varying vec2 local_pos;

float hash(vec2 p_in) {
	vec2 p = fract(p_in * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p_in) {
	vec2 p = p_in;
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX.xz;
}

void fragment() {
	vec2 w = world_pos.xz;

	float big = fbm(w * noise_scale);
	vec3 col = mix(color_base, color_alt, smoothstep(0.35, 0.65, big));

	float threshold = mix(0.78, 0.38, patch_amount);
	float p = fbm(w * patch_scale + vec2(31.7, -12.3));
	float patch_mask = smoothstep(threshold - 0.06, threshold + 0.06, p) * step(0.001, patch_amount);
	col = mix(col, color_patch, patch_mask);

	// Feine Körnung, blendet in der Ferne aus, damit nichts flimmert.
	float fade = clamp(1.0 - length(fwidth(w)) * detail_scale * 3.0, 0.0, 1.0);
	float grain = (vnoise(w * detail_scale * 7.0) - 0.5) * fade + (vnoise(w * detail_scale * 1.3) - 0.5);
	col *= 1.0 + grain * detail_strength;

	vec2 half_size = plane_size * 0.5;
	bool long_x = plane_size.x > plane_size.y;
	float across = long_x ? local_pos.y : local_pos.x;
	float across_half = max(min(half_size.x, half_size.y), 0.001);

	if (stripe_mode == 1) {
		float s = 0.5 + 0.5 * sin(local_pos.x / stripe_spacing * TAU);
		col *= 1.0 - stripe_strength * s * (0.6 + 0.8 * fade);
	} else if (stripe_mode == 2) {
		float r = abs(across) / across_half;
		float rut = exp(-pow((r - 0.42) / 0.12, 2.0));
		col *= 1.0 - stripe_strength * rut * (0.7 + 0.6 * vnoise(w * 0.5));
	}

	float alpha = 1.0;
	if (edge_width > 0.0 && plane_size.x > 0.0) {
		float d = min(half_size.x - abs(local_pos.x), half_size.y - abs(local_pos.y));
		float n = (fbm(w * 0.35) - 0.5) * 2.0 * edge_noise;
		alpha = clamp((d + n) / edge_width, 0.0, 1.0);
		col *= mix(0.9, 1.0, alpha); // Ränder leicht dunkler
	}

	ALBEDO = col;
	ROUGHNESS = mix(1.0, patch_roughness, patch_mask);
	SPECULAR = 0.25;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
