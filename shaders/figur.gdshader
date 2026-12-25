// Haut, Haare und Kleidung der Figuren, gemalt in den Koordinaten eines mittleren Körpers (siehe figuren.py):
// UV = (x, y) und UV2.x = z in Metern, UV2.y = Lauf am Arm (0 Schulter, 1 Ellbogen, 2 Handgelenk).
// COLOR.r = Stoff, COLOR.g = Schnitt, beides als ganze Zahl, COLOR.b = Abstand zum Saum (1 = 64 mm).
shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "toon.gdshaderinc"
uniform vec3 haut : source_color = vec3(0.93, 0.74, 0.61);
uniform vec3 haar : source_color = vec3(0.25, 0.16, 0.11);
uniform vec3 auge : source_color = vec3(0.30, 0.42, 0.46);
uniform vec3 lippen : source_color = vec3(0.80, 0.45, 0.40);
uniform vec3 oberteil : source_color = vec3(0.77, 0.19, 0.17);
uniform vec3 akzent : source_color = vec3(0.95, 0.93, 0.88);
uniform vec3 hose : source_color = vec3(0.20, 0.29, 0.44);
uniform vec3 schuhe : source_color = vec3(0.94, 0.94, 0.92);
uniform vec3 strumpf : source_color = vec3(0.93, 0.74, 0.61);
uniform vec3 hut : source_color = vec3(0.24, 0.29, 0.39);
uniform vec3 krawatte : source_color = vec3(0.48, 0.13, 0.19);
uniform int muster = 0;         // 0 einfarbig, 1 Streifen, 2 Karo, 3 Brustring, 4 Aufdruck, 5 Punkte
uniform float schminke = 0.25;  // wie kräftig die Lippen sind
uniform float bart = 0.0;       // 0 glatt, 0.5 Stoppeln, 1 Vollbart
uniform float jahre = 25.0;

varying float fein; // Größe eines Bildpunkts auf der Figur in Metern

float innen(float d) { return clamp(0.5 - d / fein, 0.0, 1.0); }                 // d < 0 ist innen
float strich(float d, float b) { return innen(abs(d) - max(b, 0.35 * fein)) * min(1.0, b / (0.35 * fein)); } // dünne Linie, in der Ferne blasser
float ell(vec2 p, vec2 r) { return innen((length(p / r) - 1.0) * min(r.x, r.y)); }
float weich(vec2 p, vec2 r) { return exp(-dot(p / r, p / r)); }
float strecke(vec2 p, vec2 a, vec2 b) { vec2 q = b - a; return length(p - a - q * clamp(dot(p - a, q) / dot(q, q), 0.0, 1.0)); }

vec3 gesicht(vec3 c, float ax, float y, float z, float x) {
	vec3 rot = haut * vec3(0.90, 0.58, 0.52), dunkel = mix(haut * 0.30, vec3(0.05, 0.03, 0.03), 0.5);
	float alt = clamp((jahre - 35.0) / 40.0, 0.0, 1.0);
	c = mix(c, rot, 0.45 * weich(vec2(ax - 0.041, y - 1.539), vec2(0.015, 0.011)) + 0.35 * weich(vec2(ax, y - 1.536), vec2(0.011, 0.008)) * step(0.13, z));
	c = mix(c, rot, 0.5 * step(0.066, ax) * step(z, 0.075));
	// Bart
	float feld = max(max(y - (1.545 - 0.25 * max(0.0, 0.055 - ax)), 1.462 - y - 0.4 * max(0.0, 0.11 - z)), 0.055 - z);
	feld = max(feld, 0.012 - length(vec2(ax * 0.7, y - 1.503)));
	c = mix(c, mix(haut * vec3(0.72, 0.74, 0.78), haar, smoothstep(0.5, 0.9, bart)), smoothstep(0.004, -0.008, feld) * min(1.0, bart * 1.6) * (bart > 0.75 ? 1.0 : 0.6));
	if (z > 0.09) {
		float t = ax / 0.0235, mitte = 1.5032 - 1.7 * t * t * 0.001;
		float oben = 1.5096 + 0.0014 * smoothstep(0.0, 0.25, t) - 0.0096 * pow(t, 2.3), unten = 1.4917 + 0.0098 * t * t;
		float mund = innen(max(max(y - oben, unten - y), ax - 0.0235));
		c = mix(c, mix(c * vec3(0.90, 0.66, 0.62), lippen, schminke), mund);
		c = mix(c, c * 1.12, weich(vec2(ax, y - 1.4965), vec2(0.010, 0.0022)) * mund);
		c = mix(c, dunkel, strich(y - mitte, 0.00055) * innen(ax - 0.0245) * 0.9);
		c = mix(c, c * 0.80, weich(vec2(ax, y - 1.4885), vec2(0.011, 0.0022)) * 0.7);
		// Nasenlöcher
		c = mix(c, dunkel, ell(vec2(ax - 0.0072, y - 1.5285), vec2(0.0036, 0.0016)) * 0.8 * step(0.13, z));
		// Lider: kräftiger Strich oben, zarter unten, darüber eine Falte
		float a = ax - 0.0303, oberlid = 1.5722 - 38.0 * a * a, unterlid = 1.5622 + 20.0 * a * a;
		float weit = innen(abs(a - 0.0008) - 0.0148);
		c = mix(c, dunkel, innen(max(oberlid - 0.0010 - y, y - oberlid - 0.0011 - 0.05 * max(0.0, a))) * weit);
		c = mix(c, dunkel, strich(y - unterlid + 0.0006, 0.0003) * weit * 0.55);
		c = mix(c, haut * 0.62, strich(y - oberlid - 0.0046 - 0.03 * a, 0.0004) * innen(abs(a) - 0.0125) * 0.8);
		// Brauen
		float b = (ax - 0.0125) / 0.0375, braue = 1.5832 + 0.0145 * b - 0.0125 * b * b;
		float dick = 0.0029 * (1.0 - 0.72 * b) * smoothstep(-0.05, 0.12, b);
		c = mix(c, mix(haar * 0.75, haut * 0.45, 0.25), innen(abs(y - braue) - dick) * innen(abs(b - 0.5) * 0.0375 - 0.0188));
		// Falten mit den Jahren
		float falte = strich(y - 1.6050 - 0.6 * a * a, 0.0004) + strich(y - 1.6130 - 0.8 * a * a, 0.0004) + strich(y - 1.6205 - 1.0 * a * a, 0.0004);
		falte *= innen(ax - 0.034 - 0.004 * sin(y * 900.0));
		falte += strich(strecke(vec2(ax, y), vec2(0.0195, 1.5290), vec2(0.0300, 1.5080)), 0.0005) * 1.2;
		falte += strich(strecke(vec2(ax, y), vec2(0.0500, 1.5680), vec2(0.0580, 1.5720)), 0.0004) + strich(strecke(vec2(ax, y), vec2(0.0500, 1.5640), vec2(0.0590, 1.5620)), 0.0004);
		falte += strich(y - unterlid + 0.0055, 0.0004) * innen(abs(a) - 0.0105);
		c = mix(c, haut * 0.55, clamp(falte, 0.0, 1.0) * alt * 0.8);
	}
	return c;
}

// Haare: Strähnen vom Scheitel nach unten und ein Glanzband rund um den Kopf
vec3 frisur(vec3 p) {
	vec3 h = p - vec3(0.0, 1.585, 0.045);
	float rund = atan(h.x, h.z), hoch = h.y / length(h), nah = 1.0 - smoothstep(0.004, 0.012, fein);
	float grob = rauschen(vec2(rund * 7.0, hoch * 1.3)), zart = rauschen(vec2(rund * 34.0, hoch * 2.2 + 7.0));
	vec3 c = haar * (0.80 + 0.40 * grob);
	float glanz = (1.0 - smoothstep(0.03, 0.13, abs(hoch - 0.66 - (grob - 0.5) * 0.30))) * smoothstep(0.42, 0.55, zart + 0.25 * (grob - 0.5));
	c = mix(c, haar * 1.45 + vec3(0.035), glanz * 0.55 * nah);
	return c * (1.0 - 0.32 * smoothstep(0.66, 0.76, zart) * nah);
}

// Muster auf dem Oberteil. rund = Weg um den Rumpf, hoch = Höhe am Rumpf oder Weg am Ärmel, beides in Metern
vec3 stoffmuster(vec3 c, float rund, float hoch, float x, float y, float z, bool rumpf, int schnitt) {
	vec3 zwei = mix(akzent, c, 0.25);
	if (muster == 1) {
		if (schnitt == 2) return mix(c, c * 0.62, innen(abs(fract(rund / 0.022) - 0.5) * 0.022 - 0.0026));
		return mix(c, zwei, innen(abs(fract(hoch / 0.056) - 0.5) * 0.056 - 0.013));
	}
	if (muster == 2) {
		float a = innen(abs(fract(rund / 0.055) - 0.5) * 0.055 - 0.0085), b = innen(abs(fract(hoch / 0.055) - 0.5) * 0.055 - 0.0085);
		return c * (1.0 - 0.30 * a - 0.30 * b);
	}
	if (muster == 3 && rumpf) {
		c = mix(c, zwei, innen(abs(y - 1.225) - 0.034));
		return mix(c, zwei, strich(abs(y - 1.225) - 0.050, 0.004));
	}
	if (muster == 4 && rumpf && z > 0.0) { // eine Sonne über Wellen
		vec2 p = vec2(x, y - 1.225);
		float sonne = innen(length(p) - 0.052) * innen(-p.y - 0.004 - 0.004 * sin(p.x * 130.0));
		float wellen = strich(p.y + 0.020 + 0.004 * sin(p.x * 130.0), 0.0035) + strich(p.y + 0.036 + 0.004 * sin(p.x * 130.0 + 1.5), 0.0035);
		return mix(c, zwei, max(sonne, min(1.0, wellen) * innen(length(p) - 0.062)));
	}
	if (muster == 5) {
		vec2 q = vec2(rund, hoch) / 0.042;
		q.x += 0.5 * mod(floor(q.y), 2.0);
		return mix(c, zwei, innen((length(fract(q) - 0.5) - 0.17) * 0.042));
	}
	return c;
}

// Höhe der Falten in Metern, nur dort, wo Stoff sich staut: Ellbogen, Bündchen, Kniekehle, Schritt, Knöchel
float falten(int stoff, float x, float ax, float y, float z, float lauf) {
	if (stoff == 3 || stoff == 4) {
		float quer = (y + z) * 9.0;
		float n = rauschen(vec2(lauf * 11.0 + 0.9 * sin(quer), quer * 0.7 + (x > 0.0 ? 5.0 : 0.0)));
		float wo = exp(-pow((lauf - 1.0) / 0.22, 2.0)) + 0.8 * exp(-pow((lauf - 1.72) / 0.14, 2.0));
		float saum = rauschen(vec2(x * 16.0, y * 22.0 + 3.0 * ax + (z > 0.0 ? 0.0 : 9.0))) * exp(-pow((y - 0.935) / 0.035, 2.0)) * step(lauf, 0.02);
		return 0.011 * n * wo * step(0.05, lauf) + 0.008 * saum;
	}
	float n = rauschen(vec2(y * 24.0 + 10.0 * abs(z) + 2.0 * sin(x * 40.0), ax * 14.0 + (x > 0.0 ? 5.0 : 0.0)));
	float wo = exp(-pow((y - 0.47) / 0.075, 2.0)) * (z < 0.03 ? 1.0 : 0.6) + 0.9 * exp(-pow((y - 0.12) / 0.05, 2.0)) + 0.7 * exp(-pow((y - 0.83) / 0.05, 2.0)) * smoothstep(0.12, 0.05, ax);
	return 0.010 * n * wo;
}

void fragment() {
	int stoff = int(COLOR.r * 255.0 + 0.5), schnitt = int(COLOR.g * 255.0 + 0.5);
	float x = UV.x, ax = abs(UV.x), y = UV.y, z = UV2.x, lauf = UV2.y, saum = COLOR.b * 0.064;
	fein = length(fwidth(VERTEX)) * 0.8 + 0.00001;
	vec3 c = haut;
	if (stoff == 0) {
		if (y > 1.45 && lauf < 0.1) c = gesicht(c, ax, y, z, x);
		if (lauf > 1.95) c = mix(c, haut * vec3(0.95, 0.72, 0.66), 0.25);
	} else if (stoff == 1) { // Auge, UV auf den Augapfel bezogen
		vec2 p = UV + vec2(0.0, 0.03);
		float r = length(p), f = fwidth(r);
		c = vec3(0.94, 0.93, 0.91);
		c = mix(c, c * 0.62, smoothstep(0.05, 0.40, p.y));
		c = mix(c, auge * 0.35, 1.0 - smoothstep(0.50 - f, 0.50 + f, r));
		c = mix(c, mix(auge, auge * 1.5, smoothstep(0.1, -0.35, p.y)), 1.0 - smoothstep(0.42 - f, 0.42 + f, r));
		c = mix(c, vec3(0.02), 1.0 - smoothstep(0.22 - f, 0.22 + f, r));
		c = mix(c, vec3(1.0), 1.0 - smoothstep(0.09 - f, 0.09 + f, length(p - vec2(0.14, 0.17))));
	} else if (stoff == 2) {
		c = frisur(vec3(x, y, z));
		if (!FRONT_FACING) NORMAL = -NORMAL; // die Normalen zeigen vom Kopf weg, auch auf der Rückseite einer Strähne
	} else if (stoff == 3 || stoff == 4) {
		c = stoff == 4 ? akzent : oberteil;
		bool rumpf = lauf < 0.05;
		float rund = rumpf ? atan(x, z - 0.03) * 0.15 : (y + z) * 0.7, hoch = rumpf ? y : 1.32 - lauf * 0.245;
		if (stoff == 3 && schnitt != 0 && schnitt != 3 && schnitt != 5) c = stoffmuster(c, rund, hoch, x, y, z, rumpf, schnitt);
		vec3 tief = c * 0.45;
		if (schnitt == 0 && stoff == 3) { // Kapuzenpulli: Bündchen, Bauchtasche, Nähte
			float bund = max(innen(y - 0.873) * step(lauf, 0.05), innen((1.865 - lauf) * 0.23));
			c = mix(c, c * (0.80 + 0.08 * sin(rumpf ? ax * 900.0 : (y + z) * 700.0)), bund);
			c = mix(c, tief, max(strich(y - 0.873, 0.0011) * step(lauf, 0.05), strich((lauf - 1.865) * 0.23, 0.0011)));
			if (z > 0.0 && rumpf) {
				float rand = max(max(ax - 0.125, y - 1.055), 0.895 - y);
				rand = max(rand, (ax - 0.125) * 0.62 + (y - 0.965) * 0.62);
				c = mix(c, tief, strich(rand, 0.0012));
				c = mix(c, c * 0.72, strich(rand + 0.006, 0.0005) * step(0.965, y));
			}
		} else if (schnitt == 4) { // Strick: gerippte Bündchen, feine Maschen
			float bund = innen(saum - 0.035);
			c *= 1.0 - (0.10 + 0.14 * bund) * smoothstep(0.2, 0.9, sin((rumpf ? rund : (y + z) * 0.7) * 620.0)) * (1.0 - smoothstep(0.0012, 0.0030, fein));
			c = mix(c, tief, strich(saum - 0.035, 0.0009) * 0.8);
		} else {
			c = mix(c, tief, strich(saum - (schnitt == 5 ? 0.007 : 0.017), 0.0007) * 0.75); // Saumnaht
		}
		if ((schnitt == 2 || schnitt == 3 && stoff == 4) && z > 0.0 && rumpf) { // Knopfleiste
			c = mix(c, tief, strich(abs(x) - 0.014, 0.0007) * 0.8);
			c = mix(c, tief, ell(vec2(x, mod(y - 0.02, 0.085) - 0.0425), vec2(0.0052)));
			c = mix(c, vec3(0.92, 0.90, 0.86), ell(vec2(x, mod(y - 0.02, 0.085) - 0.0425), vec2(0.0040)));
		}
		if (schnitt == 7 && z > 0.0 && rumpf) {
			c = mix(c, tief, strich(max(ax - 0.013, 1.30 - y), 0.0007) * step(1.29, y));
			c = mix(c, vec3(0.92, 0.90, 0.86), ell(vec2(x, mod(y - 0.02, 0.040) - 0.020), vec2(0.0040)) * step(1.31, y));
		}
		if (schnitt == 3 && stoff == 3 && z > 0.0 && rumpf) { // Jacke: Brust- und Seitentaschen
			float tasche = max(abs(ax - 0.100) - 0.036, abs(y - 1.215) - 0.045);
			c = mix(c, tief, max(strich(tasche, 0.0010), strich(y - 1.236, 0.0008) * innen(tasche)));
			c = mix(c, tief, strich(strecke(vec2(ax, y), vec2(0.105, 1.015), vec2(0.130, 0.905)), 0.0016));
		}
	} else if (stoff == 5) {
		c = hose;
		vec3 naht = hose * 0.52, garn = mix(hose, vec3(0.80, 0.56, 0.30), 0.55);
		if (schnitt == 0 || schnitt == 3) { // Jeans, lang oder kurz
			float seite = z - 0.012;
			c = mix(c, hose * 1.22, 0.7 * weich(vec2(ax - 0.125, y - 0.62), vec2(0.035, 0.16)) * step(0.05, z));
			c = mix(c, naht, strich(seite * step(0.10, ax) + step(ax, 0.10), 0.0011));
			if (z > 0.0) {
				c = mix(c, garn, strich(strecke(vec2(ax, y), vec2(0.058, 0.955), vec2(0.088, 0.918)), 0.0010) + strich(strecke(vec2(ax, y), vec2(0.088, 0.918), vec2(0.150, 0.905)), 0.0010));
				c = mix(c, naht, strich(x, 0.0010) * step(0.85, y));
				c = mix(c, garn, strich(length(vec2(x + 0.0, y - 0.905) * vec2(1.0, 0.5)) - 0.026, 0.0008) * step(0.0, x) * step(y, 0.93));
			} else {
				float tasche = max(abs(ax - 0.078) - 0.045, max(y - 0.930, 0.845 - y + abs(ax - 0.078) * 0.30));
				c = mix(c, garn, strich(tasche, 0.0010));
				c = mix(c, naht, strich(x, 0.0010) * step(0.80, y));
			}
			c = mix(c, garn, strich(y - 0.948, 0.0009));
			c = mix(c, garn * 0.8, strich(saum - 0.018, 0.0009) * step(y, 0.8));
		} else if (schnitt == 1) { // Stoffhose: Bügelfalte, schräge Taschen, Bund
			c = mix(c, hose * 1.25, strich(ax - 0.103 - 0.085 * (0.88 - y) * 0.75, 0.0011) * step(0.02, z) * step(y, 0.86) * 0.8);
			c = mix(c, naht, strich(strecke(vec2(ax, y), vec2(0.105, 0.975), vec2(0.140, 0.870)), 0.0011) * step(0.0, z));
			c = mix(c, naht, strich(x, 0.0010) * step(0.83, y));
			c = mix(c, vec3(0.13, 0.09, 0.07), innen(abs(saum - 0.020) - 0.014) * step(0.8, y));
			c = mix(c, vec3(0.75, 0.68, 0.50), strich(max(abs(x) - 0.018, abs(saum - 0.020) - 0.013), 0.0020) * step(0.0, z) * step(0.8, y));
			c = mix(c, naht, strich(saum - 0.022, 0.0008) * step(y, 0.8) * 0.7);
		} else { // Rock
			c = mix(c, naht, strich(saum - 0.022, 0.0008) * step(y, 0.8) * 0.8);
			c = mix(c, hose * 0.78, innen(saum - 0.026) * step(0.9, y));
		}
	} else if (stoff == 6) {
		c = schuhe;
		vec2 p = vec2(ax - 0.183, z);
		if (schnitt == 0) { // Turnschuh
			c = mix(schuhe, vec3(0.93, 0.92, 0.88), 0.85) * (1.0 - innen(y - 0.018) * 0.12);
			c = mix(schuhe, c, innen(y - 0.018));
			c = mix(c, schuhe * 0.45, strich(y - 0.018, 0.0010));
			if (y > 0.035 && abs(p.x) < 0.028 && z > 0.055 && z < 0.135) c = mix(c, schuhe * 0.55, innen(abs(fract(z / 0.016) - 0.5) * 0.016 - 0.0028) * innen(abs(p.x) - 0.022));
			c = mix(c, schuhe * 0.55, strich(length(vec2(p.x * 0.8, z - 0.115)) - 0.040, 0.0010) * step(0.135, z) * step(0.018, y));
		} else { // Leder: dunkle Sohle, vorn eine Kappe
			float sohle = schnitt == 3 ? -0.002 : 0.010;
			c = mix(c, vec3(0.07, 0.05, 0.045), innen(y - sohle));
			c = mix(c, schuhe * 0.45, strich(y - sohle, 0.0009));
			if (schnitt == 1) {
				c = mix(c, schuhe * 0.45, strich(length(vec2(p.x * 0.7, z - 0.105)) - 0.050, 0.0010) * step(0.135, z));
				if (y > 0.045 && abs(p.x) < 0.020 && z > 0.070 && z < 0.120) c = mix(c, schuhe * 0.40, innen(abs(fract(z / 0.015) - 0.5) * 0.015 - 0.0022));
			}
			c = mix(c, schuhe * 0.5, strich(saum - 0.005, 0.0007) * step(0.03, y));
		}
	} else if (stoff == 7) c = strumpf;
	else if (stoff == 8) c = (schnitt == 0 ? vec3(0.86, 0.85, 0.82) : hose * 0.55) * (1.0 - 0.10 * smoothstep(0.3, 0.9, sin((x + z) * 900.0)) * (1.0 - smoothstep(0.0012, 0.0030, fein)));
	else if (stoff == 9) {
		float rund = atan(x, z - 0.045);
		c = hut;
		if (schnitt == 1) c *= 1.0 - 0.28 * smoothstep(0.1, 0.9, sin(rund * 58.0)) * (1.0 - smoothstep(0.0020, 0.0045, fein));
		else if (schnitt == 0) c = mix(c, hut * 0.5, strich((abs(fract(rund / 1.0472 + 0.5) - 0.5)) * 0.10, 0.0009) * step(1.622, y));
		else c = mix(c, hut * 0.35, innen(abs(y - 1.6260) - 0.0095));
	} else if (stoff == 10) c = mix(krawatte, krawatte * 1.6 + 0.05, innen(abs(fract((x + y) / 0.026) - 0.5) * 0.026 - 0.0035));
	else if (stoff == 11) c = vec3(0.045, 0.035, 0.035);
	if (stoff >= 3 && stoff <= 5 && fein < 0.008 && (stoff == 5 ? schnitt < 2 || schnitt == 3 : true)) {
		float h = falten(stoff, x, ax, y, z, lauf) * (1.0 - smoothstep(0.004, 0.008, fein));
		vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX), a = cross(dy, NORMAL), b = cross(NORMAL, dx);
		float det = dot(dx, a);
		NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(h) * a + dFdy(h) * b));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
