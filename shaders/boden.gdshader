// Boden aus einer Abstandskarte: Strassen, Plaetze, Gruen und Gleise bleiben aus jeder Naehe scharf.
// karte.r Strasse, .g Platz, .b Gruen (0.5 = Rand, +-4 m), .a Abstand zur Gleismitte / 4 m
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
uniform sampler2D karte : filter_linear, repeat_disable;
const vec4 GEBIET = vec4(-195.0, -975.0, 300.0, 592.0); // West, Sued, Ost, Nord
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float linie(float d, float breite, float fw) { return 1.0 - smoothstep(breite - fw, breite + fw, abs(d)); }

void fragment() {
	vec2 p = vec2(welt.x, -welt.z); // Ost, Nord
	vec2 uv = vec2((p.x - GEBIET.x) / (GEBIET.z - GEBIET.x), (GEBIET.w - p.y) / (GEBIET.w - GEBIET.y));
	bool drin = uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
	vec4 k = drin ? textureLod(karte, uv, 0.0) : vec4(0.0, 0.0, 0.0, 1.0);
	vec3 d = (k.rgb - 0.5) * 8.0;
	vec2 fv = fwidth(p);
	float fw = clamp(max(fv.x, fv.y) * 0.7, 0.004, 2.0);
	float nah = 1.0 - smoothstep(0.04, 0.22, fw);

	// Hof und Gehweg
	vec2 pl = p / 0.9;
	pl.x += 0.5 * mod(floor(pl.y), 2.0);
	vec2 fuge = abs(fract(pl) - 0.5);
	vec3 weg = srgb(vec3(0.80, 0.765, 0.705)) * (0.97 + 0.06 * zufall(floor(pl)));
	weg *= 1.0 - 0.16 * nah * smoothstep(0.455, 0.485, max(fuge.x, fuge.y));
	vec3 c = weg;

	// Plaetze: helle Platten
	vec2 pp = p / vec2(1.3, 0.65);
	pp.x += 0.5 * mod(floor(pp.y), 2.0);
	vec2 pf = abs(fract(pp) - 0.5);
	vec3 platte = srgb(vec3(0.845, 0.81, 0.75)) * (0.96 + 0.08 * zufall(floor(pp)));
	platte *= 1.0 - 0.18 * nah * smoothstep(0.45, 0.48, max(pf.x, pf.y));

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
		platte = pk;
	}
	c = mix(c, platte, smoothstep(-fw, fw, d.g));
	c = mix(c, srgb(vec3(0.60, 0.755, 0.42)) * (0.93 + 0.12 * zufall(floor(p * 1.3))), smoothstep(-fw, fw, d.b));

	// Fahrbahn mit hellem Bordstein
	vec3 asphalt = srgb(vec3(0.50, 0.515, 0.545)) * (0.97 + 0.05 * zufall(floor(p * 2.0)));
	c = mix(c, asphalt, smoothstep(-fw, fw, d.r));
	c = mix(c, srgb(vec3(0.90, 0.88, 0.83)), linie(d.r, 0.10, fw) * (1.0 - smoothstep(0.1, 0.5, fw)));

	// Gleise (1 m Spurweite)
	float g = k.a * 4.0;
	c = mix(c, srgb(vec3(0.665, 0.635, 0.60)), (1.0 - smoothstep(1.12 - fw, 1.12 + fw, g)) * 0.75);
	c = mix(c, srgb(vec3(0.20, 0.225, 0.25)), linie(g - 0.52, 0.055, fw) * (1.0 - smoothstep(0.15, 0.6, fw)));

	ALBEDO = c;
	ROUGHNESS = 1.0;
}
