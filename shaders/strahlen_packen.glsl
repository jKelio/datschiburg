#[compute]
#version 460
// Bringt die Netze der Stadt in die Form, in der strahlen.glsl sie liest: je Dreieck drei Ecken hintereinander, dazu ein Satz mit
// Farbe, Stoff und Normale. Fassaden und Laub brauchen mehr, das steht in einer zweiten Liste. Aufgerufen in reflections.gd.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Orte { float orte[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Nummern { uint nummern[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Normalen { float normalen[]; };
layout(set = 0, binding = 3, std430) restrict readonly buffer Farben { vec4 farben[]; };
layout(set = 0, binding = 4, std430) restrict readonly buffer Lagen { vec2 lagen[]; };    // UV
layout(set = 0, binding = 5, std430) restrict readonly buffer Lagen2 { vec2 lagen2[]; };  // UV2
layout(set = 0, binding = 6, std430) restrict readonly buffer Eigen0 { uvec2 eigen0[]; }; // CUSTOM0 bis CUSTOM3 der Fassaden
layout(set = 0, binding = 7, std430) restrict readonly buffer Eigen1 { uvec2 eigen1[]; };
layout(set = 0, binding = 8, std430) restrict readonly buffer Eigen2 { uint eigen2[]; };
layout(set = 0, binding = 9, std430) restrict readonly buffer Eigen3 { uint eigen3[]; };
layout(set = 0, binding = 10, std430) restrict writeonly buffer Ecken { float ecken[]; };
layout(set = 0, binding = 11, std430) restrict writeonly buffer Saetze { uvec4 saetze[]; }; // Farbe, Art | Schicht << 8 | Lack << 16, Zeile in mehr, Normale
layout(set = 0, binding = 12, std430) restrict writeonly buffer Mehr { uint mehr[]; };
layout(push_constant, std430) uniform Auftrag {
	vec4 zeile[3]; // Lage des Netzes in der Welt
	uint erste_ecke, erste_nummer, dreiecke, ziel;
	uint art, erstes_mehr, ohne_nummern, weite;
};
const uint FASSADE = 1u, LAUB = 4u, ZUG = 7u, BODEN = 10u; // wie KINDS in reflections.gd

vec3 dreier(uint i) { return vec3(orte[i * 3u], orte[i * 3u + 1u], orte[i * 3u + 2u]); }
vec3 dreher(uint i) { return vec3(normalen[i * 3u], normalen[i * 3u + 1u], normalen[i * 3u + 2u]); }
vec3 welt(vec3 p) { return vec3(dot(zeile[0], vec4(p, 1.0)), dot(zeile[1], vec4(p, 1.0)), dot(zeile[2], vec4(p, 1.0))); }
vec2 achteck(vec3 n) { // Normale als zwei Zahlen
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	return n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
}
void schreibe(uint i, vec3 p) {
	ecken[i * 3u] = p.x;
	ecken[i * 3u + 1u] = p.y;
	ecken[i * 3u + 2u] = p.z;
}
uint zentimeter(vec2 p) {
	ivec2 q = clamp(ivec2(round(p * 100.0)), ivec2(-32768), ivec2(32767));
	return uint(q.x & 0xffff) | uint(q.y & 0xffff) << 16;
}

// Boden aus der Höhenkarte. nummern = linke obere Ecken der Maschen (Spalte | Zeile << 16), erste_ecke = Punkte je Zeile der Karte,
// weite = Kantenlänge einer Masche
void boden(uint d) {
	uint m = nummern[erste_nummer + d / 2u];
	uvec2 von = uvec2(m & 0xffffu, m >> 16);
	uvec2 k[3] = (d & 1u) == 0u ? uvec2[3](uvec2(0u), uvec2(weite, 0u), uvec2(weite)) : uvec2[3](uvec2(0u), uvec2(weite), uvec2(0u, weite));
	vec3 p[3];
	for (uint e = 0u; e < 3u; e++) {
		uvec2 q = von + k[e];
		p[e] = welt(vec3(float(q.x), orte[q.y * erste_ecke + q.x], float(q.y)));
		schreibe((ziel + d) * 3u + e, p[e]);
	}
	saetze[ziel + d] = uvec4(0xffffffffu, BODEN, 0u, packSnorm2x16(achteck(normalize(cross(p[2] - p[0], p[1] - p[0])))));
}

void main() {
	uint d = gl_GlobalInvocationID.x;
	if (d >= dreiecke) return;
	uint e[3], grund = art & 255u;
	if (grund == BODEN) { boden(d); return; }
	for (uint i = 0u; i < 3u; i++) {
		e[i] = erste_ecke + (ohne_nummern != 0u ? d * 3u + i : nummern[erste_nummer + d * 3u + i]);
		schreibe((ziel + d) * 3u + i, welt(dreier(e[i])));
	}
	vec4 farbe = (farben[e[0]] + farben[e[1]] + farben[e[2]]) / 3.0;
	if (grund != LAUB) farbe.a = farben[e[0]].a; // eine Nummer, kein Wert zum Mitteln
	vec3 n = dreher(e[0]) + dreher(e[1]) + dreher(e[2]);
	n = vec3(dot(zeile[0].xyz, n), dot(zeile[1].xyz, n), dot(zeile[2].xyz, n));
	if (dot(n, n) < 1e-9) n = vec3(0.0, 1.0, 0.0);
	uint dazu = 0u;
	if (grund == FASSADE) {
		dazu = erstes_mehr + d * 10u;
		for (uint i = 0u; i < 3u; i++) mehr[dazu + i] = zentimeter(lagen[e[i]]);
		mehr[dazu + 3u] = zentimeter(lagen2[e[0]]);
		mehr[dazu + 4u] = eigen0[e[0]].x;
		mehr[dazu + 5u] = eigen0[e[0]].y;
		mehr[dazu + 6u] = eigen1[e[0]].x;
		mehr[dazu + 7u] = eigen1[e[0]].y;
		mehr[dazu + 8u] = eigen2[e[0]];
		mehr[dazu + 9u] = eigen3[e[0]];
	} else if (grund == LAUB) {
		dazu = erstes_mehr + d * 3u;
		for (uint i = 0u; i < 3u; i++) mehr[dazu + i] = packUnorm2x16(lagen[e[i]]);
	} else if (grund == ZUG) {
		dazu = uint(lagen[e[0]].x + 0.5) | uint(lagen[e[0]].y > 0.5) << 8;
	}
	saetze[ziel + d] = uvec4(packUnorm4x8(farbe), art, dazu, packSnorm2x16(achteck(normalize(n))));
}
