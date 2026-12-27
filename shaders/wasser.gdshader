// Wasserspiegel der Bäche und Kanäle. Das Netz schreibt werkzeuge/gebiet_bauen.gd, die Ufer baut quays.gd.
shader_type spatial;
#include "material.gdshaderinc"
varying vec3 welt;

void vertex() { welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(wellen(welt.xz, TIME), 0.0)).xyz);
	ALBEDO = vec3(0.030, 0.050, 0.042);
	ROUGHNESS = 0.06;
}
