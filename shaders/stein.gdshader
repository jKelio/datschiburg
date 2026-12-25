// Flächen mit Vertexfarbe: Wahrzeichen, Fahrzeuge, Requisiten.
// Mit bauwerk = true erkennt der Shader am Farbton, was er vor sich hat: Fensterglas, Wasser, Ziegel, Kupfer und Bronze,
// Backstein oder Putz.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
#include "ziegel.gdshaderinc"
uniform vec3 lack : source_color = vec3(1.0);
uniform bool bauwerk = false; // nur für Unbewegtes, die Struktur hängt an Weltkoordinaten
// Nur an Autos: Blinker links, Blinker rechts, Bremslicht, dazu der Versatz im Blinktakt, negativ bei Wagen, deren Blinker
// hinter dunkelrotem Glas sitzt. Alles andere lässt es auf null.
instance uniform vec4 leuchten = vec4(0.0);
varying vec3 welt;
varying flat vec3 ton; // Farbe einer Ecke, gleich im ganzen Dreieck
varying float seite;   // im Modell, links negativ

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ton = COLOR.rgb;
	seite = VERTEX.x;
}

void fragment() {
	// Die Kantenglättung rechnet auch Stellen knapp neben dem Dreieck. Auf den feinen Figuren der Brunnen rutscht der Verlauf
	// dort unter null, und es entstehen schwarze Punkte. Darum darf die Farbe nur wenig vom Ton der Ecke abweichen.
	vec3 c = srgb(clamp(COLOR.rgb, ton * 0.7, ton * 1.4)) * lack;
	if (bauwerk) {
		vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001, 0.0, 0.0));
		vec2 d = vec2(dot(welt, quer), welt.y / sqrt(max(1.0 - n.y * n.y, 0.01)));
		float fw = max(fwidth(d.x), fwidth(d.y)) * 0.8 + 0.004;
		float nah = 1.0 - smoothstep(0.02, 0.10, fw);
		if (c.b > c.r * 2.0 && c.b > 0.06 && c.b < 0.12) {
			// Alte Scheiben sind nicht plan, darum schwankt die Spiegelung ein wenig
			c = fensterglas(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), n) * (0.80 + 0.45 * rauschen(d * 0.9));
		} else if (c.b > c.r * 2.0 && c.b > 0.5) {
			c = wasserfarbe(welt.xz, normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), TIME, nah); // Brunnenbecken
		} else if (c.r > c.g * 2.2 && n.y > 0.25 && n.y < 0.95) {
			c = mix(c, vec3(dot(c, vec3(0.30, 0.59, 0.11))), 0.16) * 0.86; // so gedeckt wie die Dächer der Wohnhäuser
			c = ziegel(c, d, fw, rauschen(welt.xz * 0.23) * 0.6 + rauschen(welt.xz * 0.9) * 0.4);
		} else if (c.g > c.r * 1.25) {
			c *= 0.84 + 0.30 * rauschen(vec2(d.x * 1.9, d.y * 0.22)); // Kupfer: Laufspuren in der Patina
		} else if (abs(n.y) < 0.3 && c.r > 0.33 && c.r > c.g * 1.42 && c.r < c.g * 2.2 && c.b > c.g * 0.4) {
			c = backstein(c, d, fw); // Dom. Die Schwelle bei Rot hält Holz heraus, die bei Blau Gold.
		} else {
			c *= 0.93 + 0.10 * rauschen(d * vec2(0.33, 0.21)) + 0.05 * nah * (rauschen(d * 7.0) - 0.5);
			c *= 1.0 - 0.07 * smoothstep(0.55, 0.9, rauschen(vec2(d.x * 1.3, d.y * 0.10)));
		}
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	if (leuchten.x + leuchten.y + leuchten.z > 0.0) { // Die Gläser erkennt man an den Farben BLINKER, ROT und DUNKELROT aus autos.py
		bool blinker = distance(ton, vec3(0.941, 0.627, 0.188)) < 0.02 || leuchten.w < 0.0 && distance(ton, vec3(0.557, 0.102, 0.090)) < 0.02;
		bool rueck = distance(ton, vec3(0.831, 0.165, 0.125)) < 0.02;
		float an = float(rueck) * leuchten.z + float(blinker) * (seite < 0.0 ? leuchten.x : leuchten.y) * step(fract(TIME * 1.5 + leuchten.w), 0.5);
		if (an > 0.5) {
			ALBEDO = vec3(0.0);
			EMISSION = blinker ? vec3(1.0, 0.62, 0.06) : vec3(1.0, 0.045, 0.03);
		}
	}
}
