// Durchsichtige Scheiben und Abdeckungen von Lampen. Die Farbe der Ecken ist die Tönung, Alpha sagt, wie viel Licht das Glas
// schluckt. Vormultipliziert, denn die Spiegelung bleibt hell, auch wo das Glas fast alles durchlässt.
shader_type spatial;
render_mode blend_premul_alpha;
#include "material.gdshaderinc"
#include "tuer.gdshaderinc"
uniform float weit = 70.0; // ab hier ist das Glas ganz dunkel, dahinter fehlt dann der Innenraum

void vertex() {
	mat4 lage = tuerlage(VERTEX, UV2);
	VERTEX = (lage * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(lage) * NORMAL;
}

void fragment() {
	float dicht = mix(COLOR.a, 1.0, smoothstep(weit * 0.5, weit, length(VERTEX)));
	float spiegel = 0.08 + 0.92 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = srgb(COLOR.rgb) * dicht;
	METALLIC = step(0.999, COLOR.a); // Spiegel
	ROUGHNESS = 0.03;
	SPECULAR = GLASGLANZ;
	ALPHA = 1.0 - (1.0 - dicht) * (1.0 - spiegel);
}
