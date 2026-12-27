// Haut, Haare und Kleidung der Figuren. Die Bilder baut werkzeuge/figurbilder.py, die Netze werkzeuge/figuren.py.
// UV = Lage auf dem Blatt (ohne Blatt Meter auf dem Stoff), UV2 = (x, y) am mittleren Körper,
// CUSTOM0 = (z, Lauf am Arm: 0 Schulter, 1 Ellbogen, 2 Handgelenk, Meter je UV-Einheit).
// COLOR.r = Stoff, COLOR.g = Schnitt, COLOR.a = Nummer des Blatts, alles ganze Zahlen, COLOR.b = Abstand zum Saum (1 = 64 mm).
// figur.gdshader gilt für die Kleidung, figur_kopf.gdshader mit KOPF für alles mit Haaren, denn nur dort gibt es Lücken.
#include "material.gdshaderinc"
global uniform sampler2DArray figur_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform sampler2DArray figur_relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 haut : source_color = vec3(0.84, 0.66, 0.56);
uniform vec3 haar : source_color = vec3(0.25, 0.16, 0.11);
uniform vec3 auge : source_color = vec3(0.30, 0.42, 0.46);
uniform vec3 lippen : source_color = vec3(0.70, 0.36, 0.33);
uniform vec3 oberteil : source_color = vec3(0.77, 0.19, 0.17);
uniform vec3 akzent : source_color = vec3(0.95, 0.93, 0.88);
uniform vec3 hose : source_color = vec3(0.20, 0.29, 0.44);
uniform vec3 schuhe : source_color = vec3(0.94, 0.94, 0.92);
uniform vec3 strumpf : source_color = vec3(0.84, 0.66, 0.56);
uniform vec3 hut : source_color = vec3(0.24, 0.29, 0.39);
uniform vec3 krawatte : source_color = vec3(0.48, 0.13, 0.19);
uniform int muster = 0;         // 0 einfarbig, 1 Streifen, 2 Karo, 3 Brustring, 4 Aufdruck, 5 Punkte
uniform float schminke = 0.0;   // wie kräftig die Lippen sind
uniform float bart = 0.0;       // 0 glatt, 0.5 Stoppeln
uniform float jahre = 25.0;

varying vec4 ort;
varying float fein; // Größe eines Bildpunkts auf der Figur in Metern

void vertex() { ort = CUSTOM0; }

float innen(float d) { return clamp(0.5 - d / fein, 0.0, 1.0); }                 // d < 0 ist innen
float strich(float d, float b) { return innen(abs(d) - max(b, 0.35 * fein)) * min(1.0, b / (0.35 * fein)); } // dünne Linie, in der Ferne blasser
float ell(vec2 p, vec2 r) { return innen((length(p / r) - 1.0) * min(r.x, r.y)); }

vec3 gesicht(vec3 c, float ax, float y, float z, float x) {
	// Bartschatten
	float feld = max(max(y - (1.545 - 0.25 * max(0.0, 0.055 - ax)), 1.462 - y - 0.4 * max(0.0, 0.11 - z)), 0.055 - z);
	feld = max(feld, 0.012 - length(vec2(ax * 0.7, y - 1.503)));
	float stoppeln = 0.55 + 0.9 * (rauschen(vec2((x + z) * 1300.0, y * 1300.0)) - 0.5) * (1.0 - smoothstep(0.0006, 0.0016, fein));
	c = mix(c, c * 0.35 + haar * 0.25, smoothstep(0.006, -0.012, feld) * bart * stoppeln);
	// Lippenstift
	float t = ax / 0.0235, oben = 1.5096 + 0.0014 * smoothstep(0.0, 0.25, t) - 0.0096 * pow(t, 2.3), unten = 1.4917 + 0.0098 * t * t;
	float mund = smoothstep(0.0012, -0.0012, max(max(y - oben, unten - y), ax - 0.0235)) * step(0.10, z);
	return mix(c, lippen * clamp(dot(c, vec3(0.4)) / dot(haut, vec3(0.4)) * 1.15, 0.2, 1.2), mund * schminke);
}

// Muster auf dem Oberteil. rund = Weg um den Rumpf, hoch = Höhe am Rumpf oder Weg am Ärmel, beides in Metern
vec3 stoffmuster(vec3 c, float rund, float hoch, float x, float y, float z, bool rumpf, int schnitt) {
	vec3 zwei = mix(akzent, c, 0.25);
	if (muster == 1) {
		if (schnitt == 2) return mix(c, c * 0.62, innen(abs(fract(rund / 0.022) - 0.5) * 0.022 - 0.0026));
		return mix(c, zwei, innen(abs(fract(hoch / 0.030) - 0.5) * 0.030 - 0.0045) * (rumpf ? innen(y - 1.335) : 1.0)); // über der Brust einfarbig
	}
	if (muster == 2) {
		float a = innen(abs(fract(rund / 0.055) - 0.5) * 0.055 - 0.0085), b = innen(abs(fract(hoch / 0.055) - 0.5) * 0.055 - 0.0085);
		return c * (1.0 - 0.30 * a - 0.30 * b);
	}
	if (muster == 3 && rumpf) return mix(c, zwei, innen(abs(y - 1.225) - 0.034));
	if (muster == 4 && rumpf && z > 0.0) { // eine Sonne über Wellen
		vec2 p = vec2(x, y - 1.225);
		float sonne = innen(length(p) - 0.052) * innen(-p.y - 0.004 - 0.004 * sin(p.x * 130.0));
		float wellen = strich(p.y + 0.020 + 0.004 * sin(p.x * 130.0), 0.0035) + strich(p.y + 0.036 + 0.004 * sin(p.x * 130.0 + 1.5), 0.0035);
		return mix(c, zwei, max(sonne, min(1.0, wellen) * innen(length(p) - 0.062)));
	}
	if (muster == 5) {
		vec2 q = vec2(rund, hoch) / 0.030;
		q.x += 0.5 * mod(floor(q.y), 2.0);
		return mix(c, zwei, innen((length(fract(q) - 0.5) - 0.14) * 0.030));
	}
	return c;
}

void fragment() {
	int art = int(COLOR.r * 255.0 + 0.5), schnitt = int(COLOR.g * 255.0 + 0.5), blatt = int(COLOR.a * 255.0 + 0.5);
	float x = UV2.x, ax = abs(x), y = UV2.y, z = ort.x, lauf = ort.y, saum = COLOR.b * 0.064;
	fein = length(fwidth(VERTEX)) * 0.8 + 0.00001;
	vec2 ux = dFdx(UV), uy = dFdy(UV), neigung = vec2(0.0);
	vec3 bild = vec3(1.0), c = haut, tuch = vec3(-1.0);
	float marke = 1.0, ao = 1.0, rau = 0.9, glanz = 0.25, dicht = 1.0, faden = 1.0;
	if (blatt < 255) {
		vec4 b = textureGrad(figur_farbe, vec3(UV, float(blatt)), ux, uy);
		vec3 r = textureGrad(figur_relief, vec3(UV, float(blatt)), ux, uy).rgb;
		bild = b.rgb * 4.0; // 4 = 1 / STUFE in figurbilder.py
		marke = b.a;
		neigung = r.rg * 2.0 - 1.0;
		ao = r.b;
	}
	bool rumpf = lauf < 0.05;
	if (art == 0) { // Haut, marke = Brauen und Haaransatz
		c = haut * bild;
		if (y > 1.45 && rumpf) c = gesicht(c, ax, y, z, x);
		c = mix(c, haar * 0.7, 0.82 * smoothstep(0.0005, 0.007, saum + 0.004 * (rauschen(vec2((ax - z) * 900.0, y * 500.0)) - 0.5) * step(0.0001, saum))); // unter dem Vollbart
		c = mix(c, haar * 0.55, marke);
		rau = mix(0.50, 0.75, marke);
		glanz = 0.42;
	} else if (art == 1) { // Auge, marke = Iris
		vec2 q = (UV * 1024.0 - vec2(940.0, 655.0)) / 80.0; // Mitte und Halbmesser des Bilds aus figurbilder.py
		c = mix(bild * vec3(0.54, 0.49, 0.47), auge * bild.r * 0.95, marke);
		c *= 1.0 - 0.55 * smoothstep(-0.05, -0.55, q.y) - 0.30 * smoothstep(0.45, 0.95, abs(q.x));
		rau = 0.06;
		glanz = 0.5;
	} else if (art == 2) { // Haare, marke = Deckung
		if (!FRONT_FACING) NORMAL = -NORMAL; // die Normalen zeigen vom Kopf weg, auch auf der Rückseite einer Strähne
		if (blatt == 255) { // Frisuren ohne Bild: Strähnen vom Scheitel nach unten
			vec3 h = vec3(x, y, z) - vec3(0.0, 1.585, 0.045);
			float rund = atan(h.x, h.z), hoch = h.y / length(h), nah = 1.0 - smoothstep(0.004, 0.012, fein);
			bild = vec3((0.70 + 0.6 * rauschen(vec2(rund * 9.0, hoch * 1.3))) * (0.7 + 0.6 * mix(0.5, rauschen(vec2(rund * 90.0, hoch * 2.2 + 7.0)), nah)));
		}
		c = haar * bild * 0.82;
		dicht = marke;
		rau = 0.50;
		glanz = 0.30;
	} else if (art == 12) { // Wimpern
		c = vec3(0.012, 0.010, 0.009);
		dicht = marke;
	} else if (art == 13) { // Vollbart (schnitt 0 bis 2) und krause Haare (ab 10) in Lagen, saum = Abstand zum Rand
		vec3 h = vec3(x, y, z) - vec3(0.0, 1.575, 0.045);
		bool locken = schnitt >= 10;
		vec2 q = locken ? vec2(atan(h.x, h.z) * 0.085 * sqrt(max(0.05, 1.0 - pow(h.y / length(h), 2.0))), acos(h.y / length(h)) * 0.10) * 260.0 : vec2((ax - z) * 1500.0 + 3.0 * float(schnitt), y * 420.0);
		float lage = float(locken ? schnitt - 10 : schnitt), haarig = rauschen(q), dick = locken ? 0.04 + 0.095 * lage : 0.20 + 0.22 * lage;
		if (locken) haarig = 1.0 - abs(haarig * 0.72 + rauschen(q * 2.7 + 11.0) * 0.28 - 0.5) * 2.0; // Schlingen
		haarig = mix(haarig, 0.5, smoothstep(locken ? 0.002 : 0.0007, locken ? 0.006 : 0.0020, fein));
		dicht = clamp(0.5 + (haarig - dick - 0.5 * smoothstep(locken ? 0.010 : 0.005, 0.0, saum)) * 4.0, 0.0, 1.0);
		c = haar * (locken ? 0.35 + 0.14 * lage + 0.35 * haarig : 0.65 + 0.25 * lage + 0.45 * haarig);
		rau = 0.7;
		glanz = 0.2;
	} else if (art == 3 || art == 4) {
		c = art == 4 ? akzent : oberteil;
		float rund = rumpf ? atan(x, z - 0.03) * 0.15 : (y + z) * 0.7, hoch = rumpf ? y : 1.32 - lauf * 0.245;
		if (art == 3 && schnitt != 0 && schnitt != 3 && schnitt != 5) c = stoffmuster(c, rund, hoch, x, y, z, rumpf, schnitt);
		c *= bild;
		tuch = schnitt == 4 ? STRICK * vec3(1.0, 0.7, 0.7) : (schnitt == 0 || schnitt == 1 && art == 3 || schnitt == 7 ? JERSEY : GEWEBE);
		if (schnitt == 3 && art == 3) { tuch = DENIM; faden = 0.6; }
		if (schnitt == 5 && art == 3) { faden = 0.7; }
		if (schnitt == 0 && art == 3) { // Kapuzenpulli: gerippte Bündchen, Bauchtasche
			float bund = max(innen(y - 0.873) * step(lauf, 0.05), innen((1.865 - lauf) * 0.23)), rippe = (rumpf ? ax * 900.0 : (y + z) * 700.0), nah = 1.0 - smoothstep(0.0012, 0.0035, fein);
			c *= 1.0 - 0.16 * bund * (0.5 + 0.5 * sin(rippe) * nah);
			c = mix(c, c * 0.45, max(strich(y - 0.873, 0.0008) * step(lauf, 0.05), strich((lauf - 1.865) * 0.23, 0.0008)));
			if (z > 0.0 && rumpf) {
				float rand = max(max(max(ax - 0.125, y - 1.055), 0.895 - y), (ax - 0.125) * 0.62 + (y - 0.965) * 0.62);
				c = mix(c, c * 0.42, strich(rand, 0.0011));
				c = mix(c, c * 0.70, strich(rand + 0.006, 0.0005) * step(0.965, y));
			}
		} else if (schnitt != 4 && schnitt != 3 && schnitt != 5) c = mix(c, c * 0.5, strich(saum - 0.017, 0.0005) * 0.7 * (rumpf ? step(y, 1.25) : 1.0)); // Saumnaht
		if ((schnitt == 2 || schnitt == 3 && art == 4) && z > 0.0 && rumpf) { // Knopfleiste
			c = mix(c, c * 0.5, strich(abs(x) - 0.014, 0.0005) * 0.7);
			vec2 k = vec2(x, mod(y - 0.02, 0.085) - 0.0425);
			c = mix(c, c * 0.35, ell(k - vec2(0.0, -0.0008), vec2(0.0060)));
			c = mix(c, vec3(0.62, 0.60, 0.55) * (1.0 - 0.6 * ell(k, vec2(0.0016))), ell(k, vec2(0.0046)));
		}
		if (schnitt == 7 && z > 0.0 && rumpf) {
			c = mix(c, c * 0.5, strich(max(ax - 0.013, 1.30 - y), 0.0005) * step(1.29, y));
			vec2 k = vec2(x, mod(y - 0.02, 0.040) - 0.020);
			c = mix(c, vec3(0.62, 0.60, 0.55), ell(k, vec2(0.0042)) * step(1.31, y));
		}
	} else if (art == 5) {
		// Gewaschener Jeansstoff nur bei Blau, sonst bleiben Nähte und Taschen
		float blau = smoothstep(0.02, 0.10, hose.b - hose.r);
		float hell = dot(bild, vec3(0.3, 0.6, 0.1));
		vec3 stark = mix(vec3(pow(hell, 0.55)), mix(vec3(hell), bild, 0.45), blau);
		c = hose * (schnitt == 0 || schnitt == 3 ? stark : bild);
		tuch = schnitt == 0 || schnitt == 3 ? DENIM : GEWEBE;
		if (schnitt == 1) { // Stoffhose: Gürtel, Taschen, Saum
			c = mix(c, c * 0.45, strich(length(max(vec2(0.0), vec2(ax - 0.140, 0.0))) + 0.01 * step(z, 0.0) + abs((ax - 0.105) * 3.0 + (y - 0.975)) * 0.316, 0.0008) * step(0.870, y) * step(y, 0.975) * step(0.0, z));
			c = mix(c, vec3(0.020, 0.013, 0.010), innen(abs(saum - 0.020) - 0.015) * step(0.8, y));
			c = mix(c, vec3(0.45, 0.42, 0.36), strich(max(abs(x) - 0.018, abs(saum - 0.020) - 0.013), 0.0018) * step(0.0, z) * step(0.8, y));
			c = mix(c, c * 0.5, strich(saum - 0.022, 0.0006) * step(y, 0.8) * 0.6);
		} else if (schnitt == 2) {
			c = mix(c, c * 0.55, strich(saum - 0.022, 0.0006) * step(y, 0.8) * 0.7);
			c = mix(c, c * 0.8, innen(saum - 0.026) * step(0.9, y));
		}
	} else if (art == 6) {
		c = schuhe * bild;
		rau = schnitt == 0 ? 0.7 : 0.42;
		glanz = schnitt == 0 ? 0.3 : 0.4;
	} else if (art == 7) { c = strumpf; rau = 0.55; glanz = 0.35; }
	else if (art == 8) { c = schnitt == 0 ? vec3(0.62, 0.61, 0.58) : hose * 0.45; tuch = STRICK * vec3(1.0, 0.4, 0.4); }
	else if (art == 9) {
		c = hut * bild;
		if (schnitt == 1) { tuch = STRICK; faden = 1.4; }
		else if (schnitt == 0) { tuch = DENIM; faden = 0.7; c = mix(c, c * 0.5, strich((abs(fract(atan(x, z - 0.045) / 1.0472 + 0.5) - 0.5)) * 0.10, 0.0007) * step(1.622, y)); }
		else c = mix(c, hut * 0.30, innen(abs(y - 1.6260) - 0.0095));
	} else if (art == 10) { c = mix(krawatte, krawatte * 1.6 + 0.03, innen(abs(fract((x + y) / 0.026) - 0.5) * 0.026 - 0.0035)); rau = 0.5; glanz = 0.4; }
	else if (art == 11) { c = vec3(0.012, 0.010, 0.010); rau = 0.25; glanz = 0.5; }
	if (tuch.x >= 0.0 && fein < 0.004) { // der Faden, in der Ferne sieht man ihn nicht
		Stoff s = stoff(UV * ort.z, tuch, ux * ort.z, uy * ort.z);
		float nah = (1.0 - smoothstep(0.0012, 0.004, fein)) * faden;
		c *= mix(vec3(1.0), s.farbe, min(1.0, nah));
		neigung += s.relief.xy * nah;
	}
	if (dot(TANGENT, TANGENT) > 0.5 && dot(BINORMAL, BINORMAL) > 0.5) // auf Dreiecken ohne Fläche im Bild sind beide unbrauchbar
		NORMAL = normalize(NORMAL + TANGENT * neigung.x + BINORMAL * neigung.y);
	NORMAL = normalize(NORMAL + VIEW * max(0.0, (art == 2 ? 0.35 : 0.08) - dot(NORMAL, VIEW))); // wegschauende Flächen spiegelten sonst den ganzen Himmel
	ALBEDO = c * 0.88;
	ROUGHNESS = rau;
	SPECULAR = glanz;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	SSS_STRENGTH = art == 0 || art == 7 ? 0.22 : 0.0;
#ifdef KOPF
	float stufe = max(0.0, log2(max(length(ux), length(uy)) * 1024.0));
	ALPHA = clamp(dicht * (1.0 + stufe * 0.12), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * 1024.0;
#endif
}
