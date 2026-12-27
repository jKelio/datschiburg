// Boden aus Abstandskarten: Straßen, Plätze, Grün und Gleise bleiben aus jeder Nähe scharf.
// karte.r Straße, .g Platz, .b Grün (0.5 = Rand, +-4 m), .a Abstand zur Mitte der Straßenbahngleise / 4 m
// belag.r Schotter, .g Wasser, .b gepflasterte Straße, .a Treppe (0.5 = Rand, +-4 m)
// ufer: Wasser der Bäche und Kanäle ohne die Brunnenbecken, dort ist der Boden ausgespart (quays.gd)
// hoehen: Geländehöhe je Meter, hoehen_fern: alle zehn Meter rund um das Spielgebiet
shader_type spatial;
#include "material.gdshaderinc"
uniform sampler2D karte : filter_linear, repeat_disable;
uniform sampler2D belag : filter_linear, repeat_disable;
uniform sampler2D ufer : filter_linear, repeat_disable;
uniform sampler2D hoehen : filter_nearest, repeat_disable;
uniform sampler2D hoehen_fern : filter_linear, repeat_disable;
uniform sampler2D schotter_fern : filter_linear, repeat_disable; // Schotter neben den Gleisen, wo die Karten enden (0.5 = Rand, +-8 m)
const vec2 ECKE = vec2(-1000.0, -600.0); // Nordwestecke des Spielgebiets (x, z), wie City.AREA
const float SEITE = 1600.0;
const vec2 FERN_ECKE = vec2(-2500.0, -1900.0); // wie Terrain.FAR
uniform bool fest = false; // Fahrbahn der Brücke über die Bahn: Das Netz bringt seine Höhe mit, darunter liegt Schotter
uniform vec4 bruecke[4];   // ihre vier Seiten: Punkt und Richtung (Ost, Nord), innen liegt links
uniform vec4 darunter;     // die Straße unter ihr: Punkt und Richtung
uniform float darunter_halb;
global uniform vec3 sonne; // Richtung zur Sonne
varying vec3 welt;

bool im_gebiet(vec2 p) { vec2 q = p - ECKE; return min(q.x, q.y) >= 0.0 && max(q.x, q.y) <= SEITE; }

float hoehe(vec2 p) {
	if (im_gebiet(p)) return texelFetch(hoehen, ivec2(p - ECKE + 0.5), 0).r;
	return textureLod(hoehen_fern, ((p - FERN_ECKE) / 10.0 + 0.5) / vec2(textureSize(hoehen_fern, 0)), 0.0).r;
}

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!fest) {
		vec2 p = welt.xz;
		float s = im_gebiet(p) ? 1.0 : 10.0;
		NORMAL = normalize(vec3(hoehe(p - vec2(s, 0.0)) - hoehe(p + vec2(s, 0.0)), 2.0 * s, hoehe(p - vec2(0.0, s)) - hoehe(p + vec2(0.0, s))));
		VERTEX.y += hoehe(p);
		welt.y += hoehe(p);
	}
}

bool unter_bruecke(vec2 p) {
	if (distance(p, bruecke[0].xy) > 130.0) return false;
	for (int i = 0; i < 4; i++) {
		vec2 q = p - bruecke[i].xy;
		if (bruecke[i].z * q.y - bruecke[i].w * q.x < 0.0) return false;
	}
	return true;
}

float linie(float d, float breite, float fw) { return 1.0 - smoothstep(breite - fw, breite + fw, abs(d)); }
float innen(float d, float fw) { return smoothstep(-fw, fw, d); }

// Was bisher auf dieser Stelle liegt: Farbe, Relief, Verschattung und Rauheit, je nach Anteil zusammengezählt
struct Lage { vec3 farbe; vec3 relief; float ao; float rau; };
void lege(inout Lage l, vec3 farbe, Stoff s, float m) {
	l.farbe += farbe * m;
	l.relief += s.relief * m;
	l.ao += s.ao * m;
	l.rau += s.rau * m;
}

// Rathausplatz: dunkles Pflaster mit Wellenbändern, Medaillon und Kreismuster. Rückgabe: Anteil der hellen Steine
float muster(vec2 p, float gleis_x, float fw) {
	float hell = 0.0;
	const float MITTE = -23.7;
	if (p.x > -30.0 && p.x < gleis_x - 4.0) { // Wellenbänder in Richtung Rathaus
		for (int i = 0; i < 4; i++) {
			float y = p.y - (MITTE + (i < 2 ? -1.0 : 1.0) * (i % 2 == 0 ? 11.5 : 19.5));
			hell = max(hell, linie(y, 1.25, fw) * (1.0 - linie(y - 0.72 * sin(p.x * 1.75), 0.24, fw)));
		}
	}
	vec2 q = p - vec2(-7.0, MITTE);
	float r = length(q);
	hell = max(hell, linie(r - 3.75, 0.28, fw) * step(0.12, abs(fract(atan(q.y, q.x) / 6.2832 + 0.13) - 0.5)));
	if (r < 3.1) {
		float ro = 1.55;
		float a = length(q - vec2(0.0, ro)) - ro, b = length(q + vec2(0.0, ro)) - ro;
		float s = q.x > 0.0 ? min(1.0, a / fw) : max(-1.0, -b / fw);
		hell = max(hell, clamp(s * 0.5 + 0.5, 0.0, 1.0) * (1.0 - smoothstep(3.0 - fw, 3.0 + fw, r)));
	}
	if (p.x < -31.0) { // Kreise und Sterne im westlichen Teil
		float rr = length(mod(p, 5.2) - 2.6);
		hell = max(hell, max(1.0 - smoothstep(0.62 - fw, 0.62 + fw, rr), smoothstep(2.6 - fw, 2.6 + fw, rr) * 0.95));
	}
	return hell;
}

// Asphalt: alte rissige und neuere Stücke, eingesetzte Flicken, vergossene Risse, blanke Radspuren und Kanaldeckel.
// ab = Abstand zum Fahrbahnrand. eisen = Anteil des Deckels
vec3 asphalt(vec2 p, float ab, vec2 px, vec2 py, float fw, float flecken, out Stoff s, out float eisen) {
	s = stoff(p, ASPHALT, px, py);
	float alt = smoothstep(0.44, 0.58, rauschen(p * 0.045 + 11.0) * 0.7 + rauschen(p * 0.21) * 0.3);
	if (alt > 0.01) {
		Stoff r = stoff(p, RISSE, px, py);
		s.farbe *= mix(vec3(1.0), r.farbe, alt);
		s.relief = normalize(vec3(s.relief.xy + r.relief.xy * alt, s.relief.z));
		s.ao *= mix(1.0, r.ao, 0.6 * alt);
	}
	vec3 c = mix(srgb(vec3(0.300, 0.300, 0.306)), srgb(vec3(0.372, 0.368, 0.360)), alt);
	vec2 q = mat2(vec2(0.921, 0.390), vec2(-0.390, 0.921)) * p;
	vec2 zelle = floor(q / vec2(9.0, 6.5));
	if (zufall(zelle + 3.0) < 0.28) {
		vec2 z = vec2(zufall(zelle + 41.0), zufall(zelle + 77.0));
		vec2 m = abs((fract(q / vec2(9.0, 6.5)) - 0.5) * vec2(9.0, 6.5) - (z - 0.5) * vec2(3.0, 2.4)) - mix(vec2(0.5, 0.4), vec2(2.6, 1.3), z.yx);
		float kante = max(m.x, m.y);
		c = mix(c, srgb(vec3(0.258, 0.258, 0.268)), 0.85 * (1.0 - innen(kante, fw)));
		c *= 1.0 - 0.5 * linie(kante, 0.018, fw) * (1.0 - smoothstep(0.03, 0.12, fw));
	}
	float naht = 0.0;
	if (fw < 0.10) { // mit Bitumen vergossen: die Naht zwischen zwei Bahnen und einzelne Risse, immer nur ein Stück weit
		float zittern = (rauschen(p * 4.3 + 3.0) - 0.5) * 0.12 + (rauschen(p * 13.0 + 29.0) - 0.5) * 0.04;
		float breit = 0.006 + 0.012 * rauschen(p * 1.9 + 9.0), rand = 0.004 + 0.8 * fw;
		naht = (1.0 - smoothstep(breit, breit + rand, abs(ab - 3.1 - 0.35 * zittern))) * smoothstep(0.50, 0.56, rauschen(p * 0.05 + 70.0));
		for (int i = 0; i < 2; i++) {
			vec2 z = i == 0 ? q : q.yx + 311.0;
			float n = floor(z.x / 17.0);
			float lauf = (0.3 + 0.4 * zufall(vec2(n, 5.0))) * 17.0 + (rauschen(vec2(z.y * 0.40, n * 7.3)) - 0.5) * 2.2 + (rauschen(vec2(z.y * 1.9, n * 3.7)) - 0.5) * 0.4 + zittern;
			naht = max(naht, (1.0 - smoothstep(breit, breit + rand, abs(z.x - n * 17.0 - lauf))) * smoothstep(0.58, 0.64, rauschen(vec2(z.y * 0.12 + 40.0, n * 5.1))));
		}
		naht *= 1.0 - smoothstep(0.03, 0.09, fw);
	}
	c = mix(c, srgb(vec3(0.19, 0.19, 0.20)), 0.62 * naht);
	float spur = exp(-pow((ab - 0.95) / 0.32, 2.0)) + exp(-pow((ab - 2.55) / 0.32, 2.0));
	c *= (0.82 + 0.30 * flecken) * (1.0 + 0.07 * spur);
	s.rau = mix(s.rau, 0.42, naht) - 0.10 * spur;
	s.relief = normalize(mix(s.relief, vec3(0.0, 0.0, 1.0), 0.7 * naht));
	eisen = 0.0;
	zelle = floor(p / 21.0);
	vec2 ort = (zelle + 0.2 + 0.6 * vec2(zufall(zelle + 9.0), zufall(zelle + 19.0))) * 21.0;
	float r = distance(p, ort);
	if (r < 0.42 && fw < 0.12 && (textureLod(karte, (vec2(ort.x, -ort.y) - ECKE) / SEITE, 0.0).r - 0.5) * 8.0 > 0.75) {
		vec2 g = fract((p - ort) / 0.075) - 0.5;
		float noppen = 1.0 - smoothstep(0.15, 0.15 + fw * 13.0, max(abs(g.x), abs(g.y)) - 0.14);
		eisen = 1.0 - innen(r - 0.31, fw);
		vec3 guss = vec3(0.050, 0.046, 0.043) * mix(0.75, 1.35, noppen) * (1.0 - 0.5 * linie(r - 0.255, 0.008, fw));
		c = mix(srgb(vec3(0.50, 0.49, 0.47)), c, innen(r - 0.38, fw));
		c = mix(c, guss, eisen) * (1.0 - 0.75 * linie(r - 0.31, 0.007, fw));
		s = mische(s, Stoff(vec3(1.0), vec3(0.0, 0.0, 1.0), 1.0, 0.45), eisen);
	}
	return c * s.farbe;
}

void fragment() {
	vec2 p = vec2(welt.x, -welt.z); // Ost, Nord
	vec2 uv = (welt.xz - ECKE) / SEITE;
	bool drin = uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
	float kanal = drin && !fest ? (textureLod(ufer, uv, 0.0).r - 0.5) * 8.0 : -4.0;
	if (kanal > -0.10) discard; // die Kante liegt unter den Platten der Ufermauer
	vec4 k = drin ? textureLod(karte, uv, 0.0) : vec4(0.0, 0.0, 0.0, 1.0);
	vec4 bl = drin ? textureLod(belag, uv, 0.0) : vec4(0.0);
	vec4 bd = (bl - 0.5) * 8.0;
	if (!drin) bd.r = (textureLod(schotter_fern, ((welt.xz - FERN_ECKE) / 10.0 + 0.5) / vec2(textureSize(schotter_fern, 0)), 0.0).r - 0.5) * 16.0;
	if (kanal > -3.97) bd.g = -4.0;
	if (fest) bd.r = -4.0;
	else if (unter_bruecke(p)) {
		float fahrbahn = clamp(darunter_halb - abs(dot(p - darunter.xy, vec2(-darunter.w, darunter.z))), -4.0, 4.0);
		k = vec4(0.5 + fahrbahn / 8.0, 0.0, 0.0, 1.0);
		bd = vec4(-fahrbahn, -4.0, -4.0, -4.0);
	}
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 d = (k.rgb - 0.5) * 8.0;
	vec2 px = dFdx(p), py = dFdy(p), fv = abs(px) + abs(py);
	float fw = clamp(max(fv.x, fv.y) * 0.7, 0.004, 2.0);
	float flecken = rauschen(p * 0.11) * 0.55 + rauschen(p * 0.63 + 40.0) * 0.45; // Schmutz und Laufspuren in zwei Größen

	// Was obenauf liegt, deckt das Darunter ab: Fahrbahn, Schotter, Rasen, Platz, zuletzt Hof und Gehweg
	float strasse = innen(d.r, fw), rest = 1.0 - strasse;
	float kies = innen(bd.r, fw) * rest; rest -= kies;
	float gruen = innen(d.b + 0.10 * (rauschen(p * 4.0) - 0.5) + 0.05 * (rauschen(p * 27.0) - 0.5), fw) * rest; rest -= gruen;
	float platz = innen(d.g, fw) * rest; rest -= platz;
	Lage l = Lage(vec3(0.0), vec3(0.0), 0.0, 0.0);
	float eisen = 0.0;
	if (strasse > 0.002) {
		float stein = innen(bd.b, fw);
		if (stein < 0.998) {
			Stoff s;
			vec3 teer = asphalt(p, d.r, px, py, fw, flecken, s, eisen);
			lege(l, teer, s, strasse * (1.0 - stein));
			eisen *= strasse * (1.0 - stein);
		}
		if (stein > 0.002) { // in der Altstadt gepflastert
			Stoff s = stoff(p, KOPFSTEIN, px, py);
			lege(l, srgb(vec3(0.440, 0.428, 0.415)) * s.farbe * (0.80 + 0.36 * flecken), s, strasse * stein);
		}
	}
	if (kies > 0.002) {
		Stoff s = stoff(p, SCHOTTER, px, py);
		lege(l, schotter(p) * s.farbe, s, kies);
	}
	if (gruen > 0.002) {
		Stoff s = stoff(p, GRAS, px, py);
		lege(l, rasen(p) * s.farbe, s, gruen);
	}
	if (platz > 0.002) {
		float gleis_x = 14.0 - 0.133 * p.y;
		if (p.y > -50.0 && p.y < 48.0 && p.x > -64.0 && p.x < gleis_x + 30.0) {
			Stoff s = stoff(p, PFLASTER, px, py);
			vec3 stein = mix(srgb(vec3(0.40, 0.405, 0.42)) * s.farbe, srgb(vec3(0.77, 0.75, 0.705)) * mix(vec3(1.0), s.farbe, 0.6), muster(p, gleis_x, fw));
			lege(l, stein * (0.80 + 0.36 * flecken), s, platz);
		} else {
			Stoff s = stoff(p, PLATTEN, px, py);
			lege(l, srgb(vec3(0.480, 0.464, 0.440)) * s.farbe * (0.80 + 0.36 * flecken), s, platz);
		}
	}
	if (rest > 0.002) { // Hof und Gehweg: Betonplatten
		Stoff s = stoff(p, GEHWEG, px, py);
		lege(l, srgb(vec3(0.478, 0.470, 0.454)) * s.farbe * (0.80 + 0.36 * flecken), s, rest);
	}
	vec3 c = l.farbe;
	vec3 relief = l.relief;
	float ao = l.ao, rau = l.rau, metall = 0.35 * eisen;

	// Bordstein aus Granit, davor zwei Reihen Pflaster als Rinne. Er ragt nur zum Schein 10 cm hoch: Licht und Schatten sind gerechnet.
	float am_rand = (1.0 - smoothstep(0.1, 0.5, fw)) * step(abs(d.r + 0.05), 0.5) * step(bd.r, -0.2);
	if (am_rand > 0.0) {
		const float WEIT = 0.45;
		vec2 zu = vec2(textureLod(karte, uv + vec2(WEIT / SEITE, 0.0), 0.0).r - textureLod(karte, uv - vec2(WEIT / SEITE, 0.0), 0.0).r,
			textureLod(karte, uv - vec2(0.0, WEIT / SEITE), 0.0).r - textureLod(karte, uv + vec2(0.0, WEIT / SEITE), 0.0).r);
		zu = normalize(zu + vec2(0.00001, 0.0)); // zur Fahrbahn hin, Ost und Nord
		float rinne = innen(d.r, fw) * (1.0 - innen(d.r - 0.31, fw)) * (1.0 - innen(bd.b, fw));
		if (rinne > 0.002) {
			float w = round(atan(zu.y, zu.x) / 0.1309) * 0.1309; // gestufte Richtung, sonst verzerren sich die Steine in Kurven
			vec2 stein = vec2(dot(p, vec2(-sin(w), cos(w))) / 0.165, d.r / 0.155);
			stein.x += 0.5 * floor(stein.y);
			vec2 im = abs(fract(stein) - 0.5), id = floor(stein);
			float fuge = smoothstep(0.42 - 3.0 * fw, 0.47 + 3.0 * fw, max(im.x, im.y)) * (1.0 - smoothstep(0.02, 0.09, fw));
			vec3 granit = srgb(vec3(0.44, 0.435, 0.43)) * mix(0.72, 1.22, zufall(id + 7.0)) * (0.86 + 0.26 * rauschen(p * 23.0));
			c = mix(c, mix(granit, vec3(0.055, 0.052, 0.047), fuge), rinne);
			relief = mix(relief, vec3(0.0, 0.0, 1.0), rinne);
			ao = mix(ao, 1.0 - 0.5 * fuge, rinne);
			rau = mix(rau, 0.72, rinne);
		}
		float stein = innen(d.r + 0.13, fw) * (1.0 - innen(d.r, fw));
		c = mix(c, srgb(vec3(0.570, 0.562, 0.545)) * (0.82 + 0.20 * flecken + 0.22 * (rauschen(p * 31.0) - 0.5) * (1.0 - smoothstep(0.01, 0.04, fw))), stein * am_rand);
		relief = mix(relief, vec3(0.0, 0.0, 1.0), stein);
		relief.xy += zu * 1.6 * linie(d.r + 0.012, 0.014, fw) * am_rand;
		float gegen = max(dot(vec2(sonne.x, -sonne.z), -zu), 0.0);
		float schatten = (1.0 - smoothstep(0.0, 0.02 + 2.0 * fw, d.r - 0.10 * gegen / max(sonne.y, 0.1))) * step(0.02, gegen);
		c *= 1.0 - (0.62 * schatten + 0.30 * exp(-max(d.r, 0.0) / 0.05)) * innen(d.r, fw) * am_rand;
		c *= 1.0 - 0.35 * linie(d.r + 0.13, 0.006, fw) * am_rand;
	}

	// Gleise der Straßenbahn mit 1 m Spurweite, eingefasst mit Beton
	float g = k.a * 4.0;
	float platte = (1.0 - innen(g - 1.12, fw)) * 0.85;
	if (platte > 0.002) {
		Stoff s = stoff(p, BETON, px, py);
		c = mix(c, srgb(vec3(0.440, 0.432, 0.418)) * s.farbe * (0.80 + 0.30 * flecken), platte);
		relief = mix(relief, s.relief, platte);
	}
	// Rillenschiene: blanker Kopf, daneben Rille und Leitkante aus dunklem Stahl
	float schiene = linie(g - 0.528, 0.028, fw) * (1.0 - smoothstep(0.15, 0.6, fw)), rille = linie(g - 0.478, 0.021, fw) * (1.0 - smoothstep(0.05, 0.2, fw));
	c = mix(c, vec3(0.075, 0.066, 0.060), linie(g - 0.4975, 0.0725, fw) * (1.0 - smoothstep(0.10, 0.4, fw)));
	c = mix(c, vec3(0.30, 0.29, 0.28), schiene);
	c = mix(c, vec3(0.008), rille);
	schiene *= 1.0 - rille;

	// Treppen: die Kante jeder Stufe folgt der Höhe
	float treppe = innen(bd.a, fw);
	if (treppe > 0.0) {
		float stufe = welt.y / 0.16, fs = fwidth(stufe);
		float tritt = mix(1.0 - 0.45 * (1.0 - smoothstep(0.10, 0.16 + fs, abs(fract(stufe) - 0.5))), 0.88, smoothstep(0.25, 0.7, fs));
		Stoff s = stoff(p, STEIN, px, py);
		c = mix(c, srgb(vec3(0.66, 0.64, 0.605)) * s.farbe * tritt * (0.9 + 0.15 * flecken), treppe);
		relief = mix(relief, s.relief, treppe);
	}

	// Stützmauern: Wo das Gelände fast senkrecht abbricht, steht in Wirklichkeit eine Mauer
	float steil = smoothstep(0.80, 0.70, nw.y) * (1.0 - treppe);
	float wasser = innen(bd.g, fw);  // Brunnenbecken mit gemauertem Rand
	steil = max(steil, smoothstep(-0.85, -0.75, bd.g) * (1.0 - wasser));
	vec3 t = vec3(1.0, 0.0, 0.0), b = vec3(0.0, 0.0, -1.0);
	vec2 mauer = vec2(abs(nw.x) > abs(nw.z) ? welt.z : welt.x, welt.y), mx = dFdx(mauer), my = dFdy(mauer);
	if (nw.y > 0.80) { mauer = p; mx = px; my = py; }
	if (steil > 0.0 && d.b < 0.5) { // im Grünen bleibt es eine Böschung
		Stoff s = stoff(mauer, QUADER, mx, my);
		c = mix(c, srgb(vec3(0.60, 0.56, 0.49)) * s.farbe * (0.80 + 0.34 * flecken), steil);
		relief = mix(relief, s.relief, steil);
		ao = mix(ao, s.ao, steil);
		rau = mix(rau, s.rau, steil);
		if (steil > 0.5) {
			t = normalize(abs(nw.x) > abs(nw.z) ? vec3(0.0, 0.0, 1.0) - nw * nw.z : vec3(1.0, 0.0, 0.0) - nw * nw.x);
			b = normalize(vec3(0.0, 1.0, 0.0) - nw * nw.y);
		}
	}

	float glatt = max(schiene, wasser);
	ALBEDO = mix(c, vec3(0.022, 0.040, 0.034), wasser);
	vec3 lage = kippen(normalize(mix(relief, vec3(0.0, 0.0, 1.0), glatt)), 1.0, nw, t, b);
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(lage, wellen(p, TIME), wasser), 0.0)).xyz);
	METALLIC = max(schiene * 0.9, metall);
	ROUGHNESS = mix(mix(clamp(rau, 0.55, 1.0), 0.34, schiene), 0.06, wasser);
	SPECULAR = mix(mix(0.28, 0.20, gruen), 0.5, max(wasser, schiene));
	AO = mix(ao, 1.0, glatt);
	AO_LIGHT_AFFECT = 0.35;
}
