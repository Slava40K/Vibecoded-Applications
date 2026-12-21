shader_type spatial;
// Pixel-Flamme (Graphics-Modelling): eine lodernde Flammenzunge aus großen
// Pixeln in vier Glutfarben, zum Beispiel für brennende Panzer. Die Flamme
// steht mit dem Fuß am Ursprung des Rechtecks (v = 1 unten) und dreht sich um
// die Hochachse zur Kamera; "lean" neigt sie zusätzlich zum Betrachter, damit
// sie auch aus der steilen Sicht eines Strategiespiels zu sehen ist.
// Die Bewegung läuft in "frame_rate" Einzelbildern je Sekunde ab wie eine
// gezeichnete Animation: Rauschen steigt auf, die Spitze wiegt sich und reißt
// ab. Undurchsichtig mit verstreuten Pixeln statt echter Transparenz (wie
// pixel_particle.gdshader), deshalb keine Sortierfehler.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://assets/shaders/pixel_common.gdshaderinc"

uniform vec2 pixels = vec2(14.0, 24.0);     // Pixel über Breite und Höhe
uniform float frame_rate = 11.0;            // Einzelbilder je Sekunde
uniform float glow = 1.3;                   // Leuchtkraft der heißen Farben
uniform float sway = 0.3;                   // Wiegen der Spitze
uniform float lean : hint_range(0.0, 1.0) = 0.45;  // Neigung zur Kamera
uniform vec3 color_core : source_color = vec3(1.0, 0.96, 0.78);
uniform vec3 color_hot : source_color = vec3(1.0, 0.78, 0.26);
uniform vec3 color_mid : source_color = vec3(0.98, 0.44, 0.1);
uniform vec3 color_edge : source_color = vec3(0.62, 0.15, 0.05);

instance uniform float intensity = 1.0;     // 0 = aus, 1 = volle Höhe
instance uniform float seed = 0.0;          // Zufall je Flamme

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - origin;
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, lean));
	vec3 right = cross(up, to_camera);
	right = length(right) > 0.0001 ? normalize(right) : INV_VIEW_MATRIX[0].xyz;
	vec3 forward = cross(right, up);
	mat4 facing = mat4(
		vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(forward, 0.0),
		vec4(origin, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	if (intensity <= 0.01) {
		discard;
	}
	float frame = floor(TIME * frame_rate + seed * 31.0);
	vec2 cell = floor(UV * pixels);
	vec2 q = (cell + 0.5) / pixels;
	float h = 1.0 - q.y;                        // 0 am Fuß, 1 an der Spitze
	float x = q.x * 2.0 - 1.0;
	// Die Spitze wiegt sich, der Fuß steht.
	x += (px_noise(vec2(h * 2.6 - frame * 0.33, seed * 9.0)) - 0.5) * sway * 2.0 * h;
	// Aufsteigendes Rauschen in zwei Größen reißt Löcher und Zungen.
	vec2 flow = vec2(cell.x * 0.34 + seed * 13.0, cell.y * 0.27 + frame * 0.85);
	float turbulence = px_noise(flow) * 0.62 + px_noise(flow * 2.4 + 4.7) * 0.38;
	float height = mix(0.3, 1.0, clamp(intensity, 0.0, 1.0));
	float rise = h / height;
	// Tropfenform: breit am Fuß, spitz nach oben.
	float width = 0.92 * (1.0 - pow(rise, 1.35)) + 0.06;
	float body = 1.0 - abs(x) / max(width, 0.02);
	float heat = body * (1.15 - rise) + (turbulence - 0.52) * (0.5 + 1.3 * rise);
	float grain = px_hash2(cell * 1.31 + vec2(seed * 5.0, frame * 1.7));
	heat += (grain - 0.5) * 0.1;
	if (rise >= 1.0 || heat <= 0.0) {
		discard;
	}
	vec3 color;
	float light = 1.0;
	if (heat > 0.82) {
		color = color_core;
		light = 1.0 + glow;
	} else if (heat > 0.55) {
		color = color_hot;
		light = 1.0 + glow * 0.8;
	} else if (heat > 0.24) {
		color = color_mid;
		light = 1.0 + glow * 0.5;
	} else {
		color = color_edge;
		light = 1.0 + glow * 0.15;
	}
	ALBEDO = color * light;
}
