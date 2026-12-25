// Fahrbahnmarkierungen: Linien, Zebrastreifen, Pfeile und Fahrräder. Gezeichnet werden sie als Bänder knapp über dem
// Boden. Wie viel eines Bildpunkts die Farbe bedeckt, wird ausgerechnet. So flimmern auch ferne Striche nicht.
// UV.x quer zur Linie von -1 bis 1, UV.y Meter entlang der Linie
// CUSTOM0: halbe Breite, Strich, Lücke, Art (0 = Linie, sonst Summe wie in strassenraum.json)
// CUSTOM1: Richtung quer zur Linie
shader_type spatial;
render_mode specular_disabled, depth_draw_never, cull_disabled;
#include "toon.gdshaderinc"
uniform sampler2D karte : filter_linear, repeat_disable; // wie in boden.gdshader: .r Straße, .a Abstand zur Gleismitte
const vec2 ECKE = vec2(-1000.0, -600.0);
const float SEITE = 1600.0;
varying vec3 welt;
varying flat vec4 mass;
varying vec2 stelle; // Meter quer und entlang

void vertex() {
	mass = CUSTOM0;
	vec3 w = VERTEX; // der Knoten steht im Ursprung
	vec3 blick = w - CAMERA_POSITION_WORLD;
	float fern = length(blick);
	// Das Band ist etwas breiter als die Linie, damit angeschnittene Bildpunkte am Rand noch dazugehören
	float punkt = fern * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // das Vorzeichen hängt vom Grafiktreiber ab
	float rand = min(punkt / max(length(cross(blick / fern, CUSTOM1.xyz)), 0.03), 1.2);
	float quer = UV.x * (mass.x + rand);
	w += CUSTOM1.xyz * quer;
	// Weit weg ist der Boden gröber gezeichnet, darum rückt die Farbe mit der Entfernung etwas nach oben
	w.y += 0.012 + fern * 0.0016;
	stelle = vec2(quer, UV.y);
	welt = w;
	VERTEX = w;
}

// Anteil des Stücks von x - f/2 bis x + f/2, der zwischen a und b liegt
float anteil(float x, float a, float b, float f) { return clamp((min(b, x + 0.5 * f) - max(a, x - 0.5 * f)) / f, 0.0, 1.0); }
float striche(float x, float strich, float takt) { return floor(x / takt) * strich + min(mod(x, takt), strich); }

float strecke(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }
float dreieck(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 ab = b - a, bc = c - b, ca = a - c;
	float s = sign(ab.x * ca.y - ab.y * ca.x);
	vec2 d = min(min(vec2(dot(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0), p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0)), s * ((p - a).x * ab.y - (p - a).y * ab.x)),
		vec2(dot(p - b - bc * clamp(dot(p - b, bc) / dot(bc, bc), 0.0, 1.0), p - b - bc * clamp(dot(p - b, bc) / dot(bc, bc), 0.0, 1.0)), s * ((p - b).x * bc.y - (p - b).y * bc.x))),
		vec2(dot(p - c - ca * clamp(dot(p - c, ca) / dot(ca, ca), 0.0, 1.0), p - c - ca * clamp(dot(p - c, ca) / dot(ca, ca), 0.0, 1.0)), s * ((p - c).x * ca.y - (p - c).y * ca.x)));
	return -sqrt(d.x) * sign(d.y);
}
float kasten(vec2 p, vec2 halb) { vec2 d = abs(p) - halb; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }

// Pfeil von fünf Metern Länge, p.y in Fahrtrichtung, p.x nach rechts. Rückgabe: Abstand zum Rand, innen negativ
float pfeil(vec2 p, int art) {
	bool gerade = (art & 1) > 0;
	float d = 100.0;
	if (gerade) {
		d = min(kasten(p - vec2(0.0, -0.75), vec2(0.075, 1.75)), dreieck(p, vec2(-0.24, 0.9), vec2(0.24, 0.9), vec2(0.0, 2.5)));
	}
	for (int i = 0; i < 2; i++) {
		if ((art & (i == 0 ? 2 : 4)) == 0) continue;
		vec2 q = vec2(i == 0 ? -p.x : p.x, p.y - (gerade ? -1.0 : 0.2));
		if (!gerade) d = min(d, kasten(p - vec2(0.0, -1.15), vec2(0.075, 1.35)));
		d = min(d, strecke(q, vec2(0.0, -0.1), vec2(0.32, 0.75)) - 0.075);
		d = min(d, dreieck(q, vec2(0.10, 1.10), vec2(0.62, 0.42), vec2(0.72, 1.75)));
	}
	for (int i = 0; i < 2; i++) {
		if ((art & (i == 0 ? 8 : 16)) == 0) continue;
		vec2 q = vec2(i == 0 ? -p.x : p.x, p.y);
		d = min(d, strecke(q, vec2(-0.35, -2.4), vec2(0.18, 1.0)) - 0.075);
		d = min(d, dreieck(q, vec2(-0.08, 1.05), vec2(0.42, 0.85), vec2(0.48, 2.5)));
	}
	return d;
}

// Fahrrad, einen Meter breit und anderthalb lang
float rad(vec2 p) {
	p.y /= 1.7; // in der Länge gestreckt, weil man es flach von hinten sieht
	vec2 v = p - vec2(0.27, -0.12), h = p - vec2(-0.27, -0.12);
	float d = min(abs(length(v) - 0.17), abs(length(h) - 0.17));
	vec2 tritt = vec2(-0.03, -0.12), sattel = vec2(-0.12, 0.16), kopf = vec2(0.17, 0.16);
	d = min(d, strecke(p, vec2(-0.27, -0.12), tritt));
	d = min(d, strecke(p, vec2(-0.27, -0.12), sattel));
	d = min(d, strecke(p, tritt, vec2(-0.14, 0.23)));
	d = min(d, strecke(p, tritt, kopf));
	d = min(d, strecke(p, sattel, kopf));
	d = min(d, strecke(p, vec2(0.27, -0.12), vec2(0.15, 0.27)));
	d = min(d, strecke(p, vec2(0.15, 0.27), vec2(0.24, 0.27)));
	d = min(d, strecke(p, vec2(-0.20, 0.23), vec2(-0.08, 0.23)));
	return d - 0.024;
}

void fragment() {
	vec2 f = max(vec2(fwidth(stelle.x), fwidth(stelle.y)), vec2(0.002));
	float deckt;
	if (mass.w > 0.5) {
		int art = int(mass.w + 0.5);
		vec2 p = vec2(stelle.x, stelle.y);
		float d = art == 32 ? rad(p) : pfeil(p, art);
		float weich = max(length(vec2(dFdx(d), dFdy(d))), 0.004);
		deckt = clamp(0.5 - d / weich, 0.0, 1.0) * (1.0 - smoothstep(0.35, 0.9, weich));
	} else {
		deckt = anteil(stelle.x, -mass.x, mass.x, f.x);
		if (mass.z > 0.0) {
			float takt = mass.y + mass.z, x = stelle.y - 0.5 * mass.z;
			deckt *= clamp((striche(x + 0.5 * f.y, mass.y, takt) - striche(x - 0.5 * f.y, mass.y, takt)) / f.y, 0.0, 1.0);
		}
	}
	// Schienen und Bordstein bleiben frei
	vec4 k = textureLod(karte, (welt.xz - ECKE) / SEITE, 0.0);
	float fw = clamp(max(fwidth(welt.x), fwidth(welt.z)) * 0.7, 0.004, 2.0);
	deckt *= smoothstep(0.10, 0.10 + 2.0 * fw, (k.r - 0.5) * 8.0);
	deckt *= smoothstep(0.05, 0.05 + 2.0 * fw, abs(k.a * 4.0 - 0.52));
	// Abgefahren: Reifen und Wetter haben die Farbe dünner gemacht, an einigen Stellen fehlt sie
	vec2 p = welt.xz;
	float grob = rauschen(p * 0.7) * 0.6 + rauschen(p * 2.9) * 0.4;
	float fein = 1.0 - smoothstep(0.02, 0.10, fw);
	float korn = rauschen(p * 21.0) * 0.6 + rauschen(p * 53.0) * 0.4;
	deckt *= mix(0.74, 0.92, grob) * mix(1.0, 0.45 + 0.55 * smoothstep(0.16, 0.42, korn + 0.28 * grob), fein);
	ALBEDO = srgb(vec3(0.95, 0.945, 0.92));
	ALPHA = deckt;
	ROUGHNESS = 1.0;
}
