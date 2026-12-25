// Dächer. 255 * (1 - COLOR.a) ist die Deckung: 1 Ziegel, 2 Blech oder Kupfer, 3 Kies, 4 Dachbahn oder Platten, 5 begrünt.
// 0 heißt nicht vermessen, dann liegt auf steilen Flächen Ziegel, auf wenig geneigten Blech, auf flachen Kies. Gauben zählen 8 mehr,
// Dachüberstände 16.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
#include "ziegel.gdshaderinc"
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec3 c = srgb(COLOR.rgb);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float flecken = rauschen(welt.xz * 0.23) * 0.6 + rauschen(welt.xz * 0.9) * 0.4;
	vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001, 0.0, 0.0));
	vec2 d = vec2(dot(welt, quer), welt.y / sqrt(max(1.0 - n.y * n.y, 0.01)));
	float fw = max(fwidth(d.x), fwidth(d.y)) * 0.8 + 0.004;
	int deckung = int(round(255.0 * (1.0 - COLOR.a))) & 7;
	if (deckung == 0) {
		deckung = n.y < 0.945 ? 1 : (n.y < 0.985 ? 2 : 3);
	}
	if (deckung == 1) {
		c = ziegel(c, d, fw, flecken);
	} else if (deckung == 2) {
		float falz = abs(fract(d.x / 0.6) - 0.5) * 0.6;
		c *= 1.0 - 0.22 * (1.0 - smoothstep(0.015, 0.03 + fw, falz)) * (1.0 - smoothstep(0.07, 0.24, fw));
		c *= 0.92 + 0.14 * flecken;
	} else if (deckung == 5) {
		float moos = smoothstep(0.35, 0.7, rauschen(welt.xz * 0.5 + 40.0) * 0.5 + rauschen(welt.xz * 2.1) * 0.5);
		c *= mix(vec3(0.84, 0.88, 0.78), vec3(1.12, 1.10, 1.0), moos);
	} else if (deckung == 4) {
		c *= 0.93 + 0.12 * flecken;
	} else {
		float korn = 1.0 - smoothstep(0.03, 0.12, fwidth(welt.x) + fwidth(welt.z));
		c *= 0.86 + 0.22 * flecken + 0.08 * (zufall(floor(welt.xz * 7.0)) - 0.5) * korn;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
