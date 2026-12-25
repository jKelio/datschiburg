// Lichter der Ampeln: Scheiben vor den Gehäusen aus moebel.py, aufgestellt von signal_lamps.gd. Das leuchtende ist hell und
// hat einen Hof, die anderen sind dunkles Glas. In der Ferne wird das leuchtende nie kleiner als ein paar Bildpunkte, damit
// man es noch erkennt. Gezeichnet wird nach den Tuschelinien, sonst lägen diese darüber.
// COLOR = Farbe des Lichts, INSTANCE_CUSTOM = (0 rund, 1 Figur steht, 2 Figur geht; 1 = leuchtet; Radius in Metern)
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
#include "toon.gdshaderinc"
const float HOF = 2.1; // so weit reicht der Schein, gemessen am Glas
varying flat vec3 art;
varying flat float fern;

void vertex() {
	art = INSTANCE_CUSTOM.xyz;
	fern = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	float punkt = 2.0 * fern / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // so groß ist dort ein Bildpunkt
	VERTEX.xy *= HOF * (art.y > 0.5 ? max(art.z, 2.4 * punkt) : art.z) * step(fern, 260.0);
}

float strich(vec2 p, vec2 a, vec2 b, float dicke) {
	vec2 d = b - a;
	return distance(p, a + d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)) - dicke;
}

// Abstand zur Figur, innen negativ
float figur(vec2 p, bool geht) {
	float d = distance(p, vec2(geht ? 0.05 : 0.0, 0.62)) - 0.19;
	if (geht) {
		d = min(d, strich(p, vec2(0.03, 0.30), vec2(-0.02, 0.0), 0.15));
		d = min(d, min(strich(p, vec2(-0.02, -0.05), vec2(0.34, -0.74), 0.09), strich(p, vec2(-0.02, -0.05), vec2(-0.34, -0.70), 0.09)));
		return min(d, min(strich(p, vec2(0.05, 0.28), vec2(0.38, -0.02), 0.07), strich(p, vec2(0.03, 0.28), vec2(-0.32, 0.0), 0.07)));
	}
	d = min(d, strich(p, vec2(0.0, 0.28), vec2(0.0, 0.0), 0.17));
	d = min(d, strich(vec2(abs(p.x), p.y), vec2(0.10, -0.05), vec2(0.10, -0.76), 0.08));
	return min(d, strich(vec2(abs(p.x), p.y), vec2(0.24, 0.28), vec2(0.30, -0.14), 0.065));
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0) * HOF;
	float r = length(p), rand = fwidth(p.x);
	float glas = 1.0 - smoothstep(1.0 - rand, 1.0 + rand, r);
	vec3 farbe = srgb(COLOR.rgb);
	bool an = art.y > 0.5;
	vec3 licht = an ? mix(farbe, vec3(1.0), 0.45 * smoothstep(0.75, 0.0, r)) : mix(vec3(0.012), farbe, 0.05) + 0.05 * smoothstep(0.35, 0.0, distance(p, vec2(-0.35, 0.45)));
	if (art.x > 0.5) {
		float form = 1.0 - smoothstep(-rand, rand, figur(p, art.x > 1.5));
		form = max(form, smoothstep(22.0, 40.0, fern)); // weit weg zählt nur noch die Farbe
		licht = an ? mix(vec3(0.012), mix(farbe, vec3(1.0), 0.12), form) : mix(vec3(0.012), farbe, 0.05 * form);
	}
	float schein = an ? 0.42 * pow(clamp((HOF - r) / (HOF - 1.0), 0.0, 1.0), 2.0) : 0.0;
	ALBEDO = an ? mix(farbe, licht, glas) : licht;
	ALPHA = max(glas * (an ? 1.0 : 1.0 - smoothstep(30.0, 60.0, fern)), schein);
}
