shader_type sky;
// Realistischer Himmel (Graphics-Modelling, 23.12.2026).
//
// Drei Teile, alle gerechnet und nicht gemalt:
//   1. Lufthülle: Das Sonnenlicht wird auf dem Weg durch die Luft gestreut
//      (Rayleigh an Luftmolekülen, Mie an Dunst, Ozon schluckt Gelb). Daraus
//      entstehen von selbst das Blau oben, der helle Dunst am Horizont und
//      die roten Farben bei tiefer Sonne.
//   2. Haufenwolken mit echter Tiefe: Der Sehstrahl läuft schrittweise durch
//      eine Wolkenschicht (cloud_base bis cloud_base + cloud_thickness) und
//      fragt an jedem Schritt die Rauschtextur cloud_noise. Je Schritt läuft
//      ein zweiter, kurzer Strahl zur Sonne und misst, wie viel Wolke
//      davorliegt. So bekommen die Wolken helle Sonnenseiten, dunkle
//      Unterseiten und leuchtende Ränder.
//   3. Schleierwolken weit oben (eine dünne Schicht) und die Sonnenscheibe.
//
// Richtung der Sonne: das erste Richtungslicht der Szene (LIGHT0), also die
// gemeinsame Sonne scenes/environment/sun.tscn. Ohne Licht gilt
// fallback_sun_direction.
//
// Wetter: Alle Werte, die sich mit dem Wetter ändern, sind Uniforms. Sie
// werden nicht hier von Hand gesetzt, sondern aus einer Stimmung (SkyMood)
// von SkyDirector geschrieben. Der Wolkenzug kommt aus dem globalen
// Shader-Parameter cloud_drift (Meter), den SkyDirector je Bild weiterzählt;
// die Wolkenschatten am Boden (cloud_shadow.gdshaderinc) lesen denselben Wert.
//
// Kosten: Die Wolken rechnen nur dort, wo der Himmel im Bild zu sehen ist
// (keine Vorab-Durchgänge in halber Auflösung, die immer liefen). Schaut die
// Kamera steil nach unten, kostet der Himmel nichts. Für das Umgebungslicht
// (AT_CUBEMAP_PASS) läuft eine sparsame Fassung mit wenigen Schritten.
// Stellschrauben: cloud_steps und cloud_light_steps.

// Rauschwürfel aus tools/sky_gen/make_cloud_noise.py (R Grundform, G Ränder,
// B großräumige Verteilung).
uniform sampler3D cloud_noise : repeat_enable, filter_linear_mipmap;

group_uniforms luft;
// Stärke der Sonne oberhalb der Lufthülle. Am Boden kommt bei 28° Sonnenhöhe
// etwa das 0,9-Fache an; 1,75 passt zur Sonne der Karten (Stärke 1,6).
uniform float sun_energy = 1.75;
// Helligkeit des ganzen Himmels (1 = wie gerechnet).
uniform float sky_energy : hint_range(0.0, 4.0) = 1.0;
// Dunst in der ganzen Lufthülle (1 = klare Luft, 4 = diesig).
uniform float haze : hint_range(0.0, 12.0) = 1.6;
// Dichter Dunst dicht über dem Boden, der den Horizont weich macht
// (0 = keiner, 1 = kräftig).
uniform float ground_haze : hint_range(0.0, 2.0) = 0.35;
// Farbton unter dem Horizont, bezogen auf die Helligkeit des Horizonts. Dort
// ist kein Gelände mehr zu sehen, nur Dunst; der Ton färbt aber den Nebel
// über dem Gelände, wenn die Kamera nach unten schaut, und das Licht von unten.
// Der Wert ist so gewählt, dass die Spielsicht von oben so hell bleibt wie mit
// dem früheren Himmel.
uniform vec3 ground_color : source_color = vec3(0.68, 0.6, 0.47);
// Wie weit unter dem Horizont der Dunst in den Bodenton übergegangen ist
// (Sinus des Winkels; 0,12 sind rund 7 Grad).
uniform float ground_blend : hint_range(0.02, 0.6) = 0.12;
// Größe der Sonnenscheibe (1 = echt, etwa ein halbes Grad).
uniform float sun_disc_scale : hint_range(0.0, 6.0) = 1.6;
// Helligkeit der Sonnenscheibe (begrenzt, damit das Bild nicht ausbrennt).
uniform float sun_disc_energy : hint_range(0.0, 200.0) = 45.0;
// Richtung zur Sonne, falls die Szene kein Richtungslicht hat.
uniform vec3 fallback_sun_direction = vec3(-0.6764, 0.4695, 0.5675);

group_uniforms wolken;
// Anteil des Himmels, den Haufenwolken bedecken (0 = wolkenlos, 1 = bedeckt).
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
// Dichte der Wolken (0 = dünn und durchscheinend, 1 = schwer und dunkel).
uniform float cloud_density : hint_range(0.0, 1.0) = 0.55;
// Wie stark die Ränder ausfransen (0 = glatte Ballen, 1 = zerrissen).
uniform float cloud_erosion : hint_range(0.0, 1.0) = 0.55;
// Höhe der Wolkenunterseite über dem Boden in Metern.
uniform float cloud_base : hint_range(300.0, 6000.0) = 1300.0;
// Dicke der Wolkenschicht in Metern.
uniform float cloud_thickness : hint_range(200.0, 6000.0) = 2000.0;
// Helligkeit der Wolken im Sonnenlicht.
uniform float cloud_brightness : hint_range(0.0, 4.0) = 1.0;
// Schleierwolken in großer Höhe (0 = keine, 1 = dichter Schleier).
uniform float cirrus_amount : hint_range(0.0, 1.0) = 0.35;
// Grobe Schritte des Sehstrahls durch die Wolkenschicht. Trifft einer eine
// Wolke, geht es mit feineren Schritten weiter. Mehr = feiner und teurer.
uniform int cloud_steps : hint_range(8, 128) = 64;
// Schritte des Strahls zur Sonne je Wolkenschritt.
uniform int cloud_light_steps : hint_range(1, 12) = 4;

// Verschiebung der Wolken durch den Wind in Metern (x, z). Zählt SkyDirector
// weiter; ohne ihn stehen die Wolken still.
global uniform vec2 cloud_drift;

// ---------------------------------------------------------------------------
// Lufthülle. Längen hier in Kilometern, Ursprung im Erdmittelpunkt.
// ---------------------------------------------------------------------------
const float RG = 6360.0; // Erdradius
const float RT = 6460.0; // Oberkante der Lufthülle
const vec3 BETA_RAYLEIGH = vec3(5.802e-3, 13.558e-3, 33.1e-3);
const float BETA_MIE_SCATTER = 3.996e-3;
const float BETA_MIE_EXTINCT = 4.40e-3;
const vec3 BETA_OZONE = vec3(0.650e-3, 1.881e-3, 0.085e-3);
const float BETA_GROUND_HAZE = 0.22; // je km bei ground_haze = 1
const float H_RAYLEIGH = 8.0;
const float H_MIE = 1.2;
const float H_GROUND_HAZE = 0.25;
const float MIE_G = 0.8;
// Anteil des mehrfach gestreuten Lichts (Näherung, hellt Horizont und
// Dämmerung auf).
const float MULTI_SCATTER = 0.42;

// Dichten in der Höhe h (km): x Luft, y Dunst, z Ozon, w Bodendunst.
vec4 air_density(float h) {
	return vec4(exp(-h / H_RAYLEIGH), exp(-h / H_MIE),
			max(0.0, 1.0 - abs(h - 25.0) / 15.0), exp(-h / H_GROUND_HAZE));
}

// Schwächung je km aus den Dichten d.
vec3 air_extinction(vec4 d) {
	return BETA_RAYLEIGH * d.x + vec3(BETA_MIE_EXTINCT * haze * d.y)
			+ BETA_OZONE * d.z + vec3(BETA_GROUND_HAZE * ground_haze * d.w);
}

// Entfernung bis zum Austritt aus einer Kugel mit Radius r (Start innen).
float sphere_exit(vec3 ro, vec3 rd, float r) {
	float b = dot(ro, rd);
	float c = dot(ro, ro) - r * r;
	return -b + sqrt(max(b * b - c, 0.0));
}

// Anteil des Sonnenlichts, der vom Rand der Lufthülle bis zum Punkt p kommt.
vec3 sun_transmittance(vec3 p, vec3 sun_dir, int steps) {
	float b = dot(p, sun_dir);
	float closest = dot(p, p) - b * b;
	if (b < 0.0 && closest < RG * RG) {
		return vec3(0.0); // die Erde liegt davor
	}
	float reach = sphere_exit(p, sun_dir, RT);
	vec4 depth = vec4(0.0);
	float n = float(steps);
	for (int i = 0; i < steps; i++) {
		// Schritte werden nach außen länger, weil die Luft unten dicht ist.
		float u0 = float(i) / n;
		float u1 = float(i + 1) / n;
		float ta = reach * u0 * u0;
		float tb = reach * u1 * u1;
		vec3 q = p + sun_dir * (0.5 * (ta + tb));
		depth += air_density(max(length(q) - RG, 0.0)) * (tb - ta);
	}
	return exp(-air_extinction(depth));
}

float phase_rayleigh(float c) {
	return 3.0 / (16.0 * PI) * (1.0 + c * c);
}

float phase_hg(float c, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5));
}

// Läuft von t0 bis t1 (km) durch die Luft. light und transmit sind beim
// Aufruf Startwerte (0 und 1) und danach das gestreute Licht und der Anteil
// des Lichts von dahinter. shade dämpft das Sonnenlicht auf der Strecke
// (Luft unter einer Wolkendecke).
void march_air(vec3 ro, vec3 rd, vec3 sun_dir, float t0, float t1, int steps, int sun_steps,
		float shade, inout vec3 light, inout vec3 transmit) {
	float c = dot(rd, sun_dir);
	float pr = phase_rayleigh(c);
	float pm = phase_hg(c, MIE_G);
	float ph = mix(phase_hg(c, 0.6), 1.0 / (4.0 * PI), 0.5); // Bodendunst streut breiter
	float n = float(steps);
	for (int i = 0; i < steps; i++) {
		float u0 = float(i) / n;
		float u1 = float(i + 1) / n;
		float ta = t0 + (t1 - t0) * u0 * u0;
		float tb = t0 + (t1 - t0) * u1 * u1;
		float dt = tb - ta;
		vec3 p = ro + rd * (0.5 * (ta + tb));
		vec4 d = air_density(max(length(p) - RG, 0.0));
		vec3 ext = air_extinction(d);
		vec3 sun = sun_transmittance(p, sun_dir, sun_steps) * shade;
		vec3 sr = BETA_RAYLEIGH * d.x;
		float sm = BETA_MIE_SCATTER * haze * d.y;
		float sh = BETA_GROUND_HAZE * ground_haze * d.w * 0.92;
		vec3 source = (sr * pr + sm * pm + sh * ph) * sun
				+ (sr + sm + sh) * sun * (MULTI_SCATTER / (4.0 * PI));
		vec3 step_t = exp(-ext * dt);
		light += transmit * source * (1.0 - step_t) / max(ext, vec3(1e-7));
		transmit *= step_t;
	}
}

// ---------------------------------------------------------------------------
// Wolken. Längen hier in Metern, Weltkoordinaten der Karte.
// ---------------------------------------------------------------------------
const float RG_M = 6360000.0;
// Größe einer Kachel des Rauschwürfels in Metern je Verwendung.
const float FIELD_TILE = 43000.0;
const float SHAPE_TILE = 7300.0;
const float DETAIL_TILE = 1450.0;
// Schwächung je Meter in dichter Wolke bei cloud_density = 1.
const float CLOUD_EXTINCTION = 0.05;
// Wie schnell die Dichte vom Rand zum Kern ansteigt (scharfe Wolkenränder).
const float CLOUD_RAMP = 2.6;
// Weiter entfernte Wolken liegen ohnehin im Dunst.
const float CLOUD_MAX_START = 150000.0;
const float CLOUD_MAX_SPAN = 30000.0;
const float CIRRUS_HEIGHT = 9000.0;

// Höhe über dem (gekrümmten) Boden. eye_xz ist der Fußpunkt der Kamera.
float altitude(vec3 p, vec2 eye_xz) {
	vec2 d = p.xz - eye_xz;
	return p.y + dot(d, d) / (2.0 * RG_M);
}

// Entfernung, in der ein Strahl aus der Höhe y0 die Höhe h erreicht
// (y0 < h). dy ist der Anteil der Strahlrichtung nach oben.
float shell_distance(float y0, float dy, float h) {
	float a = max(1.0 - dy * dy, 0.0) / (2.0 * RG_M);
	float c = y0 - h;
	float disc = dy * dy - 4.0 * a * c;
	if (a < 1e-12) {
		return dy > 1e-6 ? -c / dy : -1.0;
	}
	return (-dy + sqrt(max(disc, 0.0))) / (2.0 * a);
}

// Entfernung bis zum Boden oder -1, wenn der Strahl ihn nicht trifft.
float ground_distance(float y0, float dy) {
	if (dy >= 0.0) {
		return -1.0;
	}
	float a = max(1.0 - dy * dy, 0.0) / (2.0 * RG_M);
	float disc = dy * dy - 4.0 * a * y0;
	if (disc < 0.0) {
		return -1.0;
	}
	if (a < 1e-12) {
		return -y0 / dy;
	}
	return (-dy - sqrt(disc)) / (2.0 * a);
}

// Wolkendichte 0..1 am Punkt p. height01 ist die Lage in der Schicht
// (0 Unterseite, 1 Oberseite). fine rechnet die ausgefransten Ränder mit.
// step_length ist der Abstand zum nächsten Messpunkt in Metern: Formen, die
// kleiner sind als ein Schritt, werden aus einer gröberen Stufe der Textur
// gelesen, sonst flimmern ferne Wolken.
float cloud_density_at(vec3 p, float height01, bool fine, float step_length) {
	if (height01 <= 0.0 || height01 >= 1.0) {
		return 0.0;
	}
	vec3 q = vec3(p.x - cloud_drift.x, p.y, p.z - cloud_drift.y);
	// Großräumige Verteilung: Wolkenfelder und Lücken.
	float field = textureLod(cloud_noise, vec3(q.x, 0.0, q.z) / FIELD_TILE + vec3(0.13, 0.37, 0.71), 0.0).b;
	float spread = 1.1 * min(1.0, cloud_coverage * 3.0);
	float cover = clamp(cloud_coverage + (field - 0.5) * spread, 0.0, 1.0);
	// Nach oben werden die Wolken schmaler (runde Kuppen). Eine geschlossene
	// Decke bleibt bis oben dicht.
	float taper = mix(1.0, mix(0.34, 0.9, cloud_coverage * cloud_coverage), smoothstep(0.04, 0.95, height01));
	float limit = 1.0 - cover * taper;
	float lod_shape = clamp(log2(step_length / (SHAPE_TILE / 64.0)), 0.0, 5.0);
	vec4 mid = textureLod(cloud_noise, q / (SHAPE_TILE * 0.37) + vec3(0.17, 0.43, 0.29), min(lod_shape + 1.4, 6.0));
	float shape = textureLod(cloud_noise, q / SHAPE_TILE, lod_shape).r * 0.64 + mid.r * 0.2 + mid.g * 0.16;
	float d = clamp((shape - limit) / max(1.0 - limit, 1e-3), 0.0, 1.0);
	d *= smoothstep(0.0, 0.07, height01) * smoothstep(1.0, 0.8, height01);
	if (d <= 0.0) {
		return 0.0;
	}
	if (!fine) {
		return clamp(d * CLOUD_RAMP, 0.0, 1.0);
	}
	float lod_detail = clamp(log2(step_length / (DETAIL_TILE / 64.0)) - 0.5, 0.0, 6.0);
	vec3 dq = q / DETAIL_TILE;
	float detail = textureLod(cloud_noise, dq, lod_detail).g * 0.66
			+ textureLod(cloud_noise, dq * 3.3 + vec3(0.31, 0.57, 0.11), min(lod_detail + 1.7, 6.0)).g * 0.34;
	// Unten fasrig, oben quellend (dort bleiben die runden Zellkerne stehen).
	detail = mix(detail, 1.0 - detail, clamp(height01 * 5.0, 0.0, 1.0));
	float bite = detail * cloud_erosion;
	return clamp((d - bite) / max(1.0 - bite, 1e-3) * CLOUD_RAMP, 0.0, 1.0);
}

float hash13(vec3 p_in) {
	vec3 p = fract(p_in * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Läuft durch die Wolkenschicht. Liefert Farbe (rgb, schon mit der Deckung
// gewichtet) und Deckung (a). mean_distance ist die mittlere Entfernung des
// sichtbaren Teils der Wolke in Metern.
vec4 march_clouds(vec3 eye, vec3 rd, vec3 sun_dir, vec3 sun_light, vec3 ambient_top, vec3 ambient_bottom,
		float jitter, int steps, int light_steps, bool fine, out float mean_distance) {
	mean_distance = 0.0;
	if (cloud_coverage <= 0.001) {
		return vec4(0.0);
	}
	float y0 = eye.y;
	if (ground_distance(y0, rd.y) > 0.0) {
		return vec4(0.0);
	}
	float t0 = shell_distance(y0, rd.y, cloud_base);
	float t1 = shell_distance(y0, rd.y, cloud_base + cloud_thickness);
	if (t0 < 0.0 || t1 <= t0 || t0 > CLOUD_MAX_START) {
		return vec4(0.0);
	}
	t1 = min(t1, t0 + CLOUD_MAX_SPAN);
	// Leerer Himmel wird in großen Schritten durchquert. Trifft ein Schritt
	// eine Wolke, geht es einen Schritt zurück und mit kleinen Schritten
	// hindurch. So sind die Ränder genau, ohne dass überall fein gerechnet wird.
	float big = (t1 - t0) / float(steps);
	float small = max(big * 0.4, 8.0);
	float t = t0 + big * jitter;
	float sigma_scale = CLOUD_EXTINCTION * mix(0.25, 1.0, cloud_density);
	float cos_sun = dot(rd, sun_dir);
	float light_reach = cloud_thickness * 0.55;
	float transmit = 1.0;
	vec3 color = vec3(0.0);
	float weight = 0.0;
	bool inside = false;
	int misses = 0;
	int budget = steps * 3;
	for (int i = 0; i < budget; i++) {
		if (t >= t1) {
			break;
		}
		vec3 p = eye + rd * t;
		float h = (altitude(p, eye.xz) - cloud_base) / cloud_thickness;
		if (!inside) {
			if (cloud_density_at(p, h, false, big) > 0.0) {
				inside = true;
				misses = 0;
				t = max(t - big, t0) + small * jitter;
			} else {
				t += big;
			}
			continue;
		}
		float d = cloud_density_at(p, h, fine, small);
		// In dünnem Wolkendunst genügen längere Schritte.
		float advance = small * mix(2.5, 1.0, clamp(d * 5.0, 0.0, 1.0));
		if (d > 0.002) {
			misses = 0;
			float sigma = d * sigma_scale;
			// Wie viel Wolke liegt zwischen hier und der Sonne?
			float tau = 0.0;
			float ln = float(light_steps);
			for (int j = 0; j < light_steps; j++) {
				float u0 = float(j) / ln;
				float u1 = float(j + 1) / ln;
				float sa = light_reach * u0 * u0;
				float sb = light_reach * u1 * u1;
				vec3 lp = p + sun_dir * (0.5 * (sa + sb));
				float lh = (altitude(lp, eye.xz) - cloud_base) / cloud_thickness;
				tau += cloud_density_at(lp, lh, false, max(sb - sa, small)) * sigma_scale * (sb - sa);
			}
			// Mehrfachstreuung in drei Stufen: jede Stufe dringt tiefer ein,
			// ist schwächer und streut breiter.
			float lit = 0.0;
			float a = 1.0;
			float b = 1.0;
			float g = 1.0;
			for (int k = 0; k < 3; k++) {
				float phase = mix(phase_hg(cos_sun, -0.3 * g), phase_hg(cos_sun, 0.8 * g), 0.6);
				lit += b * phase * exp(-tau * a);
				a *= 0.38;
				b *= 0.46;
				g *= 0.5;
			}
			// Frische Ränder zur Sonne hin sind etwas dunkler ("Puderzucker").
			float powder = mix(1.0, 1.0 - exp(-sigma * 420.0), 0.35 * clamp(0.8 - 0.5 * cos_sun, 0.0, 1.0));
			vec3 ambient = mix(ambient_bottom, ambient_top, clamp(h * 1.15, 0.0, 1.0))
					* mix(1.0, 0.55, clamp(d * 1.6, 0.0, 1.0) * (1.0 - h));
			vec3 source = sun_light * (lit * powder * 4.0 * PI * cloud_brightness) + ambient;
			float step_t = exp(-sigma * advance);
			float part = transmit * (1.0 - step_t);
			color += source * part;
			mean_distance += t * part;
			weight += part;
			transmit *= step_t;
			if (transmit < 0.012) {
				transmit = 0.0;
				break;
			}
		} else {
			misses++;
			if (misses > 2) {
				inside = false;
			}
		}
		t += advance;
	}
	mean_distance = weight > 1e-4 ? mean_distance / weight : 0.0;
	return vec4(color, 1.0 - transmit);
}

// Schleierwolken: dünne Schicht in großer Höhe. Liefert Deckung 0..1.
float cirrus_cover(vec3 eye, vec3 rd) {
	if (cirrus_amount <= 0.001 || ground_distance(eye.y, rd.y) > 0.0) {
		return 0.0;
	}
	float t = shell_distance(eye.y, rd.y, CIRRUS_HEIGHT);
	if (t < 0.0) {
		return 0.0;
	}
	vec2 xz = eye.xz + rd.xz * t - cloud_drift * 2.5;
	// In Zugrichtung leicht gestreckt und verwirbelt: lange, weiche Fasern.
	vec2 along = vec2(0.94, 0.34);
	vec2 uv = vec2(dot(xz, along), dot(xz, vec2(-along.y, along.x)) * 1.5) / 26000.0;
	vec2 warp = vec2(textureLod(cloud_noise, vec3(uv * 0.4, 0.21), 0.0).b,
			textureLod(cloud_noise, vec3(uv * 0.4 + 0.47, 0.58), 0.0).b) - 0.5;
	vec3 q = vec3(uv + warp * 0.22, 0.63);
	float fibres = textureLod(cloud_noise, q, 0.0).b * 0.55 + textureLod(cloud_noise, q * 2.3 + 0.37, 0.0).r * 0.28
			+ textureLod(cloud_noise, q * 6.1 + 0.71, 0.0).g * 0.17;
	float patches = textureLod(cloud_noise, vec3(xz / 97000.0, 0.83), 0.0).b;
	float threshold = 1.02 - cirrus_amount * 0.62;
	float cover = smoothstep(threshold, threshold + 0.3, fibres * 0.75 + patches * 0.45);
	// Zum Horizont hin verlieren sie sich im Dunst.
	return cover * exp(-t / 160000.0) * 0.6;
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(fallback_sun_direction);
	bool cheap = AT_CUBEMAP_PASS;
	int air_steps = cheap ? 6 : 10;
	int sun_steps = cheap ? 3 : 4;

	// Kamera: in der Luftrechnung zählt nur ihre Höhe.
	float eye_height = clamp(POSITION.y, 1.0, 900.0);
	vec3 eye = vec3(POSITION.x, eye_height, POSITION.z);
	vec3 ro = vec3(0.0, RG + eye_height * 0.001, 0.0);
	vec3 sun_top = vec3(sun_energy);

	// Licht, das in Wolkenhöhe ankommt, und das Streulicht des Himmels dort.
	vec3 cloud_point = vec3(0.0, RG + (cloud_base + cloud_thickness * 0.5) * 0.001, 0.0);
	vec3 sun_at_clouds = sun_top * sun_transmittance(cloud_point, sun_dir, 6);
	float sun_luma = dot(sun_at_clouds, vec3(0.3, 0.5, 0.2));
	vec3 sky_tint = mix(vec3(sun_luma), sun_at_clouds * vec3(0.42, 0.62, 1.0) * 1.35 + vec3(0.004, 0.006, 0.012) * sun_energy, 0.8);
	vec3 ambient_top = sky_tint * 0.36;
	vec3 ambient_bottom = sky_tint * 0.1 + sun_at_clouds * ground_color * 0.06 * max(sun_dir.y, 0.0);
	// Unter einer dichten Decke kommt weniger Licht in der Luft darunter an.
	float deck = smoothstep(0.55, 1.0, cloud_coverage) * mix(0.4, 1.0, cloud_density);
	float under_clouds = mix(1.0, 0.28, deck);
	ambient_bottom *= mix(1.0, 0.75, deck);

	float jitter = hash13(rd * 913.7 + 3.1);
	float cloud_distance = 0.0;
	vec4 clouds = march_clouds(eye, rd, sun_dir, sun_at_clouds, ambient_top, ambient_bottom, jitter,
			cheap ? 10 : cloud_steps, cheap ? 2 : cloud_light_steps, !cheap, cloud_distance);

	// Strecke durch die Luft: bis zum Boden oder bis zum Rand der Lufthülle.
	float b = dot(ro, rd);
	float h0 = eye_height * 0.001;
	float disc = b * b - h0 * (2.0 * RG + h0);
	bool hits_ground = b < 0.0 && disc > 0.0;
	float t_end = hits_ground ? -b - sqrt(disc) : sphere_exit(ro, rd, RT);

	vec3 light = vec3(0.0);
	vec3 transmit = vec3(1.0);
	if (hits_ground) {
		// Unter dem Horizont: derselbe Dunst wie knapp darüber, nach unten
		// hin in den Bodenton übergehend. So gibt es keine Kante am Horizont.
		vec3 hd = normalize(vec3(rd.x, 0.012, rd.z));
		march_air(ro, hd, sun_dir, 0.0, sphere_exit(ro, hd, RT), air_steps, sun_steps, under_clouds, light, transmit);
		vec3 horizon = light * (PI * sun_energy);
		vec3 below = ground_color * dot(horizon, vec3(0.3, 0.5, 0.2));
		light = mix(horizon, below, smoothstep(0.0, ground_blend, -rd.y));
	} else {
		// Vor und hinter den Wolken getrennt, damit ferne Wolken im Dunst
		// verblassen.
		float split = clouds.a > 0.004 ? clamp(cloud_distance * 0.001, 0.05, t_end * 0.9) : 0.0;
		if (split > 0.0) {
			march_air(ro, rd, sun_dir, 0.0, split, cheap ? 3 : 4, sun_steps, under_clouds, light, transmit);
		}
		vec3 far_light = vec3(0.0);
		vec3 far_transmit = vec3(1.0);
		// Ohne Wolke im Strahl gilt knapp über dem Horizont dieselbe Dämpfung
		// wie darunter.
		float far_shade = split > 0.0 ? 1.0 : mix(under_clouds, 1.0, smoothstep(0.0, 0.2, rd.y));
		// Hinter einer undurchsichtigen Wolke ist nichts zu sehen; dort wird
		// die Luft dahinter nicht gerechnet.
		if (clouds.a < 0.985) {
			march_air(ro, rd, sun_dir, split, t_end, split > 0.0 ? (cheap ? 4 : 7) : air_steps, sun_steps, far_shade,
					far_light, far_transmit);
			far_light *= PI * sun_energy;
		}

		// Sonnenscheibe mit dunklerem Rand.
		float sun_radius = 0.00465 * sun_disc_scale;
		float angle = acos(clamp(dot(rd, sun_dir), -1.0, 1.0));
		float edge = 1.0 - smoothstep(sun_radius * 0.92, sun_radius * 1.04, angle);
		float limb = sqrt(max(1.0 - pow(angle / sun_radius, 2.0), 0.0));
		vec3 disc_light = sun_top * sun_disc_energy * edge * mix(0.45, 1.0, limb);

		// Schleierwolken liegen hinter den Haufenwolken.
		float cirrus = cirrus_cover(eye, rd);
		float cs = dot(rd, sun_dir);
		vec3 cirrus_light = sun_at_clouds * (0.5 + 2.2 * phase_hg(cs, 0.55) + 0.25 * phase_hg(cs, 0.92)) + ambient_top * 0.9;
		vec3 total_transmit = transmit * far_transmit;
		vec3 back = far_light * (1.0 - cirrus * 0.35)
				+ far_transmit * (cirrus_light * cirrus + disc_light * (1.0 - cirrus * 0.6));

		light = light * (PI * sun_energy) + transmit * (clouds.rgb + (1.0 - clouds.a) * back);
		// Nachts nicht ganz schwarz.
		light += vec3(0.0012, 0.0016, 0.0026) * (1.0 - clouds.a) * total_transmit;
	}

	vec3 color = light * sky_energy;
	// Feines Rauschen gegen Farbstufen in den weichen Verläufen.
	color += (hash13(rd * 517.3 + 7.7) - 0.5) * (1.5 / 255.0) * max(color, vec3(0.02));
	COLOR = max(color, vec3(0.0));
}
