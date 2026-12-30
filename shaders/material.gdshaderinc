// Fotomaterialien, Relief, Glas, Wasser. Das Licht rechnet die Engine. Die Bilder baut werkzeuge/material.py,
// angemeldet sind sie in project.godot unter [shader_globals].
#include "rauschen.gdshaderinc"
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

global uniform sampler2DArray mat_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // rgb Struktur, a Rauheit
global uniform sampler2DArray mat_relief : filter_linear_mipmap_anisotropic, repeat_enable; // rg Normale, b Verschattung
// Schicht (Reihenfolge wie SCHICHTEN in material.py), Breite und Höhe der Kachel in Metern
const vec3 PUTZ = vec3(0.0, 2.0, 2.0);
const vec3 PFLASTER = vec3(1.0, 2.0, 2.0);
const vec3 PLATTEN = vec3(2.0, 2.0, 2.0);
const vec3 GEHWEG = vec3(3.0, 1.8, 1.8);
const vec3 ASPHALT = vec3(4.0, 1.5, 1.5);
const vec3 RISSE = vec3(5.0, 3.4, 3.4);
const vec3 BIBER = vec3(6.0, 1.44, 1.92);
const vec3 FALZ = vec3(7.0, 2.8, 4.3);
const vec3 SCHOTTER = vec3(8.0, 4.2, 4.2);
const vec3 KIES = vec3(9.0, 2.0, 2.0);
const vec3 GRAS = vec3(10.0, 1.4, 1.4);
const vec3 STEIN = vec3(11.0, 3.0, 1.5);
const vec3 BETON = vec3(12.0, 2.7, 2.7);
const vec3 BACKSTEIN = vec3(13.0, 2.3, 2.3);
const vec3 QUADER = vec3(14.0, 2.4, 2.4);
const vec3 KOPFSTEIN = vec3(15.0, 1.9, 1.9);
const vec3 RINDE = vec3(16.0, 1.0, 1.0);
const vec3 HOLZ = vec3(17.0, 1.2, 1.2);
const vec3 JERSEY = vec3(18.0, 0.30, 0.30);
const vec3 DENIM = vec3(19.0, 0.40, 0.40);
const vec3 STRICK = vec3(20.0, 0.20, 0.20);
const vec3 GEWEBE = vec3(21.0, 0.25, 0.25);
const vec3 PLATANE = vec3(22.0, 1.6, 1.6);
const vec3 LEDER = vec3(23.0, 0.30, 0.30);

struct Stoff { vec3 farbe; vec3 relief; float ao; float rau; };
Stoff auspacken(vec4 f, vec4 r) {
	vec2 n = r.xy * 2.0 - 1.0;
	return Stoff(f.rgb * 4.0, vec3(n, sqrt(max(1.0 - dot(n, n), 0.01))), r.b, f.a); // 4 = 1 / STUFE in material.py
}
// farbe ist im Mittel 1: Das Foto bringt nur die Struktur mit, die Farbe kommt vom Haus. p = Meter auf der Fläche.
Stoff stoff(vec2 p, vec3 m) {
	vec3 uv = vec3(p.x / m.y, -p.y / m.z, m.x);
	return auspacken(texture(mat_farbe, uv), texture(mat_relief, uv));
}
// Dasselbe innerhalb von Verzweigungen, px und py = dFdx(p) und dFdy(p) von außerhalb
Stoff stoff(vec2 p, vec3 m, vec2 px, vec2 py) {
	vec3 uv = vec3(p.x / m.y, -p.y / m.z, m.x);
	vec2 kachel = vec2(1.0, -1.0) / m.yz;
	return auspacken(textureGrad(mat_farbe, uv, px * kachel, py * kachel), textureGrad(mat_relief, uv, px * kachel, py * kachel));
}
Stoff mische(Stoff a, Stoff b, float m) { return Stoff(mix(a.farbe, b.farbe, m), mix(a.relief, b.relief, m), mix(a.ao, b.ao, m), mix(a.rau, b.rau, m)); }
// Relief auf eine Fläche legen: n nach außen, t und b in Richtung der beiden Koordinaten von stoff()
vec3 kippen(vec3 relief, float staerke, vec3 n, vec3 t, vec3 b) { return normalize(n * relief.z + (t * relief.x + b * relief.y) * staerke); }
// Kanten von Rahmen, Gesimsen und Bänken: h = Höhe über der Wand in Metern, ort und n im Kameraraum
vec3 beule(vec3 ort, vec3 n, float h) {
	vec3 dx = dFdx(ort), dy = dFdy(ort), a = cross(dy, n), b = cross(n, dx);
	float det = dot(dx, a);
	return normalize(abs(det) * n - sign(det) * (dFdx(h) * a + dFdy(h) * b));
}
vec3 entfaerben(vec3 c, float m) { return mix(c, vec3(dot(c, vec3(0.30, 0.59, 0.11))), m); }

const vec3 GLAS = vec3(0.017, 0.020, 0.024); // Fensterglas: dunkler Raum dahinter, die Spiegelung kommt von der Engine
const float GLASGLANZ = 0.86; // SPECULAR für die Flächen einer Doppelscheibe, zusammen 12 %

vec3 wellen(vec2 p, float zeit) { // Normale einer Wasserfläche im Weltraum
	vec2 g = vec2(0.0);
	for (int i = 0; i < 3; i++) { // drei Wellenzüge: je kleiner, desto schneller und flacher
		float s = float(i);
		vec2 w = p * 1.3 * pow(2.6, s) + vec2(0.7, -0.45) * zeit * (0.6 + 0.5 * s) + s * 13.7;
		g += (vec2(rauschen(w + vec2(0.2, 0.0)), rauschen(w + vec2(0.0, 0.2))) - rauschen(w)) * 0.22 / (1.0 + 0.6 * s);
	}
	return normalize(vec3(-g.x, 1.0, -g.y));
}
// Rasen mit helleren und trockenen Stellen, in boden.gdshader und rasen.gdshader gleich gefärbt
vec3 rasen(vec2 p) {
	return mix(srgb(vec3(0.215, 0.275, 0.150)), srgb(vec3(0.330, 0.352, 0.205)), rauschen(p * 0.35) * 0.6 + rauschen(p * 1.9) * 0.4) * (0.86 + 0.28 * rauschen(p * 0.07 + 30.0));
}
// Schotter der Bahn, in boden.gdshader und gleis.gdshader gleich gefärbt
vec3 schotter(vec2 p) { return srgb(vec3(0.50, 0.475, 0.455)) * (0.80 + 0.36 * (rauschen(p * 0.11) * 0.55 + rauschen(p * 0.63 + 40.0) * 0.45)); }
