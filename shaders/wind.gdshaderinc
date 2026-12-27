// Wind in Bäumen und Hecken, für Holz und Laub gleich, damit Zweige an ihren Ästen bleiben.
// h = Höhe im Modell, zweig = Zufall und Ausschlag (0 am Ast, 1 an der Spitze), Ergebnis im Weltraum
vec3 wind(vec3 ort, float h, vec2 zweig) {
	float bahn = dot(ort.xz, vec2(0.13, 0.08));
	float boe = 0.55 + 0.45 * sin(TIME * 0.37 + bahn * 0.6) * sin(TIME * 0.23 + 1.7);
	float krone = smoothstep(1.5, 9.0, h);
	vec2 weg = vec2(0.075, 0.045) * krone * (sin(TIME * 1.1 + bahn) + 0.35 * sin(TIME * 2.3 + bahn * 2.1 + h * 0.6)) * boe;
	float w = zweig.x * 40.0;
	vec3 flattern = vec3(sin(TIME * 2.7 + w), 0.7 * sin(TIME * 3.4 + w * 1.7), cos(TIME * 2.2 + w * 1.3)) * 0.032 * zweig.y * boe;
	return vec3(weg.x, 0.0, weg.y) + flattern;
}
