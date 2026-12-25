// Laub: jede Fläche trägt ein Büschel gezeichneter Blätter, das sich leicht im Wind bewegt.
// UV = Lage auf der Fläche (-1 bis 1), UV2.x = Zufallswert, COLOR = Grundton
shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "toon.gdshaderinc"
varying vec3 richtung;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = sin(TIME * 1.3 + w.x * 0.35 + w.z * 0.27) + 0.5 * sin(TIME * 2.9 + w.y * 1.7 + UV2.x);
	VERTEX.xz += vec2(0.030, 0.018) * wind * smoothstep(2.5, 6.0, VERTEX.y);
	richtung = MODELVIEW_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float fw = min(fwidth(UV.x), fwidth(UV.y));
	vec2 g = UV * 2.6;
	vec2 feld = floor(g);
	float d = 1.0, ton = 0.5;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 z = feld + vec2(float(x), float(y));
			if (length(z + 0.5) > 2.55) continue;
			float a = zufall(z + UV2.x), b = zufall(z + UV2.x + 31.7);
			vec2 p = g - z - 0.5 - (vec2(a, b) - 0.5) * 0.7;
			float w = b * 6.2832;
			p = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * p;
			float blatt = length(vec2(p.x, p.y * (1.7 + 0.8 * p.x))) - 0.62; // eiförmig, vorne spitz
			if (blatt < d) { d = blatt; ton = a; }
		}
	}
	// Flächen, die man fast von der Kante sieht, gäben lange Striche: ihre Blätter schrumpfen
	float schraeg = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW));
	d += 0.8 * (1.0 - smoothstep(0.20, 0.80, schraeg));
	if (d > fw * 1.2) discard; // aus der Ferne wachsen die Blätter zusammen, statt zu flimmern
	vec3 c = srgb(COLOR.rgb) * (0.78 + 0.44 * ton);
	c = mix(c, c * vec3(1.25, 1.12, 0.70), step(0.82, ton) * 0.5);
	ALBEDO = c;
	NORMAL = normalize(richtung);
	ROUGHNESS = 0.5; // Kennzeichen für kontur.gdshader, Glanz ist ohnehin abgeschaltet
}
