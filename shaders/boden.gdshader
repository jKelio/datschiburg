// Boden aus Abstandskarten: Straßen, Plätze, Grün und Gleise bleiben aus jeder Nähe scharf.
// karte.r Straße, .g Platz, .b Grün (0.5 = Rand, +-4 m), .a Abstand zur Mitte der Straßenbahngleise / 4 m
// belag.r Schotter, .g Wasser, .b gepflasterte Straße, .a Treppe (0.5 = Rand, +-4 m)
// hoehen: Geländehöhe je Meter, hoehen_fern: alle zehn Meter rund um das Spielgebiet
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
uniform sampler2D karte : filter_linear, repeat_disable;
uniform sampler2D belag : filter_linear, repeat_disable;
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

void fragment() {
	vec2 p = vec2(welt.x, -welt.z); // Ost, Nord
	vec2 uv = (welt.xz - ECKE) / SEITE;
	bool drin = uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
	vec4 k = drin ? textureLod(karte, uv, 0.0) : vec4(0.0, 0.0, 0.0, 1.0);
	vec4 bl = drin ? textureLod(belag, uv, 0.0) : vec4(0.0);
	vec4 bd = (bl - 0.5) * 8.0;
	if (!drin) bd.r = (textureLod(schotter_fern, ((welt.xz - FERN_ECKE) / 10.0 + 0.5) / vec2(textureSize(schotter_fern, 0)), 0.0).r - 0.5) * 16.0;
	if (fest) bd.r = -4.0;
	else if (unter_bruecke(p)) {
		float fahrbahn = clamp(darunter_halb - abs(dot(p - darunter.xy, vec2(-darunter.w, darunter.z))), -4.0, 4.0);
		k = vec4(0.5 + fahrbahn / 8.0, 0.0, 0.0, 1.0);
		bd = vec4(-fahrbahn, -4.0, -4.0, -4.0);
	}
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 blick = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 d = (k.rgb - 0.5) * 8.0;
	vec2 fv = fwidth(p);
	float fw = clamp(max(fv.x, fv.y) * 0.7, 0.004, 2.0);
	float nah = 1.0 - smoothstep(0.04, 0.22, fw);

	// Schmutz, Flicken und Laufspuren in zwei Größen
	float flecken = rauschen(p * 0.11) * 0.55 + rauschen(p * 0.63 + 40.0) * 0.45;
	float fein = 1.0 - smoothstep(0.02, 0.09, fw); // Fugen kleiner Steine nur aus der Nähe

	// Hof und Gehweg: Betonplatten, 40 cm
	vec2 pl = p / 0.4;
	pl.x += 0.5 * mod(floor(pl.y), 2.0);
	vec2 fuge = abs(fract(pl) - 0.5);
	vec3 weg = srgb(vec3(0.755, 0.735, 0.695)) * (0.90 + 0.16 * flecken) * mix(1.0, 0.95 + 0.10 * zufall(floor(pl)), fein);
	weg *= 1.0 - 0.20 * fein * smoothstep(0.44, 0.48, max(fuge.x, fuge.y));
	vec3 c = weg;

	// Plätze: Granitpflaster in Reihen, jeder Stein etwas anders
	vec2 pp = p / vec2(0.42, 0.24);
	pp.x += 0.5 * mod(floor(pp.y), 2.0) + 0.2 * zufall(vec2(floor(pp.y), 5.0));
	vec2 pf = abs(fract(pp) - 0.5);
	vec3 platte = srgb(vec3(0.775, 0.745, 0.695)) * (0.88 + 0.20 * flecken) * mix(1.0, 0.88 + 0.24 * zufall(floor(pp)), fein);
	platte *= 1.0 - 0.26 * fein * smoothstep(0.42, 0.47, max(pf.x, pf.y));

	// Rathausplatz: dunkles Pflaster mit Wellenbaendern, Medaillon und Kreismuster
	float gleis_x = 14.0 - 0.133 * p.y;
	if (p.y > -50.0 && p.y < 48.0 && p.x > -64.0 && p.x < gleis_x + 30.0) {
		vec2 st = p / 0.34;
		st.x += 0.5 * mod(floor(st.y), 2.0);
		vec2 sf = abs(fract(st) - 0.5);
		vec3 kopf = srgb(vec3(0.44, 0.47, 0.525)) * (0.86 + 0.28 * zufall(floor(st)));
		kopf *= 1.0 - 0.3 * nah * smoothstep(0.38, 0.47, max(sf.x, sf.y));
		vec3 weiss = srgb(vec3(0.93, 0.915, 0.87));
		vec3 pk = kopf;
		float mitte = -23.7;
		// Wellenbaender in Richtung Rathaus
		if (p.x > -30.0 && p.x < gleis_x - 4.0) {
			for (int i = 0; i < 4; i++) {
				float y = p.y - (mitte + (i < 2 ? -1.0 : 1.0) * (i % 2 == 0 ? 11.5 : 19.5));
				float band = linie(y, 1.25, fw);
				float welle = linie(y - 0.72 * sin(p.x * 1.75), 0.24, fw);
				pk = mix(pk, weiss, band * (1.0 - welle));
			}
		}
		// Medaillon
		vec2 q = p - vec2(-7.0, mitte);
		float r = length(q);
		pk = mix(pk, weiss, linie(r - 3.75, 0.28, fw) * step(0.12, abs(fract(atan(q.y, q.x) / 6.2832 + 0.13) - 0.5)));
		if (r < 3.1) {
			float ro = 1.55;
			float a = length(q - vec2(0.0, ro)) - ro, b = length(q + vec2(0.0, ro)) - ro;
			float s = q.x > 0.0 ? min(1.0, a / fw) : max(-1.0, -b / fw);
			pk = mix(pk, weiss, clamp(s * 0.5 + 0.5, 0.0, 1.0) * (1.0 - smoothstep(3.0 - fw, 3.0 + fw, r)));
		}
		// Kreise und Sterne im westlichen Teil
		if (p.x < -31.0) {
			vec2 z = mod(p, 5.2) - 2.6;
			float rr = length(z);
			pk = mix(pk, weiss, 1.0 - smoothstep(0.62 - fw, 0.62 + fw, rr));
			pk = mix(pk, weiss, smoothstep(2.6 - fw, 2.6 + fw, rr) * 0.95);
			pk *= 1.0 - 0.10 * nah * step(0.5, fract(rr * 1.6)) * step(0.7, rr) * step(rr, 2.6);
		}
		platte = pk * (0.90 + 0.18 * flecken);
	}
	c = mix(c, platte, smoothstep(-fw, fw, d.g));
	// Rasen mit helleren und trockenen Stellen, aus der Nähe Halme
	vec3 rasen = mix(srgb(vec3(0.43, 0.56, 0.29)), srgb(vec3(0.60, 0.66, 0.38)), rauschen(p * 0.35) * 0.6 + rauschen(p * 1.9) * 0.4);
	rasen *= 1.0 + 0.35 * fein * (rauschen(p * vec2(38.0, 21.0)) - 0.5);
	c = mix(c, rasen, smoothstep(-fw, fw, d.b + 0.10 * (rauschen(p * 4.0) - 0.5)));

	// Schotter der Bahn, Schwellen und Schienen liegen in rails.gd darüber
	c = mix(c, schotter(p, fw), smoothstep(-fw, fw, bd.r));

	// Fahrbahn mit hellem Bordstein, in der Altstadt gepflastert
	vec3 asphalt = srgb(vec3(0.475, 0.48, 0.495)) * (0.86 + 0.24 * flecken) * (1.0 + 0.10 * fein * (zufall(floor(p * 45.0)) - 0.5));
	vec2 ks = p / vec2(0.19, 0.17);
	ks.x += 0.5 * mod(floor(ks.y), 2.0) + 0.3 * zufall(vec2(floor(ks.y), 9.0));
	vec2 kf = abs(fract(ks) - 0.5);
	vec3 kopfstein = srgb(vec3(0.555, 0.54, 0.53)) * (0.86 + 0.24 * flecken) * mix(1.0, 0.80 + 0.40 * zufall(floor(ks)), nah);
	kopfstein *= 1.0 - 0.34 * fein * smoothstep(0.32, 0.46, max(kf.x, kf.y));
	float strasse = smoothstep(-fw, fw, d.r);
	c = mix(c, mix(asphalt, kopfstein, smoothstep(-fw, fw, bd.b)), strasse);
	c = mix(c, srgb(vec3(0.90, 0.88, 0.83)), linie(d.r, 0.10, fw) * (1.0 - smoothstep(0.1, 0.5, fw)));

	// Gleise der Straßenbahn mit 1 m Spurweite im Pflaster
	float g = k.a * 4.0;
	c = mix(c, srgb(vec3(0.665, 0.635, 0.60)), (1.0 - smoothstep(1.12 - fw, 1.12 + fw, g)) * 0.75);
	c = mix(c, srgb(vec3(0.20, 0.225, 0.25)), linie(g - 0.52, 0.055, fw) * (1.0 - smoothstep(0.15, 0.6, fw)));

	// Treppen: die Kante jeder Stufe folgt der Höhe
	float treppe = smoothstep(-fw, fw, bd.a);
	if (treppe > 0.0) {
		float stufe = welt.y / 0.16, fs = fwidth(stufe);
		float tritt = mix(1.0 - 0.45 * (1.0 - smoothstep(0.10, 0.16 + fs, abs(fract(stufe) - 0.5))), 0.88, smoothstep(0.25, 0.7, fs));
		c = mix(c, srgb(vec3(0.72, 0.70, 0.665)) * tritt * (0.9 + 0.15 * flecken), treppe);
	}

	// Stützmauern: Wo das Gelände fast senkrecht abbricht, steht in Wirklichkeit eine Mauer
	float steil = smoothstep(0.80, 0.70, nw.y) * (1.0 - treppe);
	float eben = smoothstep(0.86, 0.95, nw.y);  // Becken sind eben, Bäche liegen unter wasser.gdshader in ihrem Bett
	steil = max(steil, smoothstep(-0.85, -0.75, bd.g) * (1.0 - smoothstep(-fw, fw, bd.g) * eben));  // gemauertes Ufer
	if (steil > 0.0) {
		vec2 q = vec2(abs(nw.x) > abs(nw.z) ? welt.z : welt.x, welt.y) / vec2(0.62, 0.31);
		q.x += 0.5 * mod(floor(q.y), 2.0) + 0.25 * zufall(vec2(floor(q.y), 2.0));
		vec2 mf = abs(fract(q) - 0.5);
		vec3 mauer = srgb(vec3(0.70, 0.645, 0.56)) * (0.80 + 0.30 * mix(0.5, zufall(floor(q)), nah)) * (0.86 + 0.24 * flecken);
		mauer *= 1.0 - 0.32 * nah * smoothstep(0.40, 0.47, max(mf.x, mf.y));
		c = mix(c, d.b > 0.5 ? c : mauer, steil);  // im Grünen bleibt es eine Böschung
	}

	// Brunnenbecken
	float wasser = smoothstep(-fw, fw, bd.g) * eben;
	if (wasser > 0.0) c = mix(c, wasserfarbe(p, blick, TIME, nah) * mix(0.72, 1.0, smoothstep(0.0, 0.7, bd.g)), wasser);

	ALBEDO = c;
	ROUGHNESS = 1.0;
}
