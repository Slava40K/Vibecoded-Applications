shader_type canvas_item;
// Farbkorrektur über das ganze Bild: entsättigt, mehr Kontrast, kühle Schatten,
// sepiafarbene Lichter, Vignette und leichtes Filmkorn. Die Werte lassen sich im
// Inspektor des Knotens PostFX/Grade ändern.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float saturation : hint_range(0.0, 1.5) = 0.62;
uniform float contrast : hint_range(0.5, 2.0) = 1.15;
uniform float brightness : hint_range(0.5, 1.5) = 1.05;
// Hellt nur dunkle Stellen auf (Gräben, Hausinneres); 1 = dunkelste Töne doppelt so hell.
uniform float shadow_gain : hint_range(0.0, 3.0) = 2.5;
uniform vec3 shadow_tint : source_color = vec3(0.33, 0.37, 0.39);
uniform vec3 highlight_tint : source_color = vec3(0.6, 0.56, 0.46);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.35;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.3;
uniform float vignette_start : hint_range(0.0, 1.5) = 0.45;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.03;

float hash(vec2 p_in) {
	vec2 p = fract(p_in * vec2(443.897, 441.423));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	// Muss stetig ansteigen, sonst fallen dunkle und mittlere Töne zusammen (Grauschleier).
	c *= 1.0 + shadow_gain * exp(-l / 0.1);
	// Unter 0,5 als Potenzkurve: linear würde alles unter 0,065 auf Schwarz abschneiden.
	c = mix((c - 0.5) * contrast + 0.5, 0.5 * pow(max(c, vec3(0.0)) * 2.0, vec3(contrast)), step(c, vec3(0.5)));
	vec3 tint = mix(shadow_tint, highlight_tint, smoothstep(0.0, 0.8, l));
	c = mix(c, c * tint * 2.0, tint_strength);
	c *= brightness;

	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length((SCREEN_UV - 0.5) * vec2(aspect, 1.0));
	c *= 1.0 - vignette_strength * smoothstep(vignette_start, vignette_start + 0.6, d);

	c += (hash(FRAGCOORD.xy + fract(TIME) * 613.0) - 0.5) * grain_strength;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
