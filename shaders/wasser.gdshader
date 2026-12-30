// Wasserspiegel der Bäche und Kanäle, gerechnet in quays.gd: UV = Strömung nach Ost und Süd in m/s, UV2 = Tiefe in Metern und Anteil Schaum.
// Das Wasser ist undurchsichtig gezeichnet, sonst gäbe es darin keine Spiegelungen. Den Grund und die Mauer darunter findet der gebrochene Blickstrahl.
shader_type spatial;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
uniform sampler2D wellenbild : filter_linear_mipmap_anisotropic, repeat_enable; // material.py: rg Neigung, b Höhe, a Schaum, 4 m groß
uniform sampler2D ufer : filter_linear, repeat_disable; // Abstand zum Ufer, wie in boden.gdshader
uniform vec4 schwimmer = vec4(0.0); // Stelle (Ost, Süd) und Geschwindigkeit
uniform float aufgewuehlt = 0.0;
const vec2 ECKE = vec2(-1000.0, -600.0);
const float SEITE = 1600.0;
const float KACHEL = 4.0;
varying vec3 welt;
varying vec2 strom;
varying vec2 grund;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	strom = UV;
	grund = UV2;
}

float land(vec2 p) { return (textureLod(ufer, (p - ECKE) / SEITE, 0.0).r - 0.5) * 8.0; } // Meter bis zum Ufer, an Land negativ

// Ein Bild, das mit der Strömung treibt. Es wird dabei verzerrt, darum laufen zwei davon versetzt und blenden ineinander über.
struct Zug { vec2 neigung; float hoehe; float schaum; };
Zug treiben(vec2 p, vec2 v, float mal, float dauer, float dichte, vec2 px, vec2 py) {
	float lauf = TIME / dauer;
	Zug z = Zug(vec2(0.0), 0.0, 0.0);
	float summe = 0.0;
	for (int i = 0; i < 2; i++) {
		float nun = lauf + 0.5 * float(i), teil = fract(nun), runde = floor(nun);
		float anteil = 1.0 - abs(2.0 * teil - 1.0);
		vec2 q = (p - v * (teil - 0.5) * dauer) * mal / KACHEL + vec2(0.37, 0.61) * (runde + 7.0 * float(i));
		vec4 b = textureGrad(wellenbild, q, px * mal / KACHEL, py * mal / KACHEL);
		z.neigung += (b.rg - 0.5) * 1.6 * anteil;
		z.hoehe += (b.b - 0.5) * anteil;
		float rand = 0.05 + 0.25 * clamp(length(px) * mal, 0.0, 1.0);
		z.schaum += smoothstep(1.0 - dichte - rand, 1.0 - dichte + rand, b.a) * step(0.001, dichte) * anteil;
		summe += anteil * anteil;
	}
	z.neigung /= sqrt(summe); // beim Überblenden mitteln sich die Wellen sonst weg
	z.hoehe /= sqrt(summe);
	return z;
}

void fragment() {
	vec2 p = welt.xz, px = dFdx(p), py = dFdy(p);
	float fw = max(length(px), length(py));
	float schnell = length(strom), rauh = grund.y;
	float bis_ufer = land(p);
	vec3 blick = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);

	// Wellen: große und kleine, die mit und gegen die Strömung laufen
	float unruhe = 0.10 + 0.34 * smoothstep(0.0, 1.4, schnell) + 1.1 * rauh;
	float schaumig = clamp(0.86 * rauh + 0.34 * smoothstep(0.30, 0.0, bis_ufer) * smoothstep(0.9, 1.6, schnell), 0.0, 0.93);
	Zug gross = treiben(p, strom + vec2(0.09, -0.06), 0.55, 3.7, schaumig, px, py);
	Zug klein = treiben(p.yx + 5.3, strom.yx * 0.92 - vec2(0.07, 0.11), 1.7, 2.3, schaumig * 0.7, px.yx, py.yx);
	vec2 neigung = (gross.neigung * 0.62 + klein.neigung.yx * 0.55) * unruhe;
	float schaum = max(gross.schaum, 0.7 * klein.schaum) * smoothstep(0.02, 0.16, schaumig);

	// Ringe und Bugwelle um den Schwimmer
	if (aufgewuehlt > 0.0) {
		vec2 weg = p - schwimmer.xy;
		float r = length(weg) + 0.001;
		if (r < 7.0) {
			vec2 fahrt = schwimmer.zw - strom;
			float tempo = length(fahrt);
			neigung += weg / r * sin(r * 11.0 - TIME * 7.5) * 0.30 * exp(-r * 1.1) * aufgewuehlt;
			vec2 voraus = fahrt / max(tempo, 0.01);
			float hinten = -dot(weg, voraus), seite = dot(weg, vec2(-voraus.y, voraus.x));
			float arm = (abs(seite) - 0.22 - 0.36 * max(hinten, 0.0)) / (0.13 + 0.06 * max(hinten, 0.0));
			float keil = -arm * exp(-arm * arm) * exp(-max(hinten, 0.0) * 0.45) * smoothstep(-0.6, 0.2, hinten) * smoothstep(0.3, 1.6, tempo) * aufgewuehlt;
			neigung += vec2(-voraus.y, voraus.x) * sign(seite) * keil * 0.9;
			float gischt = exp(-r * r * 6.0) * smoothstep(0.4, 2.0, tempo) * 0.6 + 0.30 * exp(-arm * arm * 2.5) * exp(-max(hinten, 0.0) * 1.3) * smoothstep(0.0, 0.3, hinten) * smoothstep(1.0, 2.4, tempo);
			float muster = textureLod(wellenbild, (p - schwimmer.xy) * 0.62 + vec2(0.31, 0.17) * floor(TIME * 5.0), 0.0).a;
			schaum = max(schaum, aufgewuehlt * smoothstep(1.0 - gischt - 0.12, 1.0 - gischt + 0.12, muster) * smoothstep(0.03, 0.2, gischt));
		}
	}
	vec3 n = normalize(vec3(-neigung.x, 1.0, -neigung.y));
	if (dot(n, blick) > -0.02) n = normalize(n - blick * (dot(n, blick) + 0.02)); // flach gesehen zeigen Rückseiten von Wellen sonst nach unten

	// Blick auf den Grund: Kies mit Algen oder die Mauer daneben
	vec3 strahl = refract(blick, normalize(vec3(n.x * 0.5, n.y, n.z * 0.5)), 0.75);
	float tief = max(grund.x, 0.05), weit = tief / max(-strahl.y, 0.25);
	float dort = land(p + strahl.xz * weit);
	bool mauer = dort < 0.0 && bis_ufer > 0.0;
	if (mauer) {
		weit *= bis_ufer / (bis_ufer - dort);
		float naeher = land(p + strahl.xz * weit);
		weit *= clamp(1.0 + naeher / max(bis_ufer - naeher, 0.05), 0.5, 1.6);
		weit = min(weit, tief / max(-strahl.y, 0.25));
	}
	vec2 q = p + strahl.xz * weit;
	float hoch = -strahl.y * weit;
	vec3 unten;
	if (mauer) {
		vec2 wand = vec2(q.x * 0.8 + q.y * 0.6, -hoch);
		unten = srgb(vec3(0.40, 0.41, 0.33)) * stoff(wand, QUADER, vec2(fw), vec2(fw)).farbe * mix(1.0, 0.55, rauschen(wand * 3.0));
	} else {
		unten = mix(srgb(vec3(0.47, 0.43, 0.35)), srgb(vec3(0.23, 0.24, 0.14)), smoothstep(0.35, 0.70, rauschen(q * 0.6) * 0.6 + rauschen(q * 2.7) * 0.4)) * stoff(q, SCHOTTER, px, py).farbe;
		vec2 wackeln = n.xz * 0.25;
		float netz = min(textureGrad(wellenbild, (q - vec2(0.05, 0.08) * TIME) * 0.36 + wackeln, px * 0.7, py * 0.7).a, textureGrad(wellenbild, (q.yx + vec2(0.07, -0.04) * TIME) * 0.29 + 0.4 - wackeln, px * 0.7, py * 0.7).a);
		unten *= 0.85 + 0.75 * smoothstep(0.45, 0.95, netz); // Lichtnetz der Sonne auf dem Grund: Es bleibt stehen und zittert, wenn das Wasser darüber fließt
	}
	unten *= smoothstep(-0.1, 0.5, mauer ? 0.6 : dort);
	vec3 durch = exp(-vec3(0.40, 0.21, 0.29) * (weit + hoch * 0.8));
	vec3 trueb = vec3(0.021, 0.040, 0.031) * (1.0 + 0.5 * gross.hoehe);
	float f = 0.02 + 0.98 * pow(1.0 - clamp(-dot(n, blick), 0.0, 1.0), 5.0);
	vec3 c = (unten * durch + trueb * (1.0 - durch.g)) * (1.0 - f);

	schaum = clamp(schaum, 0.0, 1.0);
	ALBEDO = mix(c, vec3(0.62, 0.66, 0.65), schaum);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.05, 0.05 + 0.5 * unruhe, smoothstep(0.03, 0.7, fw)), 0.85, schaum); // was an Wellen im Bildpunkt verschwindet, macht ihn matter
	SPECULAR = mix(0.354, 0.3, schaum); // zwei Prozent, senkrecht gesehen
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
}
