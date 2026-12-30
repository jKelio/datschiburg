// Eisenbahnwagen aus werkzeuge/zuege.py. Was UV, UV2 und CUSTOM0 bedeuten, steht dort im Kopf. Türen und Räder bewegt der Shader.
// Hinter den Scheiben ist nichts gebaut: Der Blickstrahl läuft im Shader weiter und trifft Sitze, Fahrgäste und die Fenster gegenüber.
shader_type spatial;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
global uniform vec4 stadtlicht; // Tageslicht (Nachmittag = 1), Lampen (Nacht = 1), siehe daylight.gd
instance uniform vec3 lack : source_color = vec3(1.0); // Farbe der weißen Flächen, nicht bei allen Wagen
// x, y = Türen links und rechts, 0 zu bis 1 offen; z = Drehung der Räder; w = Licht, Vorzeichen: Ende des Wagens, 1 vorn, -1 hinten,
// Betrag: 1 weiß, 2 rot
instance uniform vec4 zustand = vec4(0.0);
instance uniform float wagen = 0.0; // Zufallszahl, damit nicht in jedem Wagen dieselben Leute sitzen
varying vec3 stelle;      // im Wagen, bei geschlossenen Türen
varying vec3 hin;         // Normale im Wagen
varying flat vec3 auge;   // Kamera im Wagen
varying flat vec3 ton;
varying flat int art;
varying vec4 mehr;

const int BLECH = 0, TUER = 1, RAD = 2, FENSTER = 3, LAMPE = 4, KOPF = 5, BALG = 6, KASTEN = 7;
const float REIHE = 0.92;  // Abstand der Sitzreihen
const float LICHT_ABTEIL = 0.26;
// Sitzende Menschen aus werkzeuge/fahrgaeste.gd: je Zeile einer, in den Spalten von vorn über die Seite bis von hinten
uniform sampler2D fahrgaeste : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
const vec2 BILDER = vec2(7.0, 12.0);
const float SPANNE = 1.06, UNTEN = 0.44; // so viele Meter zeigt ein Bild, ab dieser Höhe über dem Boden

void vertex() {
	art = int(UV.x + 0.5);
	stelle = VERTEX;
	hin = NORMAL;
	ton = COLOR.rgb;
	mehr = CUSTOM0;
	auge = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	if (art == RAD) { // um seine Achse drehen, vorn ist -z
		vec2 p = vec2(VERTEX.y - UV2.y, -VERTEX.z - UV2.x);
		vec2 n = vec2(NORMAL.y, -NORMAL.z);
		float s = sin(zustand.z);
		float c = cos(zustand.z);
		mat2 dreh = mat2(vec2(c, s), vec2(-s, c));
		p = dreh * p;
		n = dreh * n;
		VERTEX = vec3(VERTEX.x, p.x + UV2.y, -p.y - UV2.x);
		NORMAL = vec3(NORMAL.x, n.x, -n.y);
	} else if (art == TUER) { // Türflügel: erst ein Stück heraus, dann zur Seite
		float auf = UV2.y > 0.0 ? zustand.y : zustand.x;
		VERTEX.x += UV2.y * 0.055 * smoothstep(0.0, 0.2, auf);
		VERTEX.z -= UV2.x * smoothstep(0.15, 1.0, auf);
	}
}

// ------------------------------------------------------------------------------------------------ Strahlen
float quader(vec3 p, vec3 kehr, vec3 mitte, vec3 halb) {
	vec3 a = (mitte - halb - p) * kehr, b = (mitte + halb - p) * kehr;
	vec3 n = min(a, b), f = max(a, b);
	float t0 = max(n.x, max(n.y, n.z)), t1 = min(f.x, min(f.y, f.z));
	return t0 < t1 && t0 > 0.0 ? t0 : 1e6;
}
float licht(vec3 n) { return 0.34 + 0.52 * abs(n.x) + 0.24 * max(n.y, 0.0); } // hell ist es an den Fenstern, links wie rechts
vec3 draussen(vec3 d) { // was durch die Fenster gegenüber hereinscheint
	return mix(vec3(0.62, 0.60, 0.56), vec3(1.30, 1.50, 1.75), smoothstep(-0.05, 0.22, d.y)) * (0.8 + 0.4 * rauschen(vec2(d.z / max(abs(d.x), 0.1) * 2.0, d.y * 5.0)));
}
// Ein sitzender Mensch, immer der Kamera zugewandt. sitz = Boden unter seiner Hüfte, vor = Blickrichtung längs, wer = Zeile im Bild.
// c sammelt die Farben von vorn nach hinten, frei ist, was davon noch durchscheint. strahl = Breite eines Bildpunkts je Meter Abstand
void mensch(vec3 p, vec3 d, vec3 kamera, vec3 sitz, float vor, float wer, float strahl, float ende, inout vec3 c, inout float frei) {
	vec2 zu = normalize(sitz.xz - kamera.xz);
	float t = dot(sitz.xz - p.xz, zu) / max(dot(d.xz, zu), 0.01);
	if (t < 0.0 || t > ende) return;
	vec3 q = p + d * t;
	vec2 b = vec2(dot(q.xz - sitz.xz, vec2(-zu.y, zu.x)), q.y - sitz.y - UNTEN) / SPANNE;
	if (abs(b.x) > 0.49 || abs(b.y - 0.5) > 0.49) return;
	float winkel = acos(clamp(-zu.y * vor, -1.0, 1.0)); // 0 = er schaut in die Kamera
	b.x *= zu.x * vor < 0.0 ? 1.0 : -1.0;
	vec2 uv = (vec2(round(winkel / PI * (BILDER.x - 1.0)) + 0.5 + b.x, wer + 1.0 - b.y)) / BILDER;
	vec4 s = textureLod(fahrgaeste, uv, log2(max(192.0 / SPANNE * strahl * (distance(p, kamera) + t), 1.0)));
	c += frei * s.rgb * 0.95;
	frei *= 1.0 - s.a;
}

// Blick ins Abteil. p, d und kamera so gespiegelt, dass die Scheibe rechts liegt. f = Mitte längs und hoch, halbe Länge und halbe Höhe des
// Fensters. sitze: 0 = Reihen hintereinander, 1 = keine, 2 = je Fenster zwei Reihen, die sich anschauen
vec3 abteil(vec3 p, vec3 d, vec3 kamera, vec4 f, vec3 polster, int sitze, float strahl) {
	float boden = f.y - f.w - (f.y < 1.6 ? 0.86 : 0.66), decke = f.y + f.w + 0.40; // unten im Doppelstockwagen sitzt man tiefer
	vec3 kehr = 1.0 / (d + vec3(equal(d, vec3(0.0))) * 1e-5);
	float t = min((-1.34 - p.x) * kehr.x, 30.0), hoch = ((d.y > 0.0 ? decke : boden) - p.y) * kehr.y;
	vec3 c;
	if (hoch < t) {
		t = hoch;
		vec3 q = p + d * t;
		if (d.y > 0.0) c = mix(vec3(0.62, 0.61, 0.58) * 0.75, vec3(5.0, 4.9, 4.6), smoothstep(0.075, 0.055, abs(abs(q.x) - 0.42)));
		else c = vec3(0.085, 0.09, 0.10) * (abs(q.x) < 0.3 ? 0.9 : 0.5);
	} else {
		vec3 q = p + d * t;
		float laenge = 2.0 * f.z + 0.17, u = abs(fract((q.z + f.x) / laenge + 0.5) - 0.5) * laenge;
		float rand = max(u - f.z, abs(q.y - f.y) - f.w);
		c = vec3(0.55, 0.54, 0.51) * (q.y > f.y + f.w + 0.10 ? 0.5 : 0.8);
		c = mix(draussen(d), rand < 0.045 ? vec3(0.02) : c, smoothstep(-0.01, 0.01, rand));
	}
	c = mix(c, vec3(0.30, 0.31, 0.32), smoothstep(5.0, 22.0, t)); // in der Tiefe des Wagens verschwimmt alles
	if (sitze == 1) return c;
	vec3 summe = vec3(0.0);
	float frei = 1.0, s = d.z > 0.0 ? 1.0 : -1.0, gruppe = 2.0 * f.z + 0.17, k = floor(p.z / REIHE) + (s > 0.0 ? 0.0 : 1.0);
	if (sitze == 2) k = 2.0 * floor((p.z + f.x) / gruppe - 0.5) + (s > 0.0 ? 0.0 : 3.0);
	for (int i = 0; i < 9 && frei > 0.02; i++, k += s) { // die Lehnen der Reihe nach, von vorn nach hinten
		float z = k * REIHE, vor = z < 0.0 ? 1.0 : -1.0;
		if (sitze == 2) {
			vor = mod(k, 2.0) < 0.5 ? -1.0 : 1.0;
			z = (floor(k * 0.5) + 1.5 - 1.0) * gruppe - f.x + 0.075 * vor;
		}
		if ((z - 0.4 * s - p.z) * kehr.z > t) break;
		for (int j = 0; j < 2; j++) { // erst die Sitze am Fenster diesseits, dann die gegenüber
			float seite = j == 0 ? 1.0 : -1.0;
			vec3 m = vec3(0.83 * seite, boden + 0.66, z);
			float a = quader(p, kehr, m, vec3(0.45, 0.50, 0.05));
			vec3 lehne = vec3(0.0);
			float da = 0.0;
			if (a < t) {
				vec3 q = p + d * a - m;
				vec2 ecke = max(vec2(abs(abs(q.x) - 0.23), q.y) - vec2(0.11, 0.38), 0.0); // im einzelnen Sitz
				float r = length(ecke), weich = max(strahl * (distance(p, kamera) + a), 0.002);
				vec3 n = abs(q.z) > 0.0495 ? vec3(0.0, 0.0, 1.0) : abs(q.y) > 0.495 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
				bool vorn = q.z * vor > 0.0;
				lehne = (vorn ? (q.y > 0.22 ? polster * 1.35 + 0.02 : polster) : vec3(0.24, 0.25, 0.26)) * licht(n) * (1.0 - 0.45 * smoothstep(0.06, 0.105, r));
				da = 1.0 - smoothstep(0.105 - weich, 0.105, r);
			}
			bool zuerst = s * vor > 0.0; // von hinten gesehen verdeckt die Lehne den, der auf dem Sitz sitzt
			if (zuerst) { summe += frei * da * lehne; frei *= 1.0 - da; }
			for (int platz = 0; platz < 2; platz++) {
				float x = 0.83 + (platz == j ? 0.23 : -0.23), los = zufall(vec2(round(z * 1.7 + 0.3) + seite * 0.37 + x * 0.81, floor(f.y * 2.0) * 1.7 + wagen));
				if (los < 0.36) mensch(p, d, kamera, vec3(seite * x, boden, z + 0.22 * vor), vor, floor(los / 0.36 * 11.0), strahl, t, summe, frei);
			}
			if (!zuerst) { summe += frei * da * lehne; frei *= 1.0 - da; }
		}
	}
	return summe + frei * c;
}

// Blick in den Führerstand. hinten = Lage der Rückwand, pult = Höhe des Pults
vec3 fuehrerstand(vec3 p, vec3 d, float hinten, float pult, float strahl) {
	vec3 kehr = 1.0 / (d + vec3(equal(d, vec3(0.0))) * 1e-5);
	float t = (hinten - p.z) * kehr.z, seite = ((d.x > 0.0 ? 1.28 : -1.28) - p.x) * kehr.x, hoch = ((d.y > 0.0 ? 3.45 : 1.15) - p.y) * kehr.y;
	t = t > 0.0 ? t : 1e6;
	vec3 q = p + d * t, c = vec3(0.34, 0.34, 0.33) * (0.35 + 0.25 * q.y / 3.0);
	if (abs(q.x) < 0.36 && q.y < 2.95) c *= abs(q.x) < 0.24 && q.y > 1.9 && q.y < 2.75 ? 0.25 : 0.80; // Tür nach hinten
	if (seite < t && seite > 0.0) { t = seite; c = vec3(0.30, 0.30, 0.29) * 0.6; }
	if (hoch < t && hoch > 0.0) { t = hoch; c = vec3(0.32) * (d.y > 0.0 ? 0.75 : 0.18); }
	if (d.y < 0.0) {
		float a = (pult - p.y) * kehr.y;
		vec3 w = p + d * a;
		if (a > 0.0 && a < t && w.z < hinten - 1.25) {
			t = a;
			c = vec3(0.055, 0.058, 0.062);
			vec2 g = abs(vec2(w.x, w.z - hinten + 1.55));
			if (g.x < 0.62 && g.y < 0.13) c = fract(w.x / 0.31 + 0.5) < 0.88 ? vec3(0.10, 0.16, 0.20) : c; // Anzeigen
		}
	}
	vec3 stuhl = vec3(0.0, 1.95, hinten - 0.52);
	float a = quader(p, kehr, stuhl, vec3(0.25, 0.48, 0.06));
	if (a < t) { t = a; c = vec3(0.05, 0.055, 0.07) * (0.7 + 0.5 * abs(d.z)); }
	vec3 summe = vec3(0.0);
	float frei = 1.0;
	mensch(p, d, auge, vec3(0.0, 1.30, hinten - 0.74), -1.0, 11.0, strahl, t, summe, frei);
	return summe + frei * c;
}

// Abstand zum Rand eines Rechtecks mit runden Ecken
float rand(vec2 p, vec2 halb, float r) {
	vec2 e = abs(p) - halb + r;
	return length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - r;
}

void fragment() {
	vec3 c = srgb(COLOR.rgb), glut = vec3(0.0), blick = normalize(stelle - auge), h = abs(hin);
	float punkt = max(length(dFdx(stelle)), length(dFdy(stelle))); // so viele Meter deckt ein Bildpunkt
	float weit = smoothstep(0.02, 0.09, punkt);                    // von fern genügt die mittlere Farbe
	float strahl = max(length(dFdx(blick)), length(dFdy(blick)));
	float glatt = 0.55, glanz = 0.5, metall = 0.0, klar = 0.0, glas = 0.0;
	vec3 innen = vec3(0.0);
	if (min(ton.r, min(ton.g, ton.b)) > 0.995) c *= lack;
	bool tuerglas = art == TUER && UV.y > 0.5;
	if (art == FENSTER || tuerglas) {
		vec2 q = vec2(-stelle.z - mehr.x, stelle.y - mehr.y);
		float r = rand(q, mehr.zw, 0.075), kante = max(punkt, 0.002);
		glas = 1.0 - smoothstep(-0.022 - kante, -0.022 + kante, r);
		if (art == FENSTER && mehr.z > 0.5 && mehr.w > 0.45) glas *= smoothstep(0.012, 0.012 + kante, abs(q.y - mehr.w * 0.42)); // Klappfenster
		if (weit < 1.0 && glas > 0.0) {
			float seite = sign(hin.x);
			vec3 p = vec3(stelle.x * seite, stelle.yz), d = vec3(blick.x * seite, blick.yz);
			float auf = hin.x > 0.0 ? zustand.y : zustand.x;
			innen = tuerglas && auf > 0.1 ? vec3(0.03) : abteil(p, d, vec3(auge.x * seite, auge.yz), mehr, srgb(ton), tuerglas ? 1 : int(UV.y + 0.5), strahl);
		}
		innen = mix(innen, vec3(0.20, 0.21, 0.22), weit) * LICHT_ABTEIL;
		c = tuerglas ? vec3(0.012) : vec3(0.012);
		glatt = 0.4;
	} else if (art == KOPF || art == KASTEN) {
		c *= mix(0.62, 0.84, dot(c, vec3(0.3, 0.6, 0.1)));
		glatt = 0.24;
		klar = 0.55;
		if (max(ton.r, max(ton.g, ton.b)) < 0.24) { c = vec3(0.012, 0.014, 0.017); glatt = 0.10; } // dunkles Fensterband, aus Glas wie die Scheiben
		else {
			// Bremsstaub: unten dunkler und etwas brauner, dazu feine Laufspuren vom Dach
			float staub = 1.0 - smoothstep(0.25, 1.35, stelle.y), lauf = rauschen(vec2(stelle.z * 5.0, stelle.y * 0.5));
			c *= mix(vec3(1.0), vec3(0.66, 0.58, 0.50), 0.62 * staub * (0.6 + 0.8 * lauf));
			float dach = smoothstep(0.35, 0.9, hin.y) * smoothstep(3.0, 3.7, stelle.y);
			c = mix(c, vec3(0.16, 0.155, 0.145), dach * (0.35 + 0.30 * rauschen(stelle.zx * vec2(0.7, 2.5))));
			glatt = mix(glatt, 0.55, max(staub * 0.8, dach));
			// Schürze: alle 1,45 m eine Klappe, auf dem Dach Schweißnähte
			float fuge = h.y > 0.6 && stelle.y > 3.0 ? abs(fract(stelle.z / 2.9) - 0.5) * 2.9 : stelle.y < 0.84 ? min(abs(fract(stelle.z / 1.45) - 0.5) * 1.45, abs(stelle.y - 0.80)) : 1.0;
			c *= mix(1.0, 0.35, (1.0 - smoothstep(0.004, 0.004 + max(punkt, 0.002), fuge)) * (1.0 - smoothstep(0.004, 0.02, punkt)));
		}
		if (art == KOPF) { // Frontscheibe: ein Trapez mit runden Ecken, von vorn auf den Kopf gelegt
			float hoch = (stelle.y - mehr.x) / (mehr.y - mehr.x), breit = mix(mehr.z, mehr.w, clamp(hoch, 0.0, 1.0));
			float r = rand(vec2(stelle.x, stelle.y - 0.5 * (mehr.x + mehr.y)), vec2(breit, 0.5 * (mehr.y - mehr.x)), 0.22);
			float kante = max(fwidth(r), 0.001);
			float maske = 1.0 - smoothstep(0.0, kante, r);
			c = mix(c, vec3(0.010), maske);
			glatt = mix(glatt, 0.10, maske);
			glas = 1.0 - smoothstep(-0.075 - kante, -0.075, r);
			if (glas > 0.0) innen = mix(fuehrerstand(stelle, blick, -UV2.x, mehr.x + 0.06, strahl), vec3(0.10), weit) * LICHT_ABTEIL * 0.9;
		}
	} else if (art == LAMPE) { // mehr = Ort in der Lampe und ihre halben Maße in Metern
		bool rot = ton.r > ton.b * 2.0;
		float ende = stelle.z < 0.0 ? 1.0 : -1.0;
		float an = float(zustand.w * ende > 0.5 && (rot ? abs(zustand.w) > 1.5 : abs(zustand.w) < 1.5));
		float r = rand(mehr.xy, mehr.zw, min(mehr.z, mehr.w) * 0.45), fein = 1.0 - smoothstep(0.004, 0.012, punkt);
		float zahl = max(round((mehr.z - 0.01) / (mehr.w - 0.01)), 1.0), zelle = (mehr.z - 0.012) * 2.0 / zahl;
		vec2 q = vec2((fract((mehr.x + mehr.z - 0.012) / zelle) - 0.5) * zelle, mehr.y);
		float l = length(q) / (min(zelle * 0.5, mehr.w) - 0.008); // 1 am Rand einer Linse
		c = vec3(0.012);
		glatt = 0.10;
		if (r < -0.008) {
			if (rot) { // Leuchtdioden im Raster hinter rotem Glas
				vec2 g = fract(mehr.xy / 0.022) - 0.5;
				float diode = mix(0.5, 1.0 - smoothstep(0.10, 0.45, length(g)), fein);
				c = vec3(0.16, 0.012, 0.010) * (0.6 + 0.6 * diode);
				glut = an * vec3(1.6, 0.030, 0.014) * (0.25 + 1.5 * diode);
			} else { // Linse in einem verchromten Ring
				float ring = smoothstep(0.70, 0.78, l) * (1.0 - smoothstep(0.94, 1.0, l));
				c = mix(vec3(0.03, 0.033, 0.037), vec3(0.55), ring);
				metall = ring;
				glatt = mix(0.04, 0.18, ring);
				glut = an * vec3(3.4, 3.3, 3.1) * (1.0 - smoothstep(0.25, 0.80, l));
			}
			klar = 1.0;
		}
	} else if (art == BALG) { // Gummiwulst in Falten
		float falte = abs(fract(stelle.z / 0.075) - 0.5) * 2.0, fein = 1.0 - smoothstep(0.012, 0.035, punkt);
		c = vec3(0.022, 0.023, 0.024) * mix(0.75, mix(0.25, 1.35, falte), fein);
		glatt = 0.85;
	} else if (art == RAD) {
		glatt = 0.45;
		metall = 0.7;
		c *= 0.55;
	} else {
		c *= 0.72;
		float schmutz = rauschen(stelle.zy * vec2(2.3, 1.7) + stelle.x) * 0.6 + rauschen(stelle.zy * vec2(9.0, 3.0)) * 0.4;
		c = mix(c, vec3(0.075, 0.060, 0.048), (0.10 + 0.50 * (1.0 - smoothstep(0.4, 1.3, stelle.y))) * smoothstep(0.25, 0.85, schmutz) * smoothstep(0.012, 0.05, c.g));
		if (art == TUER) { glatt = 0.30; klar = 0.4; }
		else glatt = 0.55 + 0.2 * schmutz;
		if (distance(ton, vec3(0.133, 0.188, 0.239)) < 0.02) { c = GLAS; glatt = 0.05; glanz = GLASGLANZ; } // GLAS aus zuege.py
	}
	ALBEDO = mix(c, vec3(0.004), glas);
	EMISSION = innen * glas * (0.35 + 0.65 * stadtlicht.x + 2.0 * stadtlicht.y) + glut;
	METALLIC = metall;
	ROUGHNESS = mix(glatt, 0.04, glas);
	SPECULAR = mix(glanz, GLASGLANZ, glas);
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
	if (spiegelt(CAMERA_POSITION_WORLD) && glas < 0.5 && klar > 0.0) { // Der Klarlack von Godot kennt nur den Himmel
		ROUGHNESS = mix(glatt, 0.10, klar);
		klar = 0.0;
	}
	CLEARCOAT = klar * (1.0 - glas);
	CLEARCOAT_ROUGHNESS = 0.10;
}
