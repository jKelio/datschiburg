// Wasserspiegel der Bäche und Kanäle. Das Netz schreibt werkzeuge/gebiet_bauen.gd, das Ufer malt boden.gdshader.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 blick = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	ALBEDO = wasserfarbe(welt.xz, blick, TIME, 1.0 - smoothstep(0.02, 0.10, max(fwidth(welt.x), fwidth(welt.z))));
	ROUGHNESS = 1.0;
}
