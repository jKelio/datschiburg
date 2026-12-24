// Einfarbige Flaechen mit Vertexfarbe: Wahrzeichen, Fahrzeuge, Requisiten.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
uniform vec3 lack : source_color = vec3(1.0);

void fragment() {
	ALBEDO = srgb(COLOR.rgb) * lack;
	ROUGHNESS = 1.0;
}
