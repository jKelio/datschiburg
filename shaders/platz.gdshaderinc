// Muster des Rathausplatzes, für den Boden selbst und für sein Spiegelbild (strahlen.glsl)
float linie(float d, float breite, float fw) { return 1.0 - smoothstep(breite - fw, breite + fw, abs(d)); }
float innen(float d, float fw) { return smoothstep(-fw, fw, d); }

// Dunkles Pflaster mit Wellenbändern, Medaillon und Kreismuster. Rückgabe: Anteil der hellen Steine
float muster(vec2 p, float gleis_x, float fw) {
	float hell = 0.0;
	const float MITTE = -23.7;
	if (p.x > -30.0 && p.x < gleis_x - 4.0) { // Wellenbänder in Richtung Rathaus
		for (int i = 0; i < 4; i++) {
			float y = p.y - (MITTE + (i < 2 ? -1.0 : 1.0) * (i % 2 == 0 ? 11.5 : 19.5));
			hell = max(hell, linie(y, 1.25, fw) * (1.0 - linie(y - 0.72 * sin(p.x * 1.75), 0.24, fw)));
		}
	}
	vec2 q = p - vec2(-7.0, MITTE);
	float r = length(q);
	hell = max(hell, linie(r - 3.75, 0.28, fw) * step(0.12, abs(fract(atan(q.y, q.x) / 6.2832 + 0.13) - 0.5)));
	if (r < 3.1) {
		float ro = 1.55;
		float a = length(q - vec2(0.0, ro)) - ro, b = length(q + vec2(0.0, ro)) - ro;
		float s = q.x > 0.0 ? min(1.0, a / fw) : max(-1.0, -b / fw);
		hell = max(hell, clamp(s * 0.5 + 0.5, 0.0, 1.0) * (1.0 - smoothstep(3.0 - fw, 3.0 + fw, r)));
	}
	if (p.x < -31.0) { // Kreise und Sterne im westlichen Teil
		float rr = length(mod(p, 5.2) - 2.6);
		hell = max(hell, max(1.0 - smoothstep(0.62 - fw, 0.62 + fw, rr), smoothstep(2.6 - fw, 2.6 + fw, rr) * 0.95));
	}
	return hell;
}
