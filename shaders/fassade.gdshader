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
//
// Die Wand bleibt eine glatte Fläche. Tiefe entsteht, indem der Blickstrahl hinter der Wand weiterläuft: erst an der Laibung entlang,
// dann durch das Glas in ein Zimmer oder einen Laden. Deren Bilder kommen aus werkzeuge/laeden.py. Wie weit die Sonne in eine Öffnung
// reicht, wird genauso gerechnet und erst in light() vom Sonnenlicht abgezogen, das Himmelslicht bleibt.
shader_type spatial;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
global uniform vec3 sonne; // Richtung zur Sonne, nachts zum Mond
global uniform vec4 stadtlicht; // Tageslicht (Nachmittag = 1), Lampen (Nacht = 1), Anteil der Fenster und der Läden, in denen Licht brennt
global uniform sampler2DArray raum_laeden : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform sampler2DArray raum_wohnungen : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform sampler2DArray raum_auslagen : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // Farbe mal Deckung, Deckung
global uniform sampler2DArray raum_schilder : filter_linear_mipmap_anisotropic, repeat_disable;
const float GESCHOSS = 3.25;
const float LAIBUNG = 0.17; // so tief sitzt das Fenster in der Wand
const vec3 LADEN = vec3(7.0, 5.5, 3.2); // Breite, Tiefe, Höhe wie in laeden.py
const vec3 WOHNUNG = vec3(4.2, 4.5, 2.6);
const float LICHT_LADEN = 0.24, LICHT_WARE = 0.30, LICHT_ZIMMER = 0.10; // Helligkeit hinter dem Glas am Nachmittag
const vec3 WARM = vec3(1.0, 0.72, 0.42);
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
varying vec3 sonnig; // für light(): Anteil der Sonne für die Farbe, für den Glanz, Stärke des Glanzes
varying vec3 n_sonne; // Normale für das Sonnenlicht, in Laibungen und Gängen eine andere als die der Wand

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

struct Flaeche {
	vec3 farbe;
	vec3 glut;   // was hinter dem Glas zu sehen ist, leuchtet selbst
	vec3 n;      // Normale: entlang der Wand, nach oben, nach außen
	float glas;
	float hoehe; // über dem Putz, in Metern
	float sonne; // so viel Sonne kommt hier an
	float ao;
	float rau;
};
struct Blick {
	vec2 sicht; // so weit wandert der Blick je Meter Tiefe zur Seite und nach oben: Stelle in der Tiefe t = p - sicht * t
	vec3 licht; // dasselbe für die Sonne, z = 0: Sie steht hinter der Wand
	vec2 px;    // Meter auf der Wand je Bildpunkt
	vec2 py;
	float fw;
	float nah;
	float fern; // 1 = die Fenster sind kleiner als ein paar Bildpunkte, dann zählt nur ihr Durchschnitt
};
Flaeche ueber(Flaeche a, Flaeche b, float m) {
	return Flaeche(mix(a.farbe, b.farbe, m), mix(a.glut, b.glut, m), mix(a.n, b.n, m), mix(a.glas, b.glas, m), mix(a.hoehe, b.hoehe, m), mix(a.sonne, b.sonne, m), mix(a.ao, b.ao, m), mix(a.rau, b.rau, m));
}

float kasten(vec2 p, vec2 halb, float fw) {
	vec2 d = abs(p) - halb;
	return 1.0 - smoothstep(-fw, fw, max(d.x, d.y));
}
// Rechtecke im Abstand von zelle, genau gemittelt über die Fläche w eines Bildpunkts. Das bleibt auch dann ruhig, wenn ein Bildpunkt
// mehrere Fenster überdeckt. p ab der Mitte eines Rechtecks, halb = halbe Maße
const float EINZELN = 100000.0;
float raster(vec2 p, vec2 halb, vec2 zelle, vec2 w) {
	vec2 a = p - 0.5 * w, z = p + 0.5 * w, i = floor(a / zelle + 0.5), k = floor(z / zelle + 0.5);
	vec2 s = ((k - i) * 2.0 * halb + clamp(z - k * zelle, -halb, halb) - clamp(a - i * zelle, -halb, halb)) / w;
	return s.x * s.y;
}
// dasselbe für einen einzelnen Streifen
float streifen(float x, float halb, float w) { return (clamp(x + 0.5 * w, -halb, halb) - clamp(x - 0.5 * w, -halb, halb)) / w; }
float bogenabstand(vec2 p, float b, float unten, float oben) {
	return p.y > oben - b ? length(vec2(p.x, p.y - (oben - b))) - b : max(abs(p.x) - b, unten - p.y);
}
float bogenfeld(vec2 p, float b, float unten, float oben, float fw) { return 1.0 - smoothstep(-fw, fw, bogenabstand(p, b, unten, oben)); }
// Abstand zum Rand einer Öffnung mit den halben Maßen h, innen negativ
float offen(vec2 p, vec2 h, bool bogen) { return bogen ? bogenabstand(p, h.x, -h.y, h.y) : max(abs(p.x) - h.x, abs(p.y) - h.y); }

// Wie hoch reicht die Wand an der Stelle u? Zwischen Rand und First verläuft sie gerade.
float oberkante(float u, vec4 k, vec2 r) {
	return u < k.z ? mix(k.y, k.w, clamp((u - k.x) / max(k.z - k.x, 0.01), 0.0, 1.0)) : mix(k.w, r.y, clamp((u - k.z) / max(r.x - k.z, 0.01), 0.0, 1.0));
}

// Kommt die Sonne durch die Öffnung bis zur Stelle r in der Tiefe t?
float besonnt(vec2 r, float t, vec2 h, bool bogen, Blick b) {
	return b.licht.z * (1.0 - smoothstep(-0.012, 0.012, offen(r + b.licht.xy * t, h, bogen)));
}

// Seiten, Sturz und Bank einer Öffnung
Flaeche laibung(vec3 farbe, float hoehe, vec2 p, vec2 h, bool bogen, float tief, Blick b) {
	float a = 0.0, z = tief;
	for (int i = 0; i < 5; i++) {
		float m = (a + z) * 0.5;
		if (offen(p - b.sicht * m, h, bogen) > 0.0) { z = m; } else { a = m; }
	}
	vec2 r = p - b.sicht * a;
	vec2 d = abs(r) - h;
	vec3 n = d.y > d.x ? vec3(0.0, -sign(r.y), 0.0) : vec3(-sign(r.x), 0.0, 0.0);
	if (bogen && r.y > h.y - h.x) { n = vec3(-normalize(vec2(r.x, r.y - h.y + h.x)), 0.0); }
	r += n.xy * (0.02 + 1.5 * b.fw); // auf der Kante selbst wäre der Schatten ein Würfelspiel
	return Flaeche(farbe, vec3(0.0), n, 0.0, hoehe, besonnt(r, a, h, bogen, b), mix(0.85, 0.5, a / tief) * (1.0 + 0.35 * min(n.y, 0.0)), 0.9);
}

// Wo trifft der Blick die Wand eines Zimmers? s = Stelle in der Fensterebene, Meter ab der Mitte des Zimmers und ab dem Boden.
// Ergebnis: Stelle im Bild und Verkleinerung. Das Bild ist aus dem Abstand der Zimmertiefe aufgenommen.
vec3 zimmerwand(vec2 s, vec2 sicht, vec3 mass) {
	vec2 r = -sicht + vec2(0.0001, 0.00013);
	vec2 t = (vec2(r.x > 0.0 ? mass.x * 0.5 : -mass.x * 0.5, r.y > 0.0 ? mass.z : 0.0) - s) / r;
	float tiefe = clamp(min(t.x, t.y), 0.0, mass.y);
	float k = mass.y / (mass.y + tiefe);
	vec2 o = vec2((s.x + r.x * tiefe) / mass.x, (s.y + r.y * tiefe) / mass.z - 0.5) * k;
	return vec3(0.5 + o.x, 0.5 - o.y, k);
}

// Gardine, Schals, Rollo oder nichts: Farbe und Deckung. wohn = Zufallswert der Wohnung, zuf = des Fensters
vec4 vorhang(vec2 p, vec2 h, float wohn, float zuf, Blick b) {
	if (wohn < 0.22) { return vec4(0.0); }
	vec3 weiss = vec3(0.68, 0.67, 0.63);
	float falte = mix(0.5, 0.5 + 0.5 * sin(p.x * 47.0 + 4.0 * sin(p.x * 9.0 + zuf * 40.0) + zuf * 9.0) * (0.6 + 0.4 * sin(p.x * 23.0 + zuf * 70.0)), 1.0 - smoothstep(0.02, 0.05, b.fw));
	if (wohn < 0.46) { // Store, manchmal ein Stück aufgezogen
		return vec4(weiss * (0.76 + 0.24 * falte), (0.66 + 0.18 * falte) * (zuf < 0.3 ? smoothstep(-b.fw, b.fw, abs(p.x) - h.x * (0.1 + 2.2 * zuf)) : 1.0));
	}
	if (wohn < 0.70) { // Schals an beiden Seiten
		const vec3 STOFF[5] = {vec3(0.62, 0.56, 0.46), vec3(0.36, 0.37, 0.39), vec3(0.44, 0.24, 0.20), vec3(0.30, 0.38, 0.46), vec3(0.70, 0.68, 0.62)};
		return vec4(STOFF[int(wohn * 500.0) % 5] * (0.45 + 0.55 * falte), smoothstep(-b.fw, b.fw, abs(p.x) - h.x * (0.35 + 0.45 * zuf)));
	}
	if (wohn < 0.86) { // Rollo mit Griffleiste
		float unten = p.y - h.y * (1.0 - 1.7 * zuf);
		return vec4(weiss * (1.0 - 0.35 * kasten(vec2(0.0, unten - 0.02), vec2(1.0, 0.012), b.fw)), smoothstep(-b.fw, b.fw, unten));
	}
	return vec4(weiss * (0.70 + 0.30 * falte), 0.84 * smoothstep(-b.fw, b.fw, -0.02 * h.y - p.y + 0.012 * sin(p.x * 70.0) * b.nah)); // Scheibengardine
}

// Abstand vom Holz eines Fensters, auf Rahmen und Sprossen negativ. e = Abstand zum Rand der Öffnung.
// art: 0 ein Flügel, 1 zwei Flügel, 2 mit Oberlicht, 3 mit Sprossen. zu = Richtung zum Glas
float holz(vec2 q, vec2 h, float e, int art, out vec2 zu) {
	float d = e - 0.10;
	zu = abs(q.x) - h.x > abs(q.y) - h.y ? vec2(-sign(q.x), 0.0) : vec2(0.0, -sign(q.y));
	if (art > 0 && abs(q.x) - 0.055 < d) { d = abs(q.x) - 0.055; zu = vec2(sign(q.x), 0.0); }
	float y = art == 2 ? q.y - h.y * 0.36 : abs(q.y) - h.y * 0.34, dick = art == 2 ? 0.055 : 0.016;
	if (art > 1 && abs(y) - dick < d) { d = abs(y) - dick; zu = vec2(0.0, sign(y)); }
	return d;
}

// Durchschnitt einer Öffnung aus der Ferne: Schräg gesehen bleibt nur die Laibung, sonst ein Gemisch aus Rahmen und Glas.
// Die Anteile sind so geeicht, dass eine Fassade so hell bleibt wie von Nahem.
Flaeche aus_der_ferne(vec3 wand, float hoehe, vec2 h, float tief, vec3 farbe, vec3 glut, float glas, float rau, Blick b) {
	vec2 frei = max(1.0 - abs(b.sicht) * tief / (2.0 * h), 0.0), hell = max(1.0 - abs(b.licht.xy) * tief / (2.0 * h), 0.0);
	float seite = abs(b.sicht.x) * h.y > abs(b.sicht.y) * h.x ? 1.0 : 0.0; // sieht man mehr von der Seite oder von Sturz und Bank?
	Flaeche rand = Flaeche(wand, vec3(0.0), vec3(sign(b.sicht.x) * seite, sign(b.sicht.y) * (1.0 - seite), 0.0), 0.0, hoehe, b.licht.z * 0.3 * (1.0 + hell.x * hell.y), 0.68, 0.9);
	return ueber(rand, Flaeche(farbe, glut, vec3(0.0, 0.0, 1.0), glas, hoehe, b.licht.z * hell.x * hell.y * 0.35, 0.9, rau), frei.x * frei.y);
}

// Ein ganzes Fenster: Laibung, Rahmen, Glas, Vorhang und Zimmer. zimmer = (Bild, Höhe der Fenstermitte über dem Boden, Helligkeit)
// lampe = Licht im Zimmer, stoffe = mittlere Helligkeit aller Vorhänge des Hauses, an = Anteil des Fensters am Bildpunkt
void fenster(inout Flaeche f, vec2 p, vec2 h, bool bogen, int art, vec3 wand, vec3 rahmen, float wohn, float stoffe, float zuf, vec3 zimmer, vec3 lampe, float an, Blick b) {
	if (an <= 0.0) { return; }
	Flaeche m = f;
	if (b.fern > 0.0) {
		float glas = (1.0 - (art > 0 ? 0.155 : 0.10) / h.x) * (1.0 - (art == 3 ? 0.13 : 0.10) / h.y);
		m = aus_der_ferne(wand, f.hoehe, h, LAIBUNG, mix(rahmen, GLAS + vec3(1.0, 0.97, 0.90) * stoffe, glas), (vec3(0.054, 0.052, 0.050) * stadtlicht.x + vec3(0.49, 0.475, 0.46) * lampe) * glas, glas, mix(0.42, 0.045, glas), b);
		if (b.fern >= 1.0) { f = ueber(f, m, an); return; }
	}
	vec2 q = p - b.sicht * LAIBUNG;
	float e = -offen(q, h, bogen);
	Flaeche g;
	if (e < 0.0) {
		g = laibung(wand, f.hoehe, p, h, bogen, LAIBUNG, b);
	} else {
		vec2 zu;
		float d = holz(q, h, e, art, zu);
		float fuge = 1.0 - 0.45 * b.nah * (1.0 - smoothstep(0.002, 0.005 + b.fw, abs(e - 0.045))); // zwischen Blendrahmen und Flügel
		g = Flaeche(rahmen * fuge, vec3(0.0), vec3(zu * 0.8 * b.nah * (1.0 - smoothstep(0.006, 0.020, -d)), 1.0), 0.0, f.hoehe, besonnt(q, LAIBUNG, h, bogen, b), 0.8, 0.42);
		// Hinter dem Glas: Vorhang mit dem Schatten der Laibung, dahinter das Zimmer
		vec2 k = q - b.sicht * 0.07;
		vec4 stoff_v = vorhang(k, h, wohn, zuf, b);
		vec2 s = vec2((q.x + (zuf - 0.5) * 1.4) * (zuf > 0.5 ? -1.0 : 1.0), q.y + zimmer.y);
		vec3 o = zimmerwand(s, zuf > 0.5 ? b.sicht * vec2(-1.0, 1.0) : b.sicht, WOHNUNG);
		vec3 bild = textureGrad(raum_wohnungen, vec3(o.xy, zimmer.x), b.px * o.z / WOHNUNG.xz, b.py * o.z / WOHNUNG.xz).rgb * (zimmer.z * stadtlicht.x + lampe);
		Flaeche s0 = Flaeche(GLAS + stoff_v.rgb * stoff_v.a * 0.8, bild * (1.0 - stoff_v.a) + stoff_v.rgb * stoff_v.a * lampe * 0.32, vec3(0.0, 0.0, 1.0), 1.0, f.hoehe, besonnt(k, LAIBUNG + 0.07, h, bogen, b), 1.0, 0.045);
		g = ueber(g, s0, smoothstep(-b.fw, b.fw, d));
	}
	f = ueber(f, ueber(g, m, b.fern), an);
}

// Rollladen aus Kunststoff vor dem Fenster, von oben herab bis zur Höhe unten
void rollladen(inout Flaeche f, vec2 p, vec2 h, float unten, Blick b) {
	const float T = 0.09;
	vec2 q = p - b.sicht * T;
	if (offen(p, h, false) > 0.0 || offen(q, h, false) > 0.0) { return; }
	float x = fract(q.y / 0.045), fein = 1.0 - smoothstep(0.006, 0.016, b.fw);
	f = ueber(f, Flaeche(vec3(0.55, 0.54, 0.51) * mix(0.92, mix(0.45, 1.0, smoothstep(0.0, 0.14, x)), fein), vec3(0.0), vec3(0.0, (x - 0.45) * 0.8 * fein, 1.0), 0.0, f.hoehe, besonnt(q, T, h, false, b), 0.85, 0.6), smoothstep(-b.fw, b.fw, q.y - unten));
}

// Hinter welchem Fenster brennt Licht? los = Zufallswert, anteil = so viele, gross = Fenster je Bildpunkt: Decken mehrere einen
// einzigen, zählt nur noch der Durchschnitt
float brennt(float los, float anteil, float gross) { return mix(step(1.0 - anteil, los), anteil, smoothstep(0.45, 1.1, gross)); }
vec3 lampenfarbe(float los) { return mix(WARM, vec3(1.0, 0.86, 0.68), fract(los * 53.0)) * (0.65 + 0.7 * fract(los * 17.0)); }
// Licht im Laden und in der Auslage. Tagsüber brennen alle Lampen, fallen aber kaum auf.
vec3 ladenlicht(float los) { return vec3(0.42 * stadtlicht.x) + mix(vec3(0.28), vec3(1.0, 0.86, 0.68) * 5.0, stadtlicht.y) * step(1.0 - stadtlicht.w, fract(los * 37.0)); }

// Schaufenster mit Ladentür. p = Meter ab der Mitte des Feldes und ab dem Gehweg, h = halbe Breite und Höhe, mitte = Lage der Ladenmitte,
// breit = Breite des Ladens, tuer = 0 keine, sonst links (-1) oder rechts (1)
void schaufenster(inout Flaeche f, vec2 p, vec2 h, float mitte, float breit, int laden, vec3 licht, float tuer, vec3 rahmen, vec3 wand, float zuf, float an, Blick b) {
	const float T = 0.14;
	if (an <= 0.0) { return; }
	Flaeche m = f;
	if (b.fern > 0.0) {
		m = aus_der_ferne(wand, f.hoehe, h, T, rahmen * 0.13 + wand * 0.05 + vec3(0.050, 0.046, 0.042), vec3(0.095, 0.090, 0.084) * licht, 0.76, 0.12, b);
		if (b.fern >= 1.0) { f = ueber(f, m, an); return; }
	}
	vec2 p0 = p - vec2(0.0, h.y), q = p0 - b.sicht * T;
	float e = -offen(q, h, false);
	Flaeche g;
	if (e < 0.0) {
		g = laibung(wand, f.hoehe, p0, h, false, T, b);
	} else {
		float y = q.y + h.y; // Höhe über dem Gehweg
		float kaempfer = laden % 3 == 0 ? 2.45 : 9.0; // manche Läden haben ein Oberlicht
		float grenze = h.x - 1.05; // die Tür ist gut einen Meter breit
		bool in_tuer = tuer * q.x > grenze && tuer != 0.0;
		float x_tuer = q.x * tuer - grenze - 0.525;
		// Rahmen: außen, Oberlicht, neben der Tür und um den Türflügel
		float d = min(e - 0.05, abs(y - kaempfer) - 0.03);
		if (tuer != 0.0) { d = min(d, abs(q.x * tuer - grenze) - 0.035); }
		if (in_tuer) {
			d = min(d, abs(y - 2.30) - 0.035);
			if (y < 2.30) { d = min(d, max(y - 0.14, -1.0)); d = min(d, 0.49 - 0.07 - abs(x_tuer)); }
		} else {
			d = min(d, y - 0.30); // Brüstung
		}
		float sonne_q = besonnt(q, T, h, false, b);
		g = Flaeche(rahmen, vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, sonne_q, 0.85, 0.38);
		if (!in_tuer && y < 0.27) { g.farbe = wand * 0.55; g.rau = 0.5; g.ao = 0.8; }
		if (in_tuer && y < 2.30) { // Griffstange
			float stange = kasten(vec2(x_tuer * tuer + 0.36, y - 1.15), vec2(0.016, 0.32), b.fw);
			g = ueber(g, Flaeche(vec3(0.42), vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, sonne_q, 1.0, 0.25), stange);
			d = mix(d, -1.0, stange);
		}
		// Durch das Glas: Laden, davor das Podest und die Auslage
		vec2 mal = vec2(LADEN.x / breit, 1.0);
		vec3 o = zimmerwand(vec2(q.x - mitte, y) * mal, b.sicht * mal, LADEN);
		vec3 bild = textureGrad(raum_laeden, vec3(o.xy, float(laden)), b.px * o.z * mal / LADEN.xz, b.py * o.z * mal / LADEN.xz).rgb * LICHT_LADEN * (0.8 + 0.5 * zuf) * licht;
		vec3 matt = vec3(0.0);
		float sonne_g = 0.0;
		if (!in_tuer) {
			const vec3 PODEST[4] = {vec3(0.62, 0.60, 0.56), vec3(0.42, 0.29, 0.18), vec3(0.20, 0.18, 0.17), vec3(0.55, 0.45, 0.33)};
			vec2 feld = tuer == 0.0 ? vec2(0.0, h.x) : vec2(-tuer * 0.525, h.x - 0.525);
			vec3 brett = PODEST[(laden * 7) % 4];
			float t = b.sicht.y > 0.001 ? (y - 0.30) / b.sicht.y : 99.0; // Tiefe, in der der Blick auf das Podest trifft
			if (t < 1.1) {
				bild = brett * licht * LICHT_WARE * (0.75 + 0.25 * smoothstep(0.0, 0.5, abs(t - 0.55)));
				matt = brett * 0.55;
				sonne_g = besonnt(q - b.sicht * t, T + t, h, false, b);
			}
			float klein = clamp(feld.y / 1.65, 0.5, 1.0);
			vec2 w = (q - b.sicht * 0.55 + vec2(-feld.x, h.y - 0.30)) / klein;
			if (t > 0.45 && abs(w.x) < 1.65 && w.y < 2.2 && w.y > 0.0) {
				float seite = fract(zuf * 13.0) > 0.5 ? -1.0 : 1.0;
				vec4 ware = textureGrad(raum_auslagen, vec3(0.5 + seite * w.x / 3.3, 1.0 - w.y / 2.2, float(laden)), b.px / (klein * vec2(3.3, 2.2)), b.py / (klein * vec2(3.3, 2.2)));
				bild = mix(bild, vec3(0.0), ware.a) + ware.rgb * licht * LICHT_WARE;
				matt = matt * (1.0 - ware.a) + ware.rgb * 0.55;
				sonne_g = mix(sonne_g, besonnt(q - b.sicht * 0.55, T + 0.55, h, false, b), ware.a);
			}
		} else { // Öffnungszeiten an der Tür
			float zettel = kasten(vec2(x_tuer * tuer - 0.20, y - 1.52), vec2(0.075, 0.11), b.fw);
			matt = vec3(0.62) * zettel * (0.6 + 0.4 * step(0.4, fract(y * 42.0)));
			bild *= 1.0 - zettel;
			sonne_g = sonne_q;
		}
		Flaeche s0 = Flaeche(GLAS + matt, bild, vec3(0.0, 0.0, 1.0), 1.0, f.hoehe, sonne_g, 1.0, 0.04);
		g = ueber(g, s0, smoothstep(-b.fw, b.fw, d));
	}
	f = ueber(f, ueber(g, m, b.fern), an);
}

// Haustür: Rahmen, Oberlicht, Füllungen, Klinke, eine Stufe davor. h = halbe Maße, p ab der Mitte
void haustuer(inout Flaeche f, vec2 p, vec2 h, vec3 farbe, vec3 wand, float an, Blick b) {
	const float T = 0.24;
	if (an <= 0.0) { return; }
	vec2 q = p - b.sicht * T;
	Flaeche g;
	if (offen(q, h, false) > 0.0) {
		g = laibung(wand, f.hoehe, p, h, false, T, b);
	} else {
		float e = -offen(q, h, false), y = q.y + h.y, sonne_q = besonnt(q, T, h, false, b);
		g = Flaeche(farbe, vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, sonne_q, 0.75, 0.45);
		if (y > h.y * 2.0 - 0.42) { // Oberlicht
			float d = min(e - 0.05, y - h.y * 2.0 + 0.36);
			g = ueber(g, Flaeche(GLAS * 1.5, vec3(0.03, 0.026, 0.02) * stadtlicht.x + WARM * 0.45 * stadtlicht.y, vec3(0.0, 0.0, 1.0), 1.0, f.hoehe, sonne_q, 1.0, 0.05), smoothstep(-b.fw, b.fw, d));
		} else {
			float oben = h.y * 2.0 - 0.42;
			// drei Füllungen übereinander, zwei nebeneinander
			vec2 m = vec2(abs(q.x) - h.x * 0.46, y < 0.80 ? y - 0.46 : (y < 1.42 ? y - 1.11 : y - (1.42 + oben) * 0.5));
			vec2 hf = vec2(h.x * 0.29, y < 0.80 ? 0.26 : (y < 1.42 ? 0.24 : (oben - 1.42) * 0.5 - 0.08));
			vec2 a = abs(m) - hf;
			float r = max(a.x, a.y);
			float phase = (1.0 - smoothstep(0.012, 0.028, abs(r + 0.02))) * b.nah;
			vec2 nach = a.x > a.y ? vec2(sign(m.x) * sign(q.x), 0.0) : vec2(0.0, sign(m.y));
			g.n = vec3(-nach * phase * 0.6 * sign(r + 0.02), 1.0);
			g.farbe *= (1.0 - 0.45 * (1.0 - smoothstep(0.002, 0.006 + b.fw, abs(r)))) * (1.0 - 0.5 * (1.0 - smoothstep(0.003, 0.006 + b.fw, e))) * mix(1.0, 0.75, 1.0 - smoothstep(0.05, 0.35, y));
			float klinke = max(kasten(vec2(q.x - h.x * 0.80, y - 1.08), vec2(0.020, 0.085), b.fw), kasten(vec2(q.x - h.x * 0.80 + 0.05, y - 1.10), vec2(0.06, 0.012), b.fw));
			g = ueber(g, Flaeche(vec3(0.55, 0.44, 0.24), vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, sonne_q, 1.0, 0.25), klinke);
		}
	}
	f = ueber(f, g, an);
}

// Laubengang hinter Bögen: Pfeiler, Boden, Decke und eine Rückwand mit Schaufenstern. p ab der Mitte des Feldes, w = halbe Breite des Bogens
void arkade(inout Flaeche f, vec2 p, float w, float pitch, float feld, vec3 wand, int laden, Blick b) {
	const float T = 0.62, HINTEN = 3.5, DECKE = 3.95;
	vec2 h = vec2(w, 1.8), p0 = p - vec2(0.0, 1.8);
	float an = 1.0 - smoothstep(-b.fw, b.fw, offen(p0, h, true));
	if (b.fern > 0.0) { an = mix(an, raster(p0, h, vec2(pitch, EINZELN), 1.2 * (abs(b.px) + abs(b.py))) * 0.93, b.fern); }
	if (an <= 0.0) { return; }
	Flaeche g, fern = f;
	if (b.fern > 0.0) {
		fern = aus_der_ferne(wand, f.hoehe, h, T, wand * 0.36 + vec3(0.03), vec3(0.016, 0.015, 0.013) * stadtlicht.x + vec3(0.15, 0.115, 0.075) * stadtlicht.y, 0.25, 0.6, b);
		fern.ao = 0.45;
		if (b.fern >= 1.0) { f = ueber(f, fern, an); return; }
	}
	if (bogenabstand(p - b.sicht * T, w, -9.0, 3.6) > 0.0) {
		g = laibung(wand, f.hoehe, p0, h, true, T, b);
	} else {
		float boden = b.sicht.y > 0.0001 ? p.y / b.sicht.y : 99.0, decke = b.sicht.y < -0.0001 ? (p.y - DECKE) / b.sicht.y : 99.0;
		float t = min(HINTEN, min(boden, decke));
		vec2 r = p - b.sicht * t;
		// Durch welchen Bogen fällt hier die Sonne herein?
		vec2 s = r + b.licht.xy * t, s2 = r + b.licht.xy * (t - T);
		float m = floor(s.x / pitch + 0.5) * pitch;
		float hell = b.licht.z * (1.0 - smoothstep(-0.02, 0.02, max(bogenabstand(s - vec2(m, 0.0), w, -9.0, 3.6), bogenabstand(s2 - vec2(m, 0.0), w, -9.0, 3.6))));
		float ao = mix(0.62, 0.30, clamp(t / HINTEN, 0.0, 1.0));
		if (t == boden) {
			vec2 q = vec2(r.x, t);
			Stoff platte = stoff(q, PLATTEN, vec2(b.px.x, b.px.y / max(b.sicht.y, 0.05)), vec2(b.py.x, b.py.y / max(b.sicht.y, 0.05)));
			g = Flaeche(vec3(0.30, 0.285, 0.265) * platte.farbe, vec3(0.0), vec3(0.0, 1.0, 0.0), 0.0, f.hoehe, hell, ao * platte.ao, platte.rau);
		} else if (t == decke) {
			g = Flaeche(wand * 0.95, vec3(0.0), vec3(0.0, -1.0, 0.0), 0.0, f.hoehe, 0.0, ao, 0.95);
			float lampe = 1.0 - smoothstep(0.10, 0.12 + b.fw, length(vec2(mod(r.x + pitch * 0.5, pitch) - pitch * 0.5, t - 2.0)));
			g.glut = vec3(1.0, 0.86, 0.62) * (0.9 + 5.0 * stadtlicht.y) * lampe;
		} else {
			g = Flaeche(wand * 0.92, vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, hell, ao, 0.95);
			float n = floor(r.x / pitch + 0.5), nr = feld + n;
			Blick hinten = b;
			hinten.licht.z = 0.0;
			int l = (laden + int(floor(nr * 0.5)) * 5 + 160) % 16;
			vec2 mass = vec2(pitch * 0.5 - 0.28, 1.52), ort = r - vec2(n * pitch, 0.02);
			schaufenster(g, ort, mass, mod(nr, 2.0) < 0.5 ? pitch * 0.5 : -pitch * 0.5, pitch * 2.0, l, ladenlicht(zufall(vec2(floor(nr * 0.5), haus * 61.0))), mod(nr, 2.0) < 0.5 ? 0.0 : 1.0, vec3(0.05), wand * 0.8, zufall(vec2(nr, haus * 97.0)), 1.0 - smoothstep(-b.fw, b.fw, offen(ort - vec2(0.0, mass.y), mass, false)), hinten);
			g.farbe *= mix(0.55, 1.0, max(g.glas * 0.6, hell));
		}
		if (stadtlicht.y > 0.0) { // abends leuchtet in jedem Feld eine Lampe an der Decke
			vec3 zur = vec3(r.x - (floor(r.x / pitch + 0.5)) * pitch, r.y - DECKE + 0.3, t - 2.0);
			g.glut += g.farbe * WARM * stadtlicht.y * 0.9 / (0.6 + dot(zur, zur) * 0.45) * (1.0 - 0.9 * g.glas);
		}
	}
	f = ueber(f, ueber(g, fern, b.fern), an);
}

// Schriftzug eines Ladens, p = Meter ab der Mitte, breit = Breite des Bildes. 1 auf den Buchstaben
float schriftzug(vec2 p, float breit, int laden, Blick b) {
	vec2 mass = vec2(breit, breit * 0.125), o = p / mass;
	if (max(abs(o.x), abs(o.y)) > 0.5) { return 0.0; }
	float s = textureGrad(raum_schilder, vec3(0.5 + o.x, 0.5 - o.y, float(laden)), b.px / mass, b.py / mass).r;
	float weich = clamp(b.fw * 60.0 / breit, 0.06, 0.5);
	return smoothstep(0.5 - weich, 0.5 + weich, s);
}

void fragment() {
	float L = UV2.x, H = UV2.y, u = UV.x, v = UV.y;
	vec2 px = dFdx(UV), py = dFdy(UV), fwv = abs(px) + abs(py);
	float fw = clamp(max(fwv.x, fwv.y) * 0.6, 0.003, 0.6);
	float nah = 1.0 - smoothstep(0.02, 0.09, fw);
	vec2 punkt = clamp(fwv * 1.2, 0.004, 40.0); // so viel Wand deckt ein Bildpunkt ab
	float fern = smoothstep(0.30, 0.65, max(punkt.x, punkt.y));
	bool laden = typ == 2 || typ == 4;
	Stoff werk = stoff(UV + vec2(haus * 37.0, haus * 11.0), PUTZ);
	float fk = max(fw * 2.4, 0.012), m1 = 0.0;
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
	putz = mix(putz, vec3(dot(putz, vec3(0.30, 0.59, 0.11))), 0.20);
	putz *= 0.76 - 0.16 * smoothstep(0.45, 0.95, dot(putz, vec3(0.30, 0.59, 0.11))); // Kalkweiß ist nie so hell wie Papier
	vec3 glatt = putz; // ohne Flecken, für Laibungen
	putz *= mix(vec3(1.0), werk.farbe, 0.6);
	putz *= 0.86 + 0.20 * rauschen(UV * vec2(0.33, 0.21) + haus * 90.0);
	putz *= 1.0 - 0.10 * smoothstep(0.55, 0.95, rauschen(vec2(u * 5.3 + haus * 70.0, v * 0.22))) * rauschen(vec2(u * 0.7 + haus * 30.0, v * 0.35)); // Regenfahnen
	putz *= mix(0.80, 1.0, smoothstep(0.1, 1.6, v + 0.5 * rauschen(vec2(u * 1.3, haus * 20.0)))); // Spritzwasser am Sockel
	Flaeche f = Flaeche(putz, vec3(0.0), werk.relief, 0.0, 0.0, 1.0, werk.ao, clamp(werk.rau + 0.15, 0.6, 0.97));

	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 entlang = normalize(cross(vec3(0.0, 1.0, 0.0), nw) + vec3(0.00001, 0.0, 0.0)), hinauf = cross(nw, entlang);
	vec2 scheibe = floor(UV / vec2(1.7, 3.25)); // jede Scheibe spiegelt etwas anders
	if (ist(128) && typ > 0) {
		// Lisenen: helle Felder zwischen tiefen Streifen, oben ein Fries
		float feld = L / max(floor(L / 2.3 + 0.5), 1.0);
		float rand = (0.5 - abs(fract(u / feld) - 0.5)) * feld;
		float oben = v - oberkante(u, kante, kante_rechts);
		float mitte = step(0.6, v) * (1.0 - smoothstep(-fw, fw, oben + 2.3));
		m1 = (1.0 - smoothstep(-fw, fw, rand - 0.17)) * mitte;
		f.farbe = mix(f.farbe, putz * 0.8, m1);
		f.ao = mix(f.ao, 0.55, m1);
		f.hoehe = -0.05 * (1.0 - smoothstep(-fk, fk, rand - 0.17)) * mitte;
		f.farbe = mix(f.farbe, mix(putz, srgb(vec3(0.45, 0.55, 0.50)), 0.65), kasten(vec2(0.0, oben + 1.1), vec2(1.0, 0.55), fw));
		f.farbe *= 1.0 - 0.4 * (kasten(vec2(0.0, oben + 1.72), vec2(1.0, 0.05), fw) + kasten(vec2(0.0, oben + 0.50), vec2(1.0, 0.05), fw));
	} else if (typ > 0) {
		vec3 blick = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float sn = dot(sonne, nw);
		Blick b = Blick(vec2(dot(blick, entlang), blick.y) / max(dot(blick, nw), 0.12), vec3(vec2(dot(sonne, entlang), sonne.y) / max(sn, 0.10), smoothstep(0.0, 0.12, sn)), px, py, fw, nah, fern);
		vec3 hell = rahmung.a > 0.5 ? srgb(rahmung.rgb) * 0.80 : mix(putz, vec3(0.74, 0.715, 0.66), 0.72);

		// Sockel aus Stein
		m1 = 1.0 - smoothstep(-fw, fw, v - 0.55);
		if (m1 > 0.0) {
			Stoff stein = stoff(UV + haus * 50.0, STEIN, px, py);
			f = ueber(f, Flaeche(glatt * vec3(0.62, 0.61, 0.62) * stein.farbe, vec3(0.0), stein.relief, 0.0, f.hoehe, 1.0, stein.ao, 0.85), m1);
		}
		f.hoehe = max(f.hoehe, 0.025 * (1.0 - smoothstep(-0.03 - fk, 0.0, v - 0.55)));
		f.farbe *= 1.0 - 0.12 * (1.0 - smoothstep(0.55, 1.3, v)) * step(0.55, v);
		// Ecken mit Quadern oder Putzstreifen
		if ((ist(1) || ist(2)) && v > 0.55 && L > 5.0) {
			float rand = min(u, L - u);
			float breit = ist(2) ? 0.55 : (mod(floor(v / 0.5), 2.0) < 0.5 ? 0.75 : 0.45);
			f.farbe = mix(f.farbe, hell, 1.0 - smoothstep(-fw, fw, rand - breit));
			f.hoehe = max(f.hoehe, 0.03 * (1.0 - smoothstep(-fk, fk, rand - breit)));
			if (ist(1)) { f.farbe *= 1.0 - 0.20 * kasten(vec2(rand - breit * 0.5, (fract(v / 0.5) - 0.5) * 0.5 - 0.235), vec2(breit * 0.5, 0.018), fw) * nah; }
		}
		float rohr = haus > 0.5 ? L - 0.20 : 0.20, vor = u + b.sicht.x * 0.07; // Fallrohr, 7 cm vor der Wand
		if (v > eg - 0.22 && typ != 5) {
			// Gesims über dem Erdgeschoss mit Schattenkante
			f.farbe = mix(f.farbe, hell, streifen(v - eg + 0.02, 0.13, punkt.y));
			f.hoehe = max(f.hoehe, 0.06 * kasten(vec2(0.0, v - eg + 0.02), vec2(1.0, 0.12), max(fk, 0.03)));
			f.sonne *= 1.0 - 0.9 * streifen(v - eg + 0.18, 0.035, punkt.y);
			f.ao *= 1.0 - 0.3 * streifen(v - eg + 0.18, 0.035, punkt.y);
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
					vec2 p = vec2(u, v) - m, zelle = vec2(pitch, gesch);
					float zuf = zufall(vec2(sp, st) + floor(haus * 997.0));
					scheibe = vec2(sp * 2.0 + step(0.0, p.x), st);
					if (laeden > 0 && typ != 6 && !giebel && pitch > 2.0 * h.x + 1.15) {
						const vec3 LAEDEN[3] = {vec3(0.353, 0.459, 0.376), vec3(0.490, 0.373, 0.298), vec3(0.557, 0.231, 0.204)};
						vec2 a = vec2(abs(p.x) - h.x - 0.36, p.y);
						m1 = min(raster(p - vec2(h.x + 0.36, 0.0), vec2(0.25, h.y + 0.04), zelle, punkt) + raster(p + vec2(h.x + 0.36, 0.0), vec2(0.25, h.y + 0.04), zelle, punkt), 1.0);
						float lamelle = fract(v * 16.0), feld = kasten(vec2(a.x, abs(a.y) - h.y * 0.5), vec2(0.195, h.y * 0.5 - 0.06), fw) * (1.0 - smoothstep(0.008, 0.024, fw));
						Flaeche l = Flaeche(srgb(LAEDEN[laeden - 1]) * mix(1.0, mix(0.55, 1.0, smoothstep(0.0, 0.35, lamelle)), feld), vec3(0.0), vec3(0.0, -0.55 * feld * step(0.2, lamelle), 1.0), 0.0, f.hoehe, 1.0, 1.0, 0.6);
						f.sonne *= 1.0 - b.licht.z * kasten(a + b.licht.xy * 0.04 * vec2(sign(p.x), 1.0), vec2(0.25, h.y + 0.04), max(fw, 0.012)) * (1.0 - m1);
						f = ueber(f, l, m1);
						f.hoehe = max(f.hoehe, 0.035 * kasten(a, vec2(0.235, h.y + 0.025), fk));
					}
					// Putzrahmen, Verdachung im ersten Stock, Sohlbank mit Schatten
					if (rahmung.a > 0.5) {
						f.farbe = mix(f.farbe, hell, bogen ? bogenfeld(p, h.x + 0.17, -h.y, h.y + 0.17, fw) : raster(p, h + 0.14, zelle, punkt));
						f.hoehe = max(f.hoehe, 0.025 * (bogen ? bogenfeld(p, h.x + 0.16, -h.y, h.y + 0.16, fk) : kasten(p, h + 0.13, fk)));
					}
					if (ist(4) && !giebel && !bogen && (st < 0.5 || etagen < 3.5 && st < 1.5)) {
						f.farbe = mix(f.farbe, hell, raster(p - vec2(0.0, h.y + 0.30), vec2(h.x + 0.26, 0.07), vec2(pitch, EINZELN), punkt));
						f.hoehe = max(f.hoehe, 0.05 * kasten(p - vec2(0.0, h.y + 0.30), vec2(h.x + 0.25, 0.06), max(fk, 0.02)));
						f.sonne *= 1.0 - 0.9 * raster(p - vec2(0.0, h.y + 0.19), vec2(h.x + 0.24, 0.04), vec2(pitch, EINZELN), punkt);
					}
					f.farbe = mix(f.farbe, hell, raster(p + vec2(0.0, h.y + 0.07), vec2(h.x + 0.18, 0.065), zelle, punkt));
					f.hoehe = max(f.hoehe, 0.045 * kasten(p + vec2(0.0, h.y + 0.07), vec2(h.x + 0.17, 0.055), max(fk, 0.02)));
					f.sonne *= 1.0 - 0.9 * raster(p + vec2(0.0, h.y + 0.17), vec2(h.x + 0.16, 0.035), zelle, punkt);
					f.farbe *= 1.0 - 0.20 * kasten(p + vec2(0.0, h.y + 0.75), vec2(h.x + 0.10, 0.60), 0.1) * smoothstep(0.35, 0.75, rauschen(vec2(u * 6.0 + haus * 40.0, v * 0.3))); // Schmutzfahnen
					vec3 rahmen = ist(8) ? srgb(vec3(0.36, 0.28, 0.23)) : (typ == 3 ? vec3(0.62, 0.62, 0.60) : vec3(0.74, 0.73, 0.69));
					float wohn = zufall(vec2(floor(sp / 2.0) + 17.0, st) + floor(haus * 713.0));
					bool buero = typ == 3 && haus > 0.6;
					// Zwei Fenster nebeneinander gehören meist zum selben Zimmer. In Büros brennt auch tagsüber Licht, abends seltener.
					float zusammen = floor((sp + step(0.5, haus)) / 2.0);
					float los = fract(zuf * 5.0) < 0.75 ? zufall(vec2(zusammen + 41.0, st) + floor(haus * 619.0)) : fract(zuf * 91.0);
					float hell_an = brennt(los, buero ? mix(0.2, stadtlicht.z * 0.55, stadtlicht.y) : stadtlicht.z, max(punkt.x / pitch, punkt.y / gesch));
					vec3 lampe = hell_an * mix(vec3(0.34), lampenfarbe(los) * (buero ? vec3(1.3, 1.6, 2.1) : vec3(1.7)), stadtlicht.y);
					vec3 zimmer = vec3(buero ? 4.0 : mod(floor(wohn * 97.0), 8.0), m.y - eg - st * gesch - 0.12, LICHT_ZIMMER * (0.6 + 0.8 * fract(zuf * 7.0)));
					int art = giebel ? 1 : (typ == 3 ? 1 : (fract(haus * 23.0) < 0.45 ? 2 : (fract(haus * 23.0) < 0.75 ? 3 : 1)));
					float an = raster(p, h, zelle, punkt);
					if (bogen) { an = mix(bogenfeld(p, h.x, -h.y, h.y, fw), an * 0.93, fern); }
					fenster(f, p, h, bogen, art, glatt, rahmen, buero ? wohn * 0.3 + (wohn > 0.8 ? 0.55 : 0.0) : wohn, typ != 3 ? 0.165 : (buero ? 0.065 : 0.22), zuf, zimmer, lampe, an, b);
					if (fern < 1.0 && typ == 3 && !buero && fract(zuf * 31.0) < 0.35) { rollladen(f, p, h, h.y * (1.0 - 2.0 * fract(zuf * 57.0)), b); }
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
			scheibe = vec2(sp, 0.0);
			int gewerbe = int(floor(zufall(vec2(3.0, 11.0) + floor(haus * 577.0)) * 15.99));
			if (typ == 4) {
				float w = pitch * 0.5 - 0.72;
				m1 = bogenfeld(p, w + 0.24, 0.0, 3.86, fw);
				f.farbe = mix(f.farbe, hell, m1);
				f.hoehe = max(f.hoehe, 0.03 * bogenfeld(p, w + 0.23, 0.0, 3.85, fk));
				arkade(f, p, w, pitch, sp, glatt, gewerbe, b);
			} else if (typ == 2) {
				// Zwei Felder gehören zu einem Laden, eines davon hat die Tür
				float paar = floor(sp / 2.0), felder = min(2.0, n - paar * 2.0), nr = sp - paar * 2.0;
				float los = zufall(vec2(paar, 5.0) + floor(haus * 331.0));
				int l = (gewerbe + int(paar) * 5) % 16;
				const vec3 FARBEN[6] = {vec3(0.17, 0.22, 0.20), vec3(0.36, 0.15, 0.13), vec3(0.15, 0.19, 0.27), vec3(0.14, 0.14, 0.15), vec3(0.60, 0.50, 0.34), vec3(0.80, 0.78, 0.72)};
				vec3 brett = srgb(FARBEN[int(floor(los * 5.99))]);
				vec3 rahmen = los < 0.6 ? vec3(0.045, 0.045, 0.048) : brett * 0.8 + 0.01;
				float tuer = nr == (fract(los * 7.0) < 0.5 ? 0.0 : felder - 1.0) ? (fract(los * 19.0) < 0.5 ? -1.0 : 1.0) : 0.0;
				vec2 mass = vec2(pitch * 0.5 - 0.30, 1.59);
				float an = raster(p - vec2(0.0, mass.y), mass, vec2(pitch, EINZELN), punkt);
				schaufenster(f, p, mass, felder < 1.5 ? 0.0 : (nr < 0.5 ? pitch * 0.5 : -pitch * 0.5), pitch * 2.0, l, ladenlicht(los), pitch > 2.3 ? tuer : 0.0, rahmen, glatt * 0.9, zuf, an, b);
				// Schild: gestrichenes Brett oder einzelne Buchstaben auf dem Putz
				vec2 t = vec2(u - (paar * 2.0 + felder * 0.5) * pitch, v - 3.60);
				float breit = min(felder * pitch - 0.5, 6.4), zug = min(breit - 0.2, 3.9);
				bool mit_brett = fract(los * 43.0) < 0.55;
				if (mit_brett) {
					m1 = raster(t, vec2(breit * 0.5, 0.27), vec2(EINZELN), punkt);
					f = ueber(f, Flaeche(brett, vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, 1.0, 1.0, 0.5), m1);
					f.hoehe = max(f.hoehe, 0.04 * kasten(t, vec2(breit * 0.5 - 0.015, 0.255), fk));
					f.sonne *= 1.0 - 0.9 * raster(t + vec2(0.0, 0.31), vec2(breit * 0.5, 0.04), vec2(EINZELN), punkt);
				}
				float dick = mit_brett ? 0.012 : 0.03;
				vec3 lack = mit_brett ? (dot(brett, vec3(0.3, 0.6, 0.1)) > 0.12 ? vec3(0.05, 0.045, 0.045) : vec3(0.72, 0.66, 0.50)) : (dot(glatt, vec3(0.3, 0.6, 0.1)) > 0.16 ? vec3(0.06, 0.055, 0.05) : vec3(0.74, 0.70, 0.60));
				f.sonne *= 1.0 - 0.85 * b.licht.z * schriftzug(t + b.licht.xy * dick, zug, l, b);
				float schrift = schriftzug(t, zug, l, b);
				f = ueber(f, Flaeche(lack, mit_brett || fract(los * 91.0) < 0.4 ? vec3(0.0) : vec3(1.0, 0.88, 0.70) * 1.3 * stadtlicht.y, vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, 1.0, 1.0, 0.4), schrift);
			} else if (ist(16) && L > 7.0 && pitch > 2.0 && abs(sp - floor(n * 0.5)) < 0.5) {
				// Hofeinfahrt: Korbbogen mit zweiflügeligem Holztor
				float w = min(1.35, pitch * 0.5 - 0.22), oben = min(3.15, eg - 0.55);
				vec2 h = vec2(w, oben * 0.5), p0 = p - vec2(0.0, oben * 0.5), q = p0 - b.sicht * 0.30;
				f.farbe = mix(f.farbe, hell, bogenfeld(p, w + 0.18, 0.0, oben + 0.18, fw));
				f.hoehe = max(f.hoehe, 0.03 * bogenfeld(p, w + 0.17, 0.0, oben + 0.17, fk));
				m1 = 1.0 - smoothstep(-fw, fw, offen(p0, h, true));
				if (m1 > 0.0) {
					Flaeche g;
					if (offen(q, h, true) > 0.0) {
						g = laibung(glatt, f.hoehe, p0, h, true, 0.30, b);
					} else {
						Stoff bretter = stoff(vec2(q.y, q.x), HOLZ, px.yx, py.yx);
						vec3 ton = srgb(haus > 0.5 ? vec3(0.42, 0.30, 0.21) : vec3(0.29, 0.36, 0.32)) * bretter.farbe;
						ton *= 1.0 - 0.6 * (1.0 - smoothstep(0.010, 0.014 + fw, abs(q.x)));
						float band = kasten(vec2(abs(q.x) - w * 0.62, abs(q.y - 0.05) - oben * 0.26), vec2(w * 0.36, 0.028), fw); // Beschläge
						g = Flaeche(mix(ton, vec3(0.03), band), vec3(0.0), vec3(bretter.relief.y, bretter.relief.x, bretter.relief.z), 0.0, f.hoehe, besonnt(q, 0.30, h, true, b), 0.75 * bretter.ao, mix(0.75, 0.45, band));
					}
					f = ueber(f, g, m1);
				}
			} else if (ist(32) && pitch > 1.8) {
				// Rundbögen: in der Mitte die Tür, daneben Fenster mit Brüstung
				float w = clamp(pitch * 0.5 - 0.50, 0.42, 1.40), oben = min(eg - 0.55, 2.0 * w + 2.2);
				float unten = abs(sp - floor(n * 0.5)) < 0.5 ? 0.05 : 0.95;
				f.farbe = mix(f.farbe, hell, bogenfeld(p, w + 0.22, unten - 0.12, oben + 0.22, fw));
				f.hoehe = max(f.hoehe, 0.03 * bogenfeld(p, w + 0.21, unten - 0.11, oben + 0.21, fk));
				vec2 h = vec2(w, (oben - unten) * 0.5), q = p - vec2(0.0, (oben + unten) * 0.5);
				float an = mix(bogenfeld(q, h.x, -h.y, h.y, fw), raster(q, h, vec2(pitch, EINZELN), punkt) * 0.9, fern);
				fenster(f, q, h, true, 2, glatt, ist(8) ? srgb(vec3(0.30, 0.25, 0.22)) : vec3(0.70, 0.69, 0.65), 0.1, 0.0, zuf, vec3(mod(floor(zuf * 77.0), 8.0), (oben + unten) * 0.5, LICHT_ZIMMER), brennt(fract(zuf * 61.0), stadtlicht.z * stadtlicht.y, punkt.x / pitch) * lampenfarbe(zuf) * 1.7, an, b);
			} else if (abs(sp - (ist(16) ? 0.0 : floor(n * 0.5))) < 0.5 && (L > 3.4 || fract(haus * 17.0 + L * 3.7) < 0.4)) {
				vec2 h = vec2(0.56, 1.20), q = p - vec2(0.0, 1.24);
				f.farbe = mix(f.farbe, hell, raster(q, h + 0.16, vec2(EINZELN), punkt));
				f.hoehe = max(f.hoehe, 0.03 * kasten(q, h + 0.15, fk));
				const vec3 TUER[5] = {vec3(0.40, 0.28, 0.20), vec3(0.24, 0.31, 0.28), vec3(0.30, 0.17, 0.13), vec3(0.22, 0.26, 0.33), vec3(0.48, 0.37, 0.27)};
				haustuer(f, q, h, srgb(typ == 6 ? vec3(0.17, 0.39, 0.29) : TUER[int(floor(haus * 4.99))]), glatt, raster(q, h, vec2(EINZELN), punkt), b);
				if (typ != 6) { // Klingelschild
					vec2 k = q - vec2(h.x + 0.30, 0.22);
					m1 = raster(k, vec2(0.075, 0.12), vec2(EINZELN), punkt);
					f = ueber(f, Flaeche(vec3(0.42) * (1.0 - 0.5 * nah * step(0.55, fract(k.y / 0.04)) * step(k.x, 0.02)), vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, 1.0, 1.0, 0.35), m1);
				}
			} else if (H > 2.9) {
				vec2 h = vec2(typ == 3 ? min(0.84, pitch * 0.40) : clamp(pitch * 0.20, 0.40, 0.60), min(0.85, eg * 0.23)), q = p - vec2(0.0, min(eg * 0.54, H - 1.25));
				if (typ == 6 && pitch > 2.0 * h.x + 1.0) {
					vec2 a = vec2(abs(q.x) - h.x - 0.30, q.y);
					f = ueber(f, Flaeche(srgb(vec3(0.17, 0.42, 0.31)) * mix(1.0, 0.8, step(0.42, fract(a.x / 0.12)) * nah), vec3(0.0), vec3(0.0, 0.0, 1.0), 0.0, f.hoehe, 1.0, 1.0, 0.6), raster(a, vec2(0.23, h.y + 0.05), vec2(EINZELN), punkt));
					f.hoehe = max(f.hoehe, 0.03 * kasten(a, vec2(0.215, h.y + 0.035), fk));
				}
				f.farbe = mix(f.farbe, hell, raster(q, h + (typ == 6 ? 0.04 : 0.13), vec2(pitch, EINZELN), punkt));
				f.hoehe = max(f.hoehe, 0.025 * kasten(q, h + (typ == 6 ? 0.03 : 0.12), fk));
				f.sonne *= 1.0 - 0.9 * raster(q + vec2(0.0, h.y + 0.17), vec2(h.x + 0.14, 0.035), vec2(pitch, EINZELN), punkt);
				float wohn = 0.24 + 0.75 * zufall(vec2(sp, 23.0) + floor(haus * 419.0)); // unten hängt immer etwas vor dem Fenster
				fenster(f, q, h, false, typ == 3 ? 1 : (fract(haus * 23.0) < 0.75 && fract(haus * 23.0) > 0.45 ? 3 : 1), glatt, ist(8) ? srgb(vec3(0.36, 0.28, 0.23)) : vec3(0.72, 0.71, 0.67), wohn, 0.21, zuf, vec3(mod(floor(zuf * 77.0), 8.0), min(eg * 0.54, H - 1.25) - 0.25, LICHT_ZIMMER), brennt(fract(zuf * 61.0), stadtlicht.z * stadtlicht.y, punkt.x / pitch) * lampenfarbe(zuf) * 1.7, raster(q, h, vec2(pitch, EINZELN), punkt), b);
			}
		}
		if (typ == 5 && L > 3.5 && H > 6.0) {
			float n = max(1.0, floor(L / 5.2));
			float pitch = L / n;
			vec2 p = vec2(mod(u, pitch) - pitch * 0.5, v);
			scheibe = vec2(floor(u / pitch), floor(v / 1.3));
			f.farbe = mix(f.farbe, hell * 0.86, bogenfeld(p, 1.08, 2.6, H - 1.6, fw));
			f.hoehe = max(f.hoehe, 0.04 * bogenfeld(p, 1.06, 2.62, H - 1.62, fk));
			vec2 h = vec2(0.8, (H - 4.8) * 0.5), p0 = p - vec2(0.0, (H + 1.0) * 0.5), q = p0 - b.sicht * 0.45;
			m1 = 1.0 - smoothstep(-fw, fw, offen(p0, h, true));
			if (m1 > 0.0) {
				Flaeche g;
				if (offen(q, h, true) > 0.0) {
					g = laibung(glatt, f.hoehe, p0, h, true, 0.45, b);
				} else { // Bleiverglasung
					vec2 raute = abs(fract(vec2(q.x + q.y, q.x - q.y) / 0.17) - 0.5) * 0.17;
					float blei = max((1.0 - smoothstep(0.004, 0.006 + fw, 0.085 - max(raute.x, raute.y))) * nah, 1.0 - smoothstep(0.02, 0.022 + fw, min(abs(q.x), abs(fract(q.y / 1.3) - 0.5) * 1.3)));
					g = Flaeche(mix(GLAS * vec3(1.3, 1.5, 1.4), vec3(0.03), blei), vec3(0.0), vec3(0.0, 0.0, 1.0), 1.0 - blei, f.hoehe, besonnt(q, 0.45, h, true, b), 0.9, 0.1);
				}
				f = ueber(f, g, m1);
			}
		}
		// Fallrohr aus Zink oder Kupfer mit seinem Schatten
		if (L > 6.0 && H > 5.0 && v < H + 0.4 && typ != 5) {
			float x = (vor - rohr) / 0.05, schelle = kasten(vec2(0.0, (fract(v / 1.9) - 0.5) * 1.9), vec2(1.0, 0.018), fw) * nah;
			f.sonne *= 1.0 - b.licht.z * streifen(u + b.licht.x * 0.07 - rohr, 0.05, punkt.x);
			m1 = streifen(vor - rohr, 0.05, punkt.x);
			vec3 blech = fract(haus * 71.0) < 0.35 ? vec3(0.13, 0.085, 0.06) : vec3(0.27, 0.28, 0.285);
			if (v < 1.1) { blech = vec3(0.10); } // unten ein Rohr aus Gusseisen
			x = clamp(x, -0.98, 0.98);
			f = ueber(f, Flaeche(blech * (1.0 - 0.35 * schelle), vec3(0.0), vec3(x, 0.0, sqrt(1.0 - x * x)), 0.0, 0.0, 1.0, 0.9, 0.45), m1);
		}
	}
	// Scheiben hängen nie ganz gerade im Rahmen und sind nicht ganz plan
	vec3 schief = vec3((vec2(zufall(scheibe + haus * 31.0), zufall(scheibe + haus * 57.0 + 3.0)) - 0.5) * 0.035 + (vec2(rauschen(UV * 1.9 + haus * 9.0), rauschen(UV * 1.6 + 5.0)) - 0.5) * 0.006, 1.0);
	vec3 n = normalize(mix(f.n, schief, f.glas));
	n_sonne = normalize((VIEW_MATRIX * vec4(kippen(n, 1.0, nw, entlang, hinauf), 0.0)).xyz);
	n = normalize(mix(vec3(0.0, 0.0, 1.0), n, smoothstep(0.2, 0.6, n.z))); // seitliche Normalen verträgt die Umgebungsverschattung nicht, sie sieht nur eine glatte Wand
	vec3 n_wand = normalize((VIEW_MATRIX * vec4(kippen(n, 1.0, nw, entlang, hinauf), 0.0)).xyz);
	NORMAL = normalize(mix(beule(VERTEX, n_wand, f.hoehe * (1.0 - smoothstep(0.02, 0.08, fw))), n_wand, f.glas));
	float schraeg = pow(1.0 - clamp(dot(n_wand, VIEW), 0.0, 1.0), 5.0); // flach gesehen spiegelt Glas nur noch
	ALBEDO = f.farbe;
	EMISSION = f.glut * (1.0 - schraeg);
	ROUGHNESS = f.rau;
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
	// Ohne Strahlen: In der Himmelskarte steht am Horizont heller Dunst. In Wirklichkeit spiegeln sich dort die Häuser gegenüber, erst
	// darüber der Himmel.
	vec3 blick = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_wand), 0.0)).xyz;
	float giebel = 0.26 + 0.20 * zufall(vec2(floor(atan(blick.x, blick.z) * 7.0), floor(haus * 50.0)));
	float himmel = spiegelt(CAMERA_POSITION_WORLD) ? 1.0 : smoothstep(giebel - 0.02, giebel + 0.02, blick.y);
	SPECULAR = mix(0.35, GLASGLANZ * mix(0.42, 1.0, himmel), f.glas);
	AO = f.ao;
	AO_LIGHT_AFFECT = 0.15;
	sonnig = vec3(f.sonne, mix(f.sonne, 1.0, f.glas), mix(0.02, 0.083, f.glas));
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(n_sonne, LIGHT), 0.0) / PI * (LIGHT_IS_DIRECTIONAL ? sonnig.x : 1.0);
	float nl = dot(NORMAL, LIGHT);
	if (nl > 0.0) {
		vec3 hell = LIGHT_COLOR * ATTENUATION * nl / PI;
		vec3 h = normalize(VIEW + LIGHT);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = max(dot(NORMAL, VIEW), 0.001), a = ROUGHNESS * ROUGHNESS;
		float d = a / (nh * nh * (a * a - 1.0) + 1.0);
		float schlick = sonnig.z + (1.0 - sonnig.z) * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
		SPECULAR_LIGHT += hell * min(d * d * 0.5 / mix(2.0 * nl * nv, nl + nv, a), 400.0) * schlick * SPECULAR_AMOUNT * (LIGHT_IS_DIRECTIONAL ? sonnig.y : 1.0);
	}
}
