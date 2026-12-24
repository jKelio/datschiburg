// Hausfassaden: Fenster, Läden, Gesimse und Türen entstehen aus Wandlänge, Höhe und den Angaben zum Haus.
// UV = Meter auf der Wand ab dem Boden des Erdgeschosses, UV2 = (Wandlänge, Traufhöhe)
// COLOR.rgb = Putzfarbe, COLOR.a = 16 × Fassadentyp + 8 × Fenstergröße (8 = üblich)
// Fassadentyp: 0 leer, 1 Wohnhaus, 2 Ladenzeile, 3 Nachkriegsbau, 4 Arkaden, 5 Kirche, 6 Fuggerei (Klappläden nur unten)
// CUSTOM0 = Oberkante der Wand (links, Höhe, First, Höhe), damit auch Giebel Fenster bekommen
// CUSTOM1 = (rechts, Höhe, Zufallswert des Hauses, Fensterachsen + 64 × Geschosse + 512 × Klappläden)
// CUSTOM2 = Putz im Erdgeschoss, .a = Schalter: 1 Quader, 2 Putzstreifen, 4 Verdachung, 8 dunkle Fenster, 16 Tor,
//           32 Rundbögen im Erdgeschoss, 64 Rundbogenfenster darüber, 128 Lisenen statt Fenster
// CUSTOM3 = Rahmung der Fenster im Putz, .a = 0: keine
// Das alles schreibt lod2_import.gd, die Angaben zu bekannten Häusern stehen in daten/fassaden.json.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
global uniform vec3 sonne; // Richtung zur Sonne
const float GESCHOSS = 3.25;
const float LAIBUNG = 0.20; // so tief sitzt das Glas in der Wand
const vec3 TUSCHE = vec3(0.020, 0.015, 0.022);
varying flat int typ;
varying flat int achsen;
varying flat int geschosse; // 0 = unbekannt
varying flat int laeden;    // 0 = keine Klappläden
varying flat int schalter;
varying flat float haus; // Zufallswert je Haus
varying flat float groesse; // der Fenster, 1 = üblich
varying flat vec4 kante; // Oberkante: links, Höhe, First, Höhe
varying flat vec2 kante_rechts;
varying flat vec3 putz_unten; // im Erdgeschoss
varying flat vec4 rahmung;

void vertex() {
	int art = int(COLOR.a * 255.0 + 0.5);
	typ = art >> 4;
	groesse = float(art & 15) / 8.0;
	kante = CUSTOM0;
	kante_rechts = CUSTOM1.xy;
	haus = CUSTOM1.z;
	int angaben = int(CUSTOM1.w + 0.5);
	achsen = angaben & 63;
	geschosse = angaben >> 6 & 7;
	laeden = angaben >> 9;
	schalter = int(CUSTOM2.a * 255.0 + 0.5);
	putz_unten = CUSTOM2.rgb;
	rahmung = CUSTOM3;
}

bool ist(int s) { return (schalter & s) != 0; }

float kasten(vec2 p, vec2 halb, float fw) {
	vec2 d = abs(p) - halb;
	return 1.0 - smoothstep(-fw, fw, max(d.x, d.y));
}
float bogenabstand(vec2 p, float b, float unten, float oben) {
	return p.y > oben - b ? length(vec2(p.x, p.y - (oben - b))) - b : max(abs(p.x) - b, unten - p.y);
}
float bogenfeld(vec2 p, float b, float unten, float oben, float fw) { return 1.0 - smoothstep(-fw, fw, bogenabstand(p, b, unten, oben)); }
float strich(float d, float fw) { return (1.0 - smoothstep(0.008, 0.012 + fw * 1.3, abs(d))) * (1.0 - smoothstep(0.05, 0.16, fw)); }

// Wie hoch reicht die Wand an der Stelle u? Zwischen Rand und First verläuft sie gerade.
float oberkante(float u, vec4 k, vec2 r) {
	return u < k.z ? mix(k.y, k.w, clamp((u - k.x) / max(k.z - k.x, 0.01), 0.0, 1.0)) : mix(k.w, r.y, clamp((u - k.z) / max(r.x - k.z, 0.01), 0.0, 1.0));
}

// Blick durch eine rechteckige Öffnung: seitlich sieht man die Laibung, dahinter Rahmen und Glas.
// sicht und licht geben an, wie weit Blick und Sonnenstrahl je Meter Tiefe zur Seite und nach oben wandern.
vec3 oeffnung(vec2 p, vec2 h, float tief, vec2 sicht, vec3 licht, vec3 wand, vec3 rahmen, vec3 glas, vec2 teilung, float fw) {
	vec2 q = p - sicht * tief;
	vec2 d = abs(q) - h;
	if (max(d.x, d.y) > 0.0) return wand * (d.y > d.x ? (q.y > 0.0 ? 0.42 : 0.92) : 0.66);
	vec3 c = glas;
	float leiste = min(h.x - abs(q.x), h.y - abs(q.y)) - 0.065;
	if (teilung.x > 0.0) leiste = min(leiste, abs(abs(q.x) - (teilung.x > 1.5 ? h.x / 3.0 : 0.0)) - 0.035);
	if (teilung.y > 0.0) leiste = min(leiste, abs(q.y - h.y * 0.34) - 0.035);
	c = mix(c, rahmen, 1.0 - smoothstep(-fw, fw, leiste));
	vec2 s = abs(q + licht.xy * tief) - h;
	return c * (1.0 - 0.42 * licht.z * smoothstep(-0.02, 0.02, max(s.x, s.y)));
}

// Dasselbe für ein Rundbogenfenster, p.y ab dem gleichen Nullpunkt wie unten und oben
vec3 bogenoeffnung(vec2 p, float b, float unten, float oben, float tief, vec2 sicht, vec3 licht, vec3 wand, vec3 rahmen, vec3 glas, float fw) {
	vec2 q = p - sicht * tief;
	float d = bogenabstand(q, b, unten, oben);
	if (d > 0.0) return wand * (q.y > oben - b ? 0.50 : (q.y < unten ? 0.92 : 0.66));
	float leiste = min(-d - 0.07, min(abs(q.x) - 0.035, abs(q.y - oben + b) - 0.045));
	vec3 c = mix(glas, rahmen, 1.0 - smoothstep(-fw, fw, leiste));
	return c * (1.0 - 0.42 * licht.z * smoothstep(-0.02, 0.02, bogenabstand(q + licht.xy * tief, b, unten, oben)));
}

// Auslage im Schaufenster: angezogene Puppe, Tisch mit Waren oder freier Platz.
// p = Meter ab dem Podest. Ergebnis: Farbe mal Deckung, dazu die Deckung.
vec4 auslage(vec2 p, float art, vec3 stoff, vec3 zweit, float fw) {
	float x = abs(p.x);
	vec4 c = vec4(0.0);
	if (art < 0.42) {
		float rock = max(x - mix(0.20, 0.13, clamp((p.y - 0.50) / 0.35, 0.0, 1.0)), abs(p.y - 0.68) - 0.19);
		float rumpf = max(x - mix(0.13, 0.20, smoothstep(0.90, 1.30, p.y)), abs(p.y - 1.11) - 0.26);
		float kopf = length((p - vec2(0.0, 1.53)) * vec2(1.3, 1.0)) - 0.12;
		c = mix(c, vec4(0.16, 0.15, 0.14, 1.0), kasten(vec2(x - 0.065, p.y - 0.30), vec2(0.04, 0.30), fw));
		c = mix(c, vec4(zweit, 1.0), 1.0 - smoothstep(-fw, fw, rock));
		c = mix(c, vec4(stoff, 1.0), 1.0 - smoothstep(-fw, fw, rumpf));
		c = mix(c, vec4(0.42, 0.39, 0.35, 1.0), 1.0 - smoothstep(-fw, fw, kopf));
	} else if (art < 0.80) {
		float n = floor((p.x + 0.36) / 0.24);
		float hoch = 0.05 + 0.13 * zufall(vec2(n, floor(art * 977.0)));
		c = mix(c, vec4(0.13, 0.09, 0.06, 1.0), max(kasten(p - vec2(0.0, 0.60), vec2(0.40, 0.03), fw), kasten(vec2(x - 0.34, p.y - 0.30), vec2(0.025, 0.30), fw)));
		c = mix(c, vec4(mod(n, 2.0) < 0.5 ? stoff : zweit, 1.0), kasten(vec2(p.x + 0.36 - (n + 0.5) * 0.24, p.y - 0.63 - hoch), vec2(0.085, hoch), fw) * step(x, 0.36));
	}
	return c;
}

void fragment() {
	float L = UV2.x, H = UV2.y, u = UV.x, v = UV.y;
	vec2 fwv = fwidth(UV);
	float fw = clamp(max(fwv.x, fwv.y) * 0.6, 0.004, 0.6);
	float nah = 1.0 - smoothstep(0.02, 0.09, fw);
	bool laden = typ == 2 || typ == 4;
	// Geschosse: gezählt, wenn die Zahl zur amtlichen Höhe passt, sonst geschätzt. Dieselbe Rechnung steht in lod2_import.gd.
	bool gross = ist(64) || groesse > 1.05; // öffentliche Bauten mit hohen Räumen
	float eg = laden ? 4.3 : 3.5;
	float etagen = floor((H - eg - 0.35) / GESCHOSS + 0.42);
	float hoch = (H - 0.35) / (float(geschosse) + (laden ? 0.30 : 0.10));
	if (geschosse > 1 && hoch > 2.4 && hoch < (gross ? 8.5 : 5.0)) {
		etagen = float(geschosse) - 1.0;
		eg = laden ? clamp(hoch * 1.3, 4.05, 5.2) : clamp(hoch * 1.1, 2.9, gross ? 7.0 : 4.6);
	} else if (gross && H > 9.0) {
		etagen = floor(H / 6.2 - 0.6);
		eg = (H - 0.35) / (etagen + 1.0);
	}
	float gesch = etagen > 0.5 ? (H - eg - 0.35) / etagen : GESCHOSS;

	vec3 putz = srgb(typ > 0 && typ != 5 && v < eg - 0.10 ? putz_unten : COLOR.rgb);
	// Putz: große Wolken, feine Körnung, dunkler Streifen durch Spritzwasser
	putz *= 0.93 + 0.10 * rauschen(UV * vec2(0.33, 0.21) + haus * 90.0) + 0.05 * nah * (rauschen(UV * 7.0) - 0.5);
	putz *= 1.0 - 0.10 * rauschen(vec2(u * 1.7 + haus * 50.0, v * 0.12)) * smoothstep(0.35, 0.8, rauschen(vec2(u * 0.4, 3.0 + haus * 9.0)));
	vec3 c = putz;
	if (ist(128) && typ > 0) {
		// Lisenen: helle Felder zwischen tiefen Streifen, oben ein Fries
		float feld = L / max(floor(L / 2.3 + 0.5), 1.0);
		float rand = (0.5 - abs(fract(u / feld) - 0.5)) * feld;
		float oben = v - oberkante(u, kante, kante_rechts);
		float mitte = step(0.6, v) * (1.0 - smoothstep(-fw, fw, oben + 2.3));
		c = mix(c, putz * 0.55, (1.0 - smoothstep(-fw, fw, rand - 0.17)) * mitte);
		c = mix(c, TUSCHE, strich(rand - 0.17, fw) * mitte * 0.5);
		c = mix(c, mix(putz, srgb(vec3(0.45, 0.55, 0.50)), 0.65), kasten(vec2(0.0, oben + 1.1), vec2(1.0, 0.55), fw));
		c = mix(c, c * 0.6, kasten(vec2(0.0, oben + 1.72), vec2(1.0, 0.05), fw) + kasten(vec2(0.0, oben + 0.50), vec2(1.0, 0.05), fw));
	} else if (typ > 0) {
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 entlang = normalize(cross(vec3(0.0, 1.0, 0.0), nw));
		vec3 blick = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 sicht = vec2(dot(blick, entlang), blick.y) / max(dot(blick, nw), 0.14);
		float sn = dot(sonne, nw);
		vec3 licht = vec3(vec2(dot(sonne, entlang), sonne.y) / max(sn, 0.10), smoothstep(0.0, 0.12, sn));

		vec3 hell = rahmung.a > 0.5 ? srgb(rahmung.rgb) * 0.95 : mix(putz, vec3(0.90, 0.87, 0.80), 0.72);
		vec3 dunkel = putz * 0.70;
		vec3 glas = fensterglas(blick, nw);

		// Sockel
		c = mix(c, putz * vec3(0.66, 0.65, 0.66), 1.0 - smoothstep(-fw, fw, v - 0.55));
		c = mix(c, c * 0.88, (1.0 - smoothstep(0.55, 1.3, v)) * step(0.55, v));
		// Ecken mit Quadern oder Putzstreifen
		if ((ist(1) || ist(2)) && v > 0.55 && L > 5.0) {
			float rand = min(u, L - u);
			float breit = ist(2) ? 0.55 : (mod(floor(v / 0.5), 2.0) < 0.5 ? 0.75 : 0.45);
			c = mix(c, hell, 1.0 - smoothstep(-fw, fw, rand - breit));
			c = mix(c, c * 0.72, strich(rand - breit, fw) * 0.6);
			if (ist(1)) c = mix(c, c * 0.80, kasten(vec2(rand - breit * 0.5, (fract(v / 0.5) - 0.5) * 0.5 - 0.235), vec2(breit * 0.5, 0.018), fw) * nah);
		}
		if (v > eg - 0.22 && typ != 5) {
			// Gesims über dem Erdgeschoss mit Schattenkante
			c = mix(c, hell, kasten(vec2(0.0, v - eg + 0.02), vec2(1.0, 0.13), fw));
			c = mix(c, c * 0.62, kasten(vec2(0.0, v - eg + 0.18), vec2(1.0, 0.035), fw));
			float n = float(achsen);
			if (v > eg && n >= 1.0) {
				float pitch = L / n;
				float sp = clamp(floor(u / pitch), 0.0, n - 1.0);
				float st = floor((v - eg) / gesch);
				bool giebel = st >= etagen;
				vec2 h = typ == 3 ? vec2(min(0.78, pitch * 0.40), 0.72) : (giebel ? vec2(0.40, 0.56) : vec2(clamp(pitch * 0.20, 0.42, 0.62), min(1.02, gesch * 0.285)));
				bool bogen = ist(64) && !giebel;
				if (bogen) h = vec2(clamp(pitch * 0.20, 0.45, 0.85), min(1.25, gesch * 0.28));
				else if (typ != 3 && !giebel && st == etagen - 1.0 && etagen > 2.5) h.y *= 0.8; // oberstes Geschoss ist niedriger
				h = min(h * groesse, vec2(pitch * 0.5 - 0.15, gesch * 0.5 - 0.35));
				vec2 m = vec2((sp + 0.5) * pitch, eg + (st + 0.5) * gesch + 0.10);
				float deckel = min(oberkante(m.x - h.x - 0.35, kante, kante_rechts), oberkante(m.x + h.x + 0.35, kante, kante_rechts));
				if (m.y + h.y + 0.3 < deckel) {
					vec2 p = vec2(u, v) - m;
					float zuf = zufall(vec2(sp, st) + floor(haus * 997.0));
					if (laeden > 0 && typ != 6 && !giebel && pitch > 2.0 * h.x + 1.15) {
						const vec3 LAEDEN[3] = {vec3(0.353, 0.459, 0.376), vec3(0.490, 0.373, 0.298), vec3(0.557, 0.231, 0.204)};
						vec3 laden = srgb(LAEDEN[laeden - 1]);
						vec2 a = vec2(abs(p.x) - h.x - 0.36, p.y);
						c = mix(c, laden * (0.82 + 0.18 * mix(0.5, step(0.45, fract(v * 9.0)), nah)), kasten(a, vec2(0.25, h.y + 0.04), fw));
						c = mix(c, TUSCHE, strich(max(abs(a.x) - 0.25, abs(a.y) - h.y - 0.04), fw) * 0.45);
					}
					// Putzrahmen, Verdachung im ersten Stock, Sohlbank mit Schatten
					if (rahmung.a > 0.5) c = mix(c, hell, bogen ? bogenfeld(p, h.x + 0.17, -h.y, h.y + 0.17, fw) : kasten(p, h + 0.14, fw));
					if (ist(4) && !giebel && !bogen && (st < 0.5 || etagen < 3.5 && st < 1.5)) {
						c = mix(c, hell, kasten(p - vec2(0.0, h.y + 0.30), vec2(h.x + 0.26, 0.07), fw));
						c = mix(c, c * 0.62, kasten(p - vec2(0.0, h.y + 0.20), vec2(h.x + 0.22, 0.03), fw));
					}
					c = mix(c, hell, kasten(p + vec2(0.0, h.y + 0.07), vec2(h.x + 0.18, 0.065), fw));
					c = mix(c, c * 0.60, kasten(p + vec2(0.0, h.y + 0.17), vec2(h.x + 0.16, 0.035), fw));
					// Scheibe: jede hängt etwas anders, manche mit Vorhang, selten Licht
					vec3 g = glas * (0.80 + 0.45 * zuf);
					vec2 q = p - sicht * LAIBUNG;
					if (zuf < 0.38) g = mix(g, srgb(vec3(0.80, 0.79, 0.76)) * 0.62, 0.75 * step(h.x * (0.30 + zuf), abs(q.x)));
					if (zuf > 0.975) g = srgb(vec3(0.95, 0.83, 0.60)) * 0.8;
					vec3 rahmen = ist(8) ? srgb(vec3(0.36, 0.28, 0.23)) : (typ == 3 ? vec3(0.62, 0.62, 0.60) : vec3(0.80, 0.79, 0.75));
					if (bogen) c = mix(c, bogenoeffnung(p, h.x, -h.y, h.y, LAIBUNG, sicht, licht, putz, rahmen, g, fw), bogenfeld(p, h.x, -h.y, h.y, fw));
					else c = mix(c, oeffnung(p, h, LAIBUNG, sicht, licht, putz, rahmen, g, typ == 3 ? vec2(1.0, 0.0) : vec2(1.0, giebel ? 0.0 : 1.0), fw), kasten(p, h, fw));
					c = mix(c, TUSCHE, strich(bogen ? bogenabstand(p, h.x, -h.y, h.y) : max(abs(p.x) - h.x, abs(p.y) - h.y), fw) * 0.55);
				}
			}
		}
		// Erdgeschoss
		if (v < eg - 0.22 && typ != 5) {
			float pe = typ == 4 ? 4.4 : (typ == 2 ? 3.7 : 2.75);
			// Öffnungen stehen unter den Fensterachsen: jede Achse eine Tür oder ein Fenster, bei Läden ein bis drei zusammen
			float achse = L / max(float(achsen), 1.0);
			float n = max(1.0, floor(float(achsen) / max(1.0, floor(pe / achse + 0.5)) + 0.5));
			if (L / n < pe * 0.62) n = max(1.0, floor(L / pe));
			float pitch = L / n;
			float sp = clamp(floor(u / pitch), 0.0, n - 1.0);
			float zuf = zufall(vec2(sp, 71.0) + floor(haus * 991.0));
			vec2 p = vec2(u - (sp + 0.5) * pitch, v);
			vec3 warm = srgb(vec3(0.93, 0.80, 0.58));
			if (typ == 4) {
				// Arkaden: tiefe Bogenöffnungen, dahinter Schaufenster
				float b = pitch * 0.5 - 0.72;
				c = mix(c, hell, bogenfeld(p, b + 0.24, 0.0, 3.86, fw));
				c = mix(c, putz * 0.34, bogenfeld(p, b, 0.0, 3.6, fw));
				vec2 q = p - sicht * 1.3;
				vec3 innen = mix(putz * 0.30, mix(glas, warm * 0.55, 0.25 + 0.4 * zuf), kasten(q - vec2(0.0, 1.5), vec2(b * 0.85, 1.35), fw));
				c = mix(c, innen, bogenfeld(p, b, 0.0, 3.6, fw) * (1.0 - smoothstep(-0.02, 0.02, bogenabstand(q, b, -9.0, 3.6))));
				c = mix(c, TUSCHE, strich(bogenabstand(p, b, 0.0, 3.6), fw) * 0.6);
			} else if (typ == 2) {
				const vec3 FARBEN[6] = {vec3(0.24, 0.31, 0.29), vec3(0.50, 0.23, 0.20), vec3(0.22, 0.27, 0.36), vec3(0.24, 0.23, 0.24), vec3(0.67, 0.55, 0.36), vec3(0.84, 0.81, 0.75)};
				vec3 schild = srgb(FARBEN[int(floor(zufall(vec2(floor(sp / 2.0), 3.0) + floor(haus * 577.0)) * 5.99))]);
				vec2 h = vec2(pitch * 0.5 - 0.30, 1.46);
				vec2 q = p - vec2(0.0, 0.26 + h.y);
				bool tuer = mod(sp + floor(haus * 7.0), 3.0) < 0.5;
				if (tuer) { h.y += 0.13; q.y += 0.13; }
				// Blick in den Laden: hinten eine beleuchtete Wand mit Strahlern, vorne die Auslage
				vec2 i = q - sicht * 1.4;
				vec3 innen = mix(vec3(0.050, 0.048, 0.050), mix(warm, vec3(0.62, 0.62, 0.60), zuf) * 0.55, (0.35 + 0.45 * fract(zuf * 7.0)) * smoothstep(-h.y * 0.9, h.y * 0.8, i.y));
				float strahler = 1.0 - smoothstep(0.05, 0.09 + fw, length(vec2((fract(i.x / 0.85) - 0.5) * 0.85, i.y - h.y + 0.30)));
				innen = mix(innen, vec3(0.95, 0.88, 0.72), strahler * 0.8);
				vec2 w = q - sicht * 0.45;
				if (!tuer) {
					const vec3 STOFFE[6] = {vec3(0.50, 0.24, 0.21), vec3(0.24, 0.32, 0.42), vec3(0.78, 0.74, 0.66), vec3(0.22, 0.22, 0.25), vec3(0.58, 0.50, 0.36), vec3(0.36, 0.42, 0.34)};
					float platz = floor(w.x / 0.95 + 0.5), art = zufall(vec2(platz, sp + 5.0) + floor(haus * 311.0));
					vec4 ware = auslage(vec2(w.x - platz * 0.95, w.y + h.y - 0.20), art, srgb(STOFFE[int(floor(fract(art * 23.0) * 5.99))]) * 0.8, srgb(STOFFE[int(floor(fract(art * 57.0) * 5.99))]) * 0.8, fw);
					innen = innen * (1.0 - ware.a) + ware.rgb;
					innen = mix(innen, vec3(0.16, 0.15, 0.14), 1.0 - smoothstep(-fw, fw, w.y + h.y - 0.20));
				}
				float schliere = smoothstep(0.35, 0.65, rauschen(vec2(q.x * 0.9 + q.y * 0.5 + sicht.x * 0.6, haus * 80.0)));
				innen = mix(innen, spiegelbild(blick), (0.10 + 0.55 * streiflicht(blick, nw)) * (0.6 + 0.6 * schliere));
				c = mix(c, oeffnung(q, h, 0.26, sicht, licht, dunkel, schild * 0.55, innen, vec2(tuer ? 2.0 : 1.0, 0.0), fw), kasten(q, h, fw));
				c = mix(c, TUSCHE, strich(max(abs(q.x) - h.x, abs(q.y) - h.y), fw) * 0.55);
				vec2 t = p - vec2(0.0, 3.60);
				c = mix(c, schild, kasten(t, vec2(pitch * 0.5 - 0.22, 0.25), fw));
				c = mix(c, TUSCHE, strich(max(abs(t.x) - pitch * 0.5 + 0.22, abs(t.y) - 0.25), fw) * 0.5);
			} else if (ist(16) && L > 7.0 && pitch > 2.0 && abs(sp - floor(n * 0.5)) < 0.5) {
				// Hofeinfahrt: Korbbogen mit zweiflügeligem Holztor
				float b = min(1.35, pitch * 0.5 - 0.22), oben = min(3.15, eg - 0.55);
				vec2 q = p - sicht * 0.30;
				c = mix(c, hell, bogenfeld(p, b + 0.18, 0.0, oben + 0.18, fw));
				vec3 holz = srgb(haus > 0.5 ? vec3(0.42, 0.30, 0.21) : vec3(0.29, 0.36, 0.32)) * (0.82 + 0.18 * mix(0.5, step(0.12, fract(q.x / 0.24)), nah));
				holz = mix(holz, holz * 0.45, 1.0 - smoothstep(0.015, 0.02 + fw, abs(q.x)));
				c = mix(c, mix(putz * 0.55, holz, bogenfeld(q, b, 0.0, oben, fw)), bogenfeld(p, b, 0.0, oben, fw));
				c = mix(c, TUSCHE, strich(bogenabstand(p, b, 0.0, oben), fw) * 0.6);
			} else if (ist(32) && pitch > 1.8) {
				// Rundbögen: in der Mitte die Tür, daneben Fenster mit Brüstung
				float b = clamp(pitch * 0.5 - 0.50, 0.42, 1.40), oben = min(eg - 0.55, 2.0 * b + 2.2);
				float unten = abs(sp - floor(n * 0.5)) < 0.5 ? 0.05 : 0.95;
				c = mix(c, hell, bogenfeld(p, b + 0.22, unten - 0.12, oben + 0.22, fw));
				c = mix(c, bogenoeffnung(p, b, unten, oben, 0.30, sicht, licht, putz, ist(8) ? srgb(vec3(0.30, 0.25, 0.22)) : vec3(0.72, 0.71, 0.67), glas * (0.7 + 0.4 * zuf), fw), bogenfeld(p, b, unten, oben, fw));
				c = mix(c, TUSCHE, strich(bogenabstand(p, b, unten, oben), fw) * 0.6);
			} else if (abs(sp - (ist(16) ? 0.0 : floor(n * 0.5))) < 0.5 && (L > 3.4 || fract(haus * 17.0 + L * 3.7) < 0.4)) {
				vec2 q = p - vec2(0.0, 1.22), h = vec2(0.56, 1.20);
				c = mix(c, hell, kasten(q, h + 0.16, fw));
				vec3 holz = srgb(typ == 6 ? vec3(0.17, 0.39, 0.29) : (haus > 0.5 ? vec3(0.40, 0.28, 0.20) : vec3(0.27, 0.34, 0.31))) * (0.85 + 0.15 * step(0.3, fract((q.x + 0.28) / 0.56)));
				c = mix(c, oeffnung(q, h, 0.28, sicht, licht, putz, holz * 0.8, holz, vec2(0.0), fw), kasten(q, h, fw));
				c = mix(c, TUSCHE, strich(max(abs(q.x) - h.x, abs(q.y) - h.y), fw) * 0.6);
			} else if (H > 2.9) {
				vec2 h = vec2(typ == 3 ? min(0.84, pitch * 0.40) : clamp(pitch * 0.20, 0.40, 0.60), min(0.85, eg * 0.23)), q = p - vec2(0.0, min(eg * 0.54, H - 1.25));
				if (typ == 6 && pitch > 2.0 * h.x + 1.0) {
					vec2 a = vec2(abs(q.x) - h.x - 0.30, q.y);
					c = mix(c, srgb(vec3(0.17, 0.42, 0.31)), kasten(a, vec2(0.23, h.y + 0.05), fw));
					c = mix(c, TUSCHE, strich(max(abs(a.x) - 0.23, abs(a.y) - h.y - 0.05), fw) * 0.5);
				}
				c = mix(c, hell, kasten(q, h + (typ == 6 ? 0.04 : 0.13), fw));
				c = mix(c, c * 0.60, kasten(q + vec2(0.0, h.y + 0.17), vec2(h.x + 0.14, 0.035), fw));
				c = mix(c, oeffnung(q, h, LAIBUNG, sicht, licht, putz, ist(8) ? srgb(vec3(0.36, 0.28, 0.23)) : vec3(0.78, 0.77, 0.73), glas * (0.8 + 0.4 * zuf), vec2(1.0, 0.0), fw), kasten(q, h, fw));
				c = mix(c, TUSCHE, strich(max(abs(q.x) - h.x, abs(q.y) - h.y), fw) * 0.55);
			}
		}
		if (typ == 5 && L > 3.5 && H > 6.0) {
			float n = max(1.0, floor(L / 5.2));
			float pitch = L / n;
			vec2 p = vec2(mod(u, pitch) - pitch * 0.5, v);
			vec2 q = p - sicht * 0.45;
			c = mix(c, hell * 0.86, bogenfeld(p, 1.08, 2.6, H - 1.6, fw));
			float feld = bogenfeld(p, 0.8, 2.9, H - 1.9, fw);
			vec3 g = mix(putz * 0.55, glas * 0.9, bogenfeld(q, 0.8, 2.9, H - 1.9, fw));
			g = mix(g, putz * 0.5, (1.0 - smoothstep(0.03, 0.03 + fw, min(abs(q.x), abs(fract(q.y / 1.3) - 0.5) * 1.3))) * 0.7 * nah);
			c = mix(c, g, feld);
			c = mix(c, TUSCHE, strich(bogenabstand(p, 0.8, 2.9, H - 1.9), fw) * 0.55);
		}
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
