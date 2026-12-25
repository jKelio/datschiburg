// Dachziegel in versetzten Reihen. d = Meter in der Dachebene (quer, bergauf), fw = Meter je Bildpunkt.
const float REIHE = 0.34;
const float BREITE = 0.30;

vec3 ziegel(vec3 c, vec2 d, float fw, float flecken) {
	float nah = 1.0 - smoothstep(0.07, 0.24, fw);
	float reihe = floor(d.y / REIHE);
	vec2 z = vec2(d.x / BREITE + 0.5 * mod(reihe, 2.0), d.y / REIHE);
	vec2 f = fract(z);
	float kante = 1.0 - smoothstep(0.0, 0.10 + fw / REIHE, f.y); // Schatten unter jeder Reihe
	float fuge = 1.0 - smoothstep(0.02, 0.05 + fw / BREITE, min(f.x, 1.0 - f.x));
	c *= mix(1.0, (0.86 + 0.26 * zufall(floor(z))) * (1.0 - 0.34 * kante) * (1.0 - 0.14 * fuge), nah);
	return mix(c, c * vec3(0.80, 0.82, 0.76), smoothstep(0.45, 0.85, flecken) * 0.6); // Moos und Ruß
}

// Backstein mit Mörtelfugen. Aus der Ferne bleiben nur Ausbesserungen und verwitterte Stellen übrig.
vec3 backstein(vec3 c, vec2 d, float fw) {
	const vec2 STEIN = vec2(0.36, 0.115);
	float nah = 1.0 - smoothstep(0.025, 0.085, fw);
	float reihe = floor(d.y / STEIN.y);
	vec2 z = vec2(d.x / STEIN.x + 0.5 * mod(reihe, 2.0) + 0.3 * zufall(vec2(reihe, 7.0)), d.y / STEIN.y);
	vec2 f = fract(z);
	float fuge = max(1.0 - smoothstep(0.0, 0.14 + fw / STEIN.y, f.y), 1.0 - smoothstep(0.0, 0.05 + fw / STEIN.x, f.x));
	float brand = zufall(floor(z)); // jeder Stein ist anders gebrannt
	vec3 stein = c * mix(vec3(0.78, 0.70, 0.66), vec3(1.10, 1.08, 1.04), sqrt(brand));
	c = mix(c, mix(stein, c * vec3(1.06, 1.12, 1.16), fuge * 0.75), nah);
	float fleck = rauschen(d * vec2(0.35, 0.60)) * 0.55 + rauschen(d * vec2(1.7, 3.1)) * 0.45;
	return c * mix(vec3(0.84, 0.81, 0.78), vec3(1.10, 1.10, 1.09), smoothstep(0.15, 0.85, fleck));
}
