// Eisenbahnwagen aus werkzeuge/zuege.py. Türen und Räder bewegt der Shader, was UV und UV2 bedeuten, steht dort im Kopf.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
instance uniform vec3 lack : source_color = vec3(1.0); // Farbe der weißen Flächen, nicht bei allen Wagen
// x, y = Türen links und rechts, 0 zu bis 1 offen; z = Drehung der Räder; w = Licht, Vorzeichen: Ende des Wagens, 1 vorn, -1 hinten,
// Betrag: 1 weiß, 2 rot
instance uniform vec4 zustand = vec4(0.0);
varying vec3 stelle; // im Wagen
varying flat vec3 ton;

void vertex() {
	if (UV.x > 1.5) { // Rad: um seine Achse drehen, vorn ist -z
		vec2 p = vec2(VERTEX.y - UV2.y, -VERTEX.z - UV2.x);
		vec2 n = vec2(NORMAL.y, -NORMAL.z);
		float s = sin(zustand.z);
		float c = cos(zustand.z);
		mat2 dreh = mat2(vec2(c, s), vec2(-s, c));
		p = dreh * p;
		n = dreh * n;
		VERTEX = vec3(VERTEX.x, p.x + UV2.y, -p.y - UV2.x);
		NORMAL = vec3(NORMAL.x, n.x, -n.y);
	} else if (UV.x > 0.5) { // Türflügel: erst ein Stück heraus, dann zur Seite
		float auf = UV2.y > 0.0 ? zustand.y : zustand.x;
		VERTEX.x += UV2.y * 0.055 * smoothstep(0.0, 0.2, auf);
		VERTEX.z -= UV2.x * smoothstep(0.15, 1.0, auf);
	}
	stelle = VERTEX;
	ton = COLOR.rgb;
}

void fragment() {
	vec3 c = srgb(COLOR.rgb);
	bool glas = distance(ton, vec3(0.133, 0.188, 0.239)) < 0.02; // GLAS aus zuege.py
	if (min(ton.r, min(ton.g, ton.b)) > 0.995) {
		c *= lack;
	}
	if (glas) {
		c = fensterglas(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
	} else {
		// Bremsstaub: unten dunkler und etwas brauner, dazu feine Laufspuren
		float staub = 1.0 - smoothstep(0.3, 1.5, stelle.y);
		c *= mix(vec3(1.0), vec3(0.80, 0.74, 0.68), 0.55 * staub);
		c *= 0.95 + 0.08 * rauschen(vec2(stelle.z * 1.7, stelle.y * 0.35));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	float ende = stelle.z < 0.0 ? 1.0 : -1.0;
	if (zustand.w * ende > 0.5) {
		bool weiss = distance(ton, vec3(0.965, 0.973, 0.957)) < 0.012;
		bool rot = distance(ton, vec3(0.831, 0.165, 0.125)) < 0.02;
		if (weiss && abs(zustand.w) < 1.5 || rot && abs(zustand.w) > 1.5) {
			ALBEDO = vec3(0.0);
			EMISSION = weiss ? vec3(1.0, 0.95, 0.80) : vec3(1.0, 0.045, 0.03);
		}
	}
}
