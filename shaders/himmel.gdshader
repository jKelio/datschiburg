// Himmel zu jeder Tageszeit: Streuung in der Lufthülle, räumliche Wolken, Sonne, Mond und Sterne. Er liefert auch das Umgebungslicht und
// die Spiegelungen. Gerechnet wird in Kilometern, die Vorstufen kommen aus werkzeuge/luft.py, alle Farben und Richtungen aus daylight.gd.
// Luft und Wolken entstehen in halber Auflösung, die harten Ränder von Sonne, Mond und Sternen in voller.
shader_type sky;
render_mode use_half_res_pass;
uniform sampler2D luft_durch : filter_linear, repeat_disable;
uniform sampler2D luft_mehrfach : filter_linear, repeat_disable;
uniform sampler3D rauschen3 : filter_linear, repeat_enable;
uniform vec3 sonne = vec3(0.0, 1.0, 0.0);
uniform float sonnenkraft = 11.0;   // Helligkeit der Sonne über der Luft, an das Auge angepasst
uniform float blaue_stunde = 0.0;   // 1 in der Dämmerung, siehe DUSK in daylight.gd
uniform vec3 mond = vec3(0.0, 0.5, 0.5);
uniform float nacht = 0.0;
uniform vec3 nachthimmel = vec3(0.0); // Farbe im Zenit
uniform vec3 stadtschein = vec3(0.0); // das Licht der Stadt am Horizont
uniform vec3 dunst = vec3(0.5);       // Farbe am Horizont, dieselbe wie die des Nebels: So geht der Rand der Karte in den Himmel über
uniform vec4 streulicht = vec4(0.0);  // Farbe und Stärke des Dunstes zur Sonne hin, wie fog_sun_scatter
uniform vec3 wolken_zum_licht = vec3(0.0, 1.0, 0.0); // zur Sonne, nachts zum Mond
uniform vec3 wolken_licht = vec3(8.0);
uniform vec3 wolken_oben = vec3(0.5);   // Himmelslicht von oben
uniform vec3 wolken_unten = vec3(0.2);  // Licht vom Boden
uniform float bewoelkt = 0.42;
uniform vec2 wind = vec2(0.006, 0.0025); // km je Sekunde
global uniform float himmelszeit; // Sekunden. Als globaler Wert, sonst rechnete Godot das Umgebungslicht in jedem Bild neu
uniform float stand = 0.0; // jede Änderung daran stößt genau das an
uniform float genauigkeit = 1.0; // der Wolken
const float ERDE = 6360.0, LUFT_OBEN = 6460.0, AUGE = 0.49;
const vec3 RAYLEIGH = vec3(5.802e-3, 13.558e-3, 33.1e-3), OZON = vec3(0.650e-3, 1.881e-3, 0.085e-3);
const float MIE = 3.996e-3 * 1.6, MIE_WEG = 4.44e-3 * 1.6;
const float WOLKE_UNTEN = 1.35, WOLKE_OBEN = 2.75, DICHT = 34.0;

vec2 stelle(float m, float hoch, vec2 felder) {
	vec2 u = vec2(0.5 + 0.5 * sign(m) * sqrt(abs(m)), sqrt(clamp(hoch, 0.0, 100.0) / 100.0));
	return clamp(u, 0.5 / felder, 1.0 - 0.5 / felder);
}

vec3 luft(vec3 r, int schritte) {
	float ho = ERDE + AUGE, mu = max(r.y, 0.004);
	float weit = -ho * mu + sqrt(ho * ho * (mu * mu - 1.0) + LUFT_OBEN * LUFT_OBEN);
	float cs = dot(r, sonne);
	float pr = 3.0 / (16.0 * PI) * (1.0 + cs * cs), pm = 3.0 / (8.0 * PI) * 0.36 / 2.64 * (1.0 + cs * cs) / pow(1.64 - 1.6 * cs, 1.5);
	vec3 L = vec3(0.0), T = vec3(1.0);
	float a = 0.0;
	for (int i = 0; i < schritte; i++) {
		float b = weit * pow(float(i + 1) / float(schritte), 2.4), t = (a + b) * 0.5, dt = b - a;
		a = b;
		vec3 p = vec3(0.0, ho, 0.0) + vec3(sqrt(1.0 - mu * mu) * normalize(r.xz + 0.00001), mu).xzy * t;
		float h = length(p), ms = dot(p, sonne) / h;
		h -= ERDE;
		vec3 sr = RAYLEIGH * exp(-h / 8.0);
		float sm = exp(-h / 1.2);
		vec3 weg = sr + sm * MIE_WEG + OZON * max(1.0 - abs(h - 25.0) / 15.0, 0.0);
		vec3 s = textureLod(luft_durch, stelle(ms, h, vec2(256.0, 64.0)), 0.0).rgb * (sr * pr + sm * MIE * pm) + textureLod(luft_mehrfach, stelle(ms, h, vec2(64.0, 32.0)), 0.0).rgb * (sr + sm * MIE);
		vec3 k = exp(-weg * dt);
		L += T * s * (1.0 - k) / weg;
		T *= k;
	}
	float zur_sonne = 0.5 + 0.5 * dot(normalize(r.xz + 0.00001), normalize(sonne.xz + 0.00001));
	return L * sonnenkraft * mix(vec3(1.0), vec3(0.33, 0.95, 1.45), blaue_stunde * (1.0 - exp(-max(r.y, 0.0) * 5.0) * zur_sonne));
}

vec3 dunkel(vec3 r) { // Nachthimmel mit dem Schein der Stadt
	float tief = pow(1.0 - clamp(r.y, 0.0, 1.0), 5.0);
	return mix(nachthimmel, nachthimmel * 1.6 + stadtschein, tief) + nachthimmel * 1.2 * pow(max(dot(r, mond), 0.0), 24.0);
}

// Wie tief eine Stelle in der Wolke steckt: 0 am Rand, 1 mittendrin, draußen negativ. Den feinen Rand bekommt sie ab d > ab.
float tief_drin(vec3 p, bool genau, float ab) {
	float h = (p.y - WOLKE_UNTEN) / (WOLKE_OBEN - WOLKE_UNTEN);
	if (h <= 0.0 || h >= 1.0) return -1.0;
	vec3 q = p + vec3(wind.x, 0.0, wind.y) * himmelszeit;
	float karte = textureLod(rauschen3, vec3(q.xz / 27.0, 0.13), 0.0).a;
	float menge = clamp(bewoelkt * 1.35 + (karte - 0.5) * 1.1, 0.0, 1.0);
	float gipfel = mix(0.35, 1.0, menge); // kleine Wolken bleiben flach
	float form = textureLod(rauschen3, q / 5.0, 0.0).r;
	form *= smoothstep(0.0, 0.07, h) * (1.0 - smoothstep(gipfel * 0.35, gipfel, h));
	float d = (form - (1.0 - menge)) / max(menge, 0.05);
	if (genau && d > ab) {
		vec4 z = textureLod(rauschen3, q / 1.35 + vec3(0.0, -himmelszeit * 0.004, 0.0), 0.0);
		float rand = mix(z.g, z.b, 0.4);
		d -= (1.0 - rand) * 0.38 * (1.0 - 0.6 * max(d, 0.0));
	} else if (genau) {
		d -= 0.19;
	}
	return clamp(d * 2.2, -1.0, 1.0) * mix(0.55, 1.0, h);
}

float dichte(vec3 p, bool genau) { return max(tief_drin(p, genau, 0.0), 0.0); }

float hg(float c, float g) { return (1.0 - g * g) / (4.0 * PI * pow(1.0 + g * g - 2.0 * g * c, 1.5)); }

// Farbe der Wolken vor dem Himmel hinter, dazu wie viel davon noch durchscheint
vec4 wolken(vec3 r, vec3 hinten, int schritte, bool genau, float versatz) {
	if (r.y < 0.02) return vec4(hinten, 1.0);
	float ho = ERDE + AUGE;
	float a = -ho * r.y + sqrt(ho * ho * (r.y * r.y - 1.0) + pow(ERDE + WOLKE_UNTEN, 2.0));
	float z = -ho * r.y + sqrt(ho * ho * (r.y * r.y - 1.0) + pow(ERDE + WOLKE_OBEN, 2.0));
	if (a > 60.0) return vec4(hinten, 1.0);
	z = min(z, a + 14.0);
	float schritt = (z - a) / float(schritte), T = 1.0, mitte = 0.0, summe = 0.0;
	float cs = dot(r, wolken_zum_licht);
	vec3 L = vec3(0.0);
	// Am Rand und in der Wolke werden die Schritte kleiner. Mit größeren Schritten draußen trifft nur ein Teil der Strahlen eine flache
	// Wolke, dann zerfällt sie in ein Punktraster. Zwischen zwei Stellen verläuft die Dichte gerade, davon zählt nur, was über null
	// liegt: So bekommt auch ein Rand sein Gewicht, den keine der Stellen trifft.
	float t = a + versatz * schritt, vorher = -1.0, dt = versatz * schritt;
	for (int i = 0; i < schritte * 2 && t < z; i++) {
		vec3 p = r * t;
		p.y = AUGE + p.y + dot(p.xz, p.xz) / (2.0 * ERDE); // die Erde ist rund
		float jetzt = tief_drin(p, genau, -0.35), oben = max(vorher, jetzt), unten = min(vorher, jetzt), teil = oben / max(oben - min(unten, 0.0), 0.0001);
		float d = oben <= 0.0 ? 0.0 : unten >= 0.0 ? 0.5 * (oben + unten) : 0.5 * oben * teil;
		float stueck = dt, zurueck = unten >= 0.0 ? 0.5 : jetzt > vorher ? teil / 3.0 : 1.0 - teil / 3.0; // Schwerpunkt der Wolke auf diesem Stück
		vorher = jetzt;
		dt = schritt * (genau ? mix(0.4, 1.0, clamp(-1.4 * jetzt, 0.0, 1.0)) : 1.0);
		t += dt;
		if (d < 0.002) continue;
		float hier = t - dt - stueck * zurueck;
		p = r * hier;
		p.y = AUGE + p.y + dot(p.xz, p.xz) / (2.0 * ERDE);
		// Wie viel Wolke liegt noch zwischen hier und der Sonne?
		float tau = 0.0, s = 0.05, vor = 0.0;
		for (int k = 0; k < (genau ? 5 : 2); k++) {
			tau += dichte(p + wolken_zum_licht * (vor + s * 0.5), k < 2 && genau) * s;
			vor += s;
			s *= genau ? 1.9 : 4.0;
		}
		tau *= DICHT;
		float h = clamp((p.y - WOLKE_UNTEN) / (WOLKE_OBEN - WOLKE_UNTEN), 0.0, 1.0);
		// Mehrfach gestreutes Licht dringt tiefer ein und verliert seine Richtung (Wrenninge)
		float direkt = 0.0, staerke = 1.0, tiefe = 1.0, richtung = 1.0;
		for (int k = 0; k < 3; k++) {
			direkt += staerke * exp(-tau * tiefe) * mix(hg(cs, 0.72 * richtung), hg(cs, -0.25 * richtung), 0.35);
			staerke *= 0.55; tiefe *= 0.30; richtung *= 0.45;
		}
		vec3 quelle = wolken_licht * direkt * 1.35 + wolken_oben * mix(0.42, 0.90, h) + wolken_unten * (1.0 - h) * 0.55;
		float k = exp(-d * DICHT * stueck);
		L += T * (1.0 - k) * quelle;
		mitte += hier * T * (1.0 - k);
		summe += T * (1.0 - k);
		T *= k;
		if (T < 0.02) { T = 0.0; break; }
	}
	if (summe <= 0.0) return vec4(hinten, 1.0);
	float klar = exp(-mitte / summe / 26.0); // in der Ferne verschwinden sie im Dunst
	return vec4(hinten * T + mix(hinten * (1.0 - T), L, klar), mix(1.0, T, klar));
}

// Schleierwolken aus Eis in neun Kilometern Höhe, flach und vom Wind gekämmt
vec4 schleier(vec3 r, vec3 hinten) {
	if (r.y < 0.03) return vec4(hinten, 1.0);
	float ho = ERDE + AUGE, t = -ho * r.y + sqrt(ho * ho * (r.y * r.y - 1.0) + pow(ERDE + 9.0, 2.0));
	vec2 q = r.xz * t + wind * 2.0 * himmelszeit;
	q = mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * q;
	q += (textureLod(rauschen3, vec3(q / 90.0, 0.71), 0.0).ra - 0.5) * 9.0;
	float feld = textureLod(rauschen3, vec3(q / 130.0, 0.37), 0.0).a;
	float faser = textureLod(rauschen3, vec3(q / vec2(70.0, 9.0), 0.55), 0.0).a * 0.65 + textureLod(rauschen3, vec3(q / vec2(31.0, 3.7), 0.21), 0.0).a * 0.35;
	float d = smoothstep(0.42, 0.85, feld) * smoothstep(0.35, 1.0, faser) * 0.34 * exp(-t / 90.0);
	float cs = dot(r, wolken_zum_licht);
	return vec4(mix(hinten, wolken_licht * (0.075 + 0.16 * hg(cs, 0.75)) + wolken_oben * 0.6, d), 1.0 - d);
}

float zufall(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 sterne(vec3 r) {
	vec3 a = abs(r), q = r / max(a.x, max(a.y, a.z)) * 170.0; // auf einem Würfel verteilt
	vec3 i = floor(q);
	float z = zufall(i);
	vec3 mitte = i + 0.5 + 0.35 * (vec3(zufall(i + 7.0), zufall(i + 13.0), zufall(i + 29.0)) - 0.5);
	float hell = pow(max(z - 0.985, 0.0) / 0.015, 6.0) * 2.2 + 0.10 * step(0.965, z);
	return mix(vec3(1.0, 0.83, 0.68), vec3(0.72, 0.82, 1.0), zufall(i + 3.0)) * hell * smoothstep(0.42, 0.05, length(q - mitte));
}

void sky() {
	vec3 r = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		vec3 c = luft(r, 10) + dunkel(r) * step(0.001, nacht);
		c = wolken(r, c, 14, false, 0.5).rgb;
		c = mix(c, dunst, 1.0 - smoothstep(-0.01, 0.10, r.y));
		COLOR = mix(min(c, vec3(6.0)), wolken_unten, smoothstep(0.02, -0.10, r.y));
	} else if (AT_HALF_RES_PASS) {
		if (r.y < -0.03) {
			COLOR = dunst;
			ALPHA = 0.0;
		} else {
			float versatz = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			vec4 hoch = schleier(r, luft(r, 20) + dunkel(r) * step(0.001, nacht));
			vec4 c = wolken(r, hoch.rgb, int(mix(112.0, 48.0, smoothstep(0.04, 0.35, r.y)) * genauigkeit), true, versatz); // flach gesehen ist der Weg durch die Wolken länger
			COLOR = c.rgb;
			ALPHA = c.a * hoch.a;
		}
	} else {
		vec3 c = HALF_RES_COLOR.rgb;
		float frei = HALF_RES_COLOR.a;
		float cs = dot(r, sonne);
		if (cs > 0.99985 && frei > 0.0) { // die Scheibe, am Rand etwas dunkler und röter
			float rand = clamp(1.0 - (1.0 - cs) / 0.0000145, 0.0, 1.0);
			vec3 kante = textureLod(luft_durch, stelle(max(r.y, 0.0), AUGE, vec2(256.0, 64.0)), 0.0).rgb;
			c += min(kante * sonnenkraft * 60.0, vec3(60.0)) * pow(rand, 0.4) * smoothstep(0.0, 0.08, rand) * frei * frei;
		}
		if (nacht > 0.0) {
			float m = length(r - mond) / 0.0085;
			float scheibe = smoothstep(1.0, 0.93, m) * step(0.0, dot(r, mond));
			if (scheibe > 0.0) {
				vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), mond)), auf = cross(mond, quer);
				vec2 s = vec2(dot(r, quer), dot(r, auf)) / 0.0085;
				vec3 nm = vec3(s, sqrt(max(1.0 - dot(s, s), 0.0)));
				float hell = smoothstep(-0.05, 0.35, dot(nm, normalize(vec3(-0.75, 0.25, 0.55)))); // zunehmend
				float meere = 0.62 + 0.38 * smoothstep(0.35, 0.65, textureLod(rauschen3, vec3(s * 0.16, 0.3), 0.0).a);
				c = mix(c, vec3(1.5, 1.45, 1.3) * hell * meere * nacht + c * 0.6, scheibe * frei);
			}
			c += sterne(r) * nacht * nacht * frei * smoothstep(0.03, 0.4, r.y) * (1.0 - scheibe);
		}
		vec3 fern = dunst + streulicht.rgb * streulicht.a * pow(max(cs, 0.0), 8.0);
		COLOR = mix(c, fern, 1.0 - smoothstep(-0.01, 0.10, r.y));
	}
}
