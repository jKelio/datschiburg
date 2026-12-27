// Dächer. 255 * (1 - COLOR.a) ist die Deckung: 1 Ziegel, 2 Blech oder Kupfer, 3 Kies, 4 Dachbahn oder Platten, 5 begrünt.
// 0 heißt nicht vermessen, dann liegt auf steilen Flächen Ziegel, auf wenig geneigten Blech, auf flachen Kies. Gauben zählen 8 mehr,
// Dachüberstände 16.
shader_type spatial;
#include "material.gdshaderinc"
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec3 c = entfaerben(srgb(COLOR.rgb), 0.28) * vec3(0.54, 0.485, 0.40);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float flecken = rauschen(welt.xz * 0.23) * 0.6 + rauschen(welt.xz * 0.9) * 0.4;
	vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001, 0.0, 0.0));
	vec2 d = vec2(dot(welt, quer), welt.y / sqrt(max(1.0 - n.y * n.y, 0.01)));
	float fw = max(fwidth(d.x), fwidth(d.y)) * 0.8 + 0.004;
	vec2 dx = dFdx(d), dy = dFdy(d), wx = dFdx(welt.xz), wy = dFdy(welt.xz);
	Stoff s = Stoff(vec3(1.0), vec3(0.0, 0.0, 1.0), 1.0, 0.85);
	vec3 berg = normalize(vec3(0.0, 1.0, 0.0) - n * n.y + vec3(0.0, 0.0, 0.0001));
	float metall = 0.0, glanz = 0.4;
	int deckung = int(round(255.0 * (1.0 - COLOR.a))) & 7;
	if (deckung == 0) {
		deckung = n.y < 0.945 ? 1 : (n.y < 0.985 ? 2 : 3);
	}
	if (deckung == 1) { // auf Fotos sind Ziegel halb so hell wie eine weiße Wand. Schattenseiten kommen aus dem Luftbild zu dunkel an.
		c = c * 0.60 + 0.022 + 0.032 * (1.0 - smoothstep(0.0, 0.06, dot(c, vec3(0.30, 0.59, 0.11))));
		// steile Dächer der Altstadt tragen Biberschwänze, flachere Falzziegel
		s = n.y < 0.76 ? stoff(d, BIBER, dx, dy) : stoff(d, FALZ, dx, dy);
		s.rau = 1.0; // die Rippen verschatten sich gegenseitig, sonst glänzte das Dach im Gegenlicht rosa
		glanz = 0.10;
		// Jeder Ziegel ist etwas anders gebrannt, große Flecken sind selten
		vec2 z = d / (n.y < 0.76 ? vec2(0.18, 0.16) : vec2(0.23, 0.36));
		z.x += 0.5 * mod(floor(z.y), 2.0);
		c *= s.farbe * mix(1.0, 0.78 + 0.44 * zufall(floor(z)), 1.0 - smoothstep(0.05, 0.16, fw)) * (0.86 + 0.22 * flecken);
		c = mix(c, srgb(vec3(0.30, 0.31, 0.24)) * s.farbe, smoothstep(0.58, 0.95, flecken) * 0.35); // Moos und Ruß
	} else if (deckung == 2) {
		float falz = abs(fract(d.x / 0.6) - 0.5) * 0.6;
		c *= 1.0 - 0.22 * (1.0 - smoothstep(0.015, 0.03 + fw, falz)) * (1.0 - smoothstep(0.07, 0.24, fw));
		c *= 0.84 + 0.26 * flecken;
		metall = 0.35;
		s.rau = 0.48 + 0.2 * flecken;
		s.relief = normalize(vec3(0.10 * (rauschen(d * vec2(1.1, 0.6)) - 0.5), 0.10 * (rauschen(d * vec2(0.9, 0.7) + 9.0) - 0.5), 1.0));
	} else if (deckung == 5) {
		s = stoff(welt.xz, GRAS, wx, wy);
		float moos = smoothstep(0.35, 0.7, rauschen(welt.xz * 0.5 + 40.0) * 0.5 + rauschen(welt.xz * 2.1) * 0.5);
		c *= mix(vec3(0.84, 0.88, 0.78), vec3(1.12, 1.10, 1.0), moos) * s.farbe;
	} else if (deckung == 4) {
		s = stoff(welt.xz, BETON, wx, wy);
		c *= (0.86 + 0.24 * flecken) * mix(vec3(1.0), s.farbe, 0.7);
	} else {
		s = stoff(welt.xz, KIES, wx, wy);
		c *= (0.82 + 0.30 * flecken) * s.farbe;
	}
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(kippen(s.relief, 1.0, n, quer, berg), 0.0)).xyz);
	METALLIC = metall;
	ROUGHNESS = s.rau;
	SPECULAR = glanz;
	AO = s.ao;
	AO_LIGHT_AFFECT = 0.4;
}
