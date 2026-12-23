// Ziehende Wolkenschatten (Graphics-Modelling, 23.12.2026).
// Große, weiche Schattenfelder wandern langsam über die Karte und dämpfen nur
// das Sonnenlicht. Gelände, Umgebungsmodelle und Soldaten binden diese Datei
// ein, damit ein Haus im Wolkenschatten genauso dunkel wird wie der Boden
// darunter.
//
// Vorher muss pixel_common.gdshaderinc eingebunden sein (px_noise).
// Aufruf in light():  if (LIGHT_IS_DIRECTIONAL) { ndl *= cloud_shade(welt.xz); }
//
// Die Werte sind globale Shader-Parameter (Projekteinstellungen, Abschnitt
// "Shader Globals") und gelten für alle Materialien zugleich. Im Spiel setzt
// sie der Himmel (SkyDirector) aus der aktuellen Stimmung, damit Schatten und
// Wolken am Himmel zusammenpassen:
//   cloud_shadow_strength  0 = keine Wolkenschatten, 1 = Schatten ganz ohne Sonne
//   cloud_shadow_scale     1 / Größe der Wolkenfelder in Metern
//   cloud_shadow_coverage  Anteil des Bodens im Schatten (0 = nichts, 0,5 = die
//                          Hälfte, 1 = alles); folgt der Bewölkung
//   cloud_drift            Verschiebung durch den Wind in Metern (x, z); zählt
//                          SkyDirector weiter, derselbe Wert bewegt die Wolken
//                          am Himmel
global uniform float cloud_shadow_strength;
global uniform float cloud_shadow_scale;
global uniform float cloud_shadow_coverage;
global uniform vec2 cloud_drift;

// Anteil des Sonnenlichts (0..1), der am Weltpunkt xz durch die Wolken kommt.
float cloud_shade(vec2 xz) {
	vec2 q = (xz - cloud_drift) * cloud_shadow_scale;
	float c = px_noise(q) * 0.6 + px_noise(q * 2.3 + 11.0) * 0.3 + px_noise(q * 5.1 + 3.0) * 0.1;
	c += (0.5 - cloud_shadow_coverage) * 0.9;
	return mix(1.0, smoothstep(0.38, 0.62, c), cloud_shadow_strength);
}
