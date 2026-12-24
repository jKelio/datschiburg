// Ziegeldaecher: feine Reihen, damit grosse Flaechen nicht leer wirken.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec3 c = srgb(COLOR.rgb);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (n.y < 0.98) {
		float fw = fwidth(welt.y) * 1.2 + 0.01;
		float reihe = fract(welt.y / 0.42);
		float linie = smoothstep(0.16, 0.0, min(reihe, 1.0 - reihe) * 0.42 / max(fw, 0.05) * 0.16);
		c *= 1.0 - 0.17 * linie * (1.0 - smoothstep(0.12, 0.3, fw));
		c *= 0.94 + 0.12 * zufall(floor(vec2(welt.x + welt.z, welt.y / 0.42) * vec2(0.6, 1.0)));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
