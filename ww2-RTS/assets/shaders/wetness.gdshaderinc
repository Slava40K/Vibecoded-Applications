// Nässe durch Regen (Graphics-Modelling, 23.12.2026).
// Nasse Flächen sind dunkler und etwas satter, und sie spiegeln den Himmel
// stärker. Gelände, Umgebungsmodelle und Soldaten binden diese Datei ein,
// damit ein Haus im Regen genauso nass wirkt wie der Boden davor.
//
// Aufruf in fragment():  ALBEDO = wet_albedo(farbe, anteil);
//                        ROUGHNESS = wet_roughness(rauheit, anteil);
// anteil: wie viel Regen die Fläche abbekommt (1 = offener Boden).
//
// ground_wetness ist ein globaler Shader-Parameter (Projekteinstellungen,
// Abschnitt "Shader Globals"): 0 = trocken, 1 = durchnässt. Im Spiel zählt
// ihn GroundWetness mit dem Regen hoch und beim Abtrocknen herunter.
global uniform float ground_wetness;

// Farbe col einer Fläche, die den Anteil amount (0..1) des Regens abbekommt.
vec3 wet_albedo(vec3 col, float amount) {
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 soaked = mix(vec3(grey), col, 1.18) * 0.76;
	return mix(col, soaked, ground_wetness * amount);
}

// Rauheit rough einer Fläche, die den Anteil amount (0..1) des Regens abbekommt.
float wet_roughness(float rough, float amount) {
	return mix(rough, rough * 0.55, ground_wetness * amount);
}
