shader_type spatial;
// Regentropfen (Graphics-Modelling, 23.12.2026): ein schmaler, heller Strich
// je Partikel, in der Fallrichtung verwischt.
//
// Das Partikelsystem (RainEffect) richtet die y-Achse jedes Tropfens nach
// seiner Geschwindigkeit aus. Der Strich liegt auf dieser Achse und dreht sich
// um sie zur Kamera. Unbeleuchtet und ohne Schatten; er schreibt keine Tiefe,
// wird aber von allem verdeckt, was davorliegt (Dächer, Bäume).
//
// Weit entfernte Striche wären schmaler als ein Bildpunkt und würden flimmern.
// Sie werden deshalb auf rund einen Bildpunkt verbreitert und im selben Maß
// durchsichtiger.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Farbe und Deckkraft eines Strichs aus der Nähe.
uniform vec4 drop_color : source_color = vec4(0.72, 0.76, 0.8, 0.2);
// Breite eines Strichs in Metern.
uniform float drop_width = 0.012;
// Länge eines Strichs in Metern.
uniform float drop_length = 0.8;
// Kleinste Breite als Winkel (Breite geteilt durch Entfernung); 0,0009
// entspricht etwa einem Bildpunkt bei 1080 Zeilen.
uniform float min_angle = 0.0009;
// Tropfen dichter als near_fade.x Meter vor der Linse sind unsichtbar, ab
// near_fade.y voll sichtbar. Sonst ziehen dicke Balken durchs Bild.
uniform vec2 near_fade = vec2(2.5, 8.0);

varying float visibility;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - center;
	float distance_m = length(to_camera);
	vec3 side = normalize(cross(axis, to_camera));
	float width = max(drop_width, distance_m * min_angle);
	visibility = drop_width / width * smoothstep(near_fade.x, near_fade.y, distance_m);
	vec3 world = center + side * VERTEX.x * width + axis * VERTEX.y * drop_length;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	// Zu beiden Enden hin läuft der Strich aus.
	float along = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = drop_color.rgb;
	ALPHA = drop_color.a * visibility * smoothstep(0.0, 0.6, along);
}
