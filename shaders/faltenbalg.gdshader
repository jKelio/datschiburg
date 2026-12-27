// Faltenbalg zwischen zwei Teilen der Straßenbahn. Seine beiden Enden kleben an den Nachbarn und drehen sich mit ihnen, so bleibt
// er auch in engen Kurven und an Neigungen geschlossen.
shader_type spatial;
render_mode cull_disabled;
#include "material.gdshaderinc"
instance uniform vec4 vorn = vec4(0.0, 0.0, -0.44, 0.0); // Ort des vorderen Endes und seine Drehung
instance uniform vec4 hinten = vec4(0.0, 0.0, 0.44, 0.0);
varying vec2 lage; // Höhe und Stelle entlang der Bahn
varying float innen;

void vertex() {
	float f = VERTEX.z + 0.5;
	lage = vec2(VERTEX.y, VERTEX.z);
	innen = step(COLOR.a, 0.09) < 0.5 ? 1.0 : 0.0; // helle Verkleidung des Durchgangs
	float w = mix(vorn.w, hinten.w, f);
	vec2 d = vec2(cos(w), sin(w));
	vec3 o = mix(vorn.xyz, hinten.xyz, f);
	VERTEX = o + vec3(VERTEX.x * d.x, VERTEX.y, -VERTEX.x * d.y);
	NORMAL = vec3(NORMAL.x * d.x + NORMAL.z * d.y, NORMAL.y, -NORMAL.x * d.y + NORMAL.z * d.x);
}

void fragment() {
	float falte = 0.5 + 0.5 * cos(lage.y * TAU * 9.0); // 1 in den Rillen
	ALBEDO = mix(vec3(0.026, 0.027, 0.028) * mix(1.2, 0.35, falte), vec3(0.42), innen);
	EMISSION = vec3(0.12) * innen;
	ROUGHNESS = 0.8;
	AO = mix(1.0 - 0.5 * falte, 0.4, innen);
}
