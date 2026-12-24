// Tuschelinien: Kanten aus Tiefe und Oberflächenrichtung (braucht den Forward+-Renderer).
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D richtung : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 tusche : source_color = vec3(0.13, 0.11, 0.15);
uniform float staerke = 0.85;
uniform float breite = 1.15;

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

// Kehrwert der Entfernung. Auf einer ebenen Fläche ändert er sich von Bildpunkt zu Bildpunkt gleichmäßig,
// auch wenn man sie ganz flach sieht. Jede Abweichung davon ist also eine echte Kante.
float naehe(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(tiefe, uv).r, 1.0);
	return -v.w / v.z;
}
vec3 flaeche(vec2 uv) { return normalize(texture(richtung, uv).xyz * 2.0 - 1.0); }

// Tiefensprung quer über den Bildpunkt, 0 bis 1.
// Die Kantenglättung mischt am Rand die Tiefe beider Seiten. Verglichen wird deshalb über den Rand hinweg (weit),
// und der Anteil in nächster Nähe (nah) sagt, wie viel von der Linie auf diesen Bildpunkt entfällt.
// So bleibt sie an schrägen Kanten gleichmäßig, und Splitter von einem Bildpunkt zählen nicht.
float sprung(vec2 uv, vec2 o, float mitte, mat4 inv) {
	float a = naehe(uv - o, inv), b = naehe(uv + o, inv);
	float aa = naehe(uv - 2.0 * o, inv), bb = naehe(uv + 2.0 * o, inv);
	float neigung = abs(a - aa) < abs(bb - b) ? a - aa : bb - b;
	float nah = abs(b - a - 2.0 * neigung), weit = abs(bb - aa - 4.0 * neigung);
	return min(nah / max(weit, 0.0000001), 1.0) * smoothstep(0.009, 0.026, weit / mitte);
}

// Knick zwischen zwei Flächen, 0 bis 1: ab etwa 40 Grad sichtbar, ab 60 Grad voll
float knick(vec3 a, vec3 b) { return smoothstep(0.25, 0.55, 1.0 - dot(a, b)); }

void fragment() {
	vec2 px = max(1.0, round(breite * VIEWPORT_SIZE.y / 1080.0)) / VIEWPORT_SIZE;
	vec4 ort = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(tiefe, SCREEN_UV).r, 1.0);
	vec2 blick = -ort.xy / ort.z;
	float mitte = max(-ort.w / ort.z, 0.00001);
	float m = 1.0 / mitte;
	vec4 hier = texture(richtung, SCREEN_UV);
	vec3 n = normalize(hier.xyz * 2.0 - 1.0);
	float laub = 1.0 - smoothstep(0.55, 0.75, hier.a); // Laub gibt sich durch geringere Rauheit zu erkennen
	float td = 0.0, nd = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 o = i == 0 ? vec2(px.x, 0.0) : vec2(0.0, px.y);
		td = max(td, sprung(SCREEN_UV, o, mitte, INV_PROJECTION_MATRIX));
		vec3 a = flaeche(SCREEN_UV - o), b = flaeche(SCREEN_UV + o);
		float k = min(knick(a, b), max(knick(a, n), knick(b, n))); // liegt n dazwischen, ist es eine Rundung und keine Kante
		// Zwei Flächen schneiden sich entlang a × b, hier als Richtung im Bild. Gemessen wird nur quer dazu. Sonst bekäme
		// jede Treppenstufe einer schrägen Kante einen Punkt, und jedes Ende eines schmalen Streifens auch.
		vec3 schnitt = cross(a, b);
		vec2 verlauf = abs(schnitt.xy + schnitt.z * blick);
		if (k > 0.0 && (i == 0 ? verlauf.y >= verlauf.x : verlauf.x >= verlauf.y)) {
			// Schmale Streifen, etwa der Versatz zwischen zwei Häusern, bekommen umso weniger Tusche, je schmaler sie erscheinen.
			// Das muss langsam gehen: Schräg gesehen ist ein Streifen mal 3, mal 4 Punkte breit, sonst wird die Linie gestrichelt.
			float rand = 0.0;
			for (int w = 2; w < 10; w++) rand += knick(flaeche(SCREEN_UV - float(w) * o), flaeche(SCREEN_UV + float(w) * o)) / 8.0;
			nd = max(nd, k * rand);
		}
	}
	nd *= 1.0 - smoothstep(60.0, 190.0, m);
	float a = max(td * (1.0 - smoothstep(220.0, 520.0, m)), nd * 0.8);
	a *= 1.0 - 0.65 * laub; // in der Krone nur zarte Striche, der Umriss bleibt kräftig
	ALBEDO = tusche;
	ALPHA = m > 1500.0 ? td * 0.25 : a * staerke;
}
