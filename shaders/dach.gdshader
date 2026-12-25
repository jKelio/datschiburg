// Dächer: Ziegel, auf wenig geneigten Flächen Blechbahnen, auf flachen Kies.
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
	if (n.y < 0.945) {
		c = ziegel(c, d, fw, flecken);
	} else if (n.y < 0.985) {
		float falz = abs(fract(d.x / 0.6) - 0.5) * 0.6;
		c *= 1.0 - 0.22 * (1.0 - smoothstep(0.015, 0.03 + fw, falz)) * (1.0 - smoothstep(0.07, 0.24, fw));
		c *= 0.92 + 0.14 * flecken;
	} else {
		float korn = 1.0 - smoothstep(0.03, 0.12, fwidth(welt.x) + fwidth(welt.z));
		c *= 0.86 + 0.22 * flecken + 0.08 * (zufall(floor(welt.xz * 7.0)) - 0.5) * korn;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
