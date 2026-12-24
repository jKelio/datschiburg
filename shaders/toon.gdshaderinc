// Gemeinsame Comic-Beleuchtung: zwei klare Helligkeitsstufen, darunter ein leichter echter Verlauf.
#include "rauschen.gdshaderinc"
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

// Fensterglas: unten spiegelt es die Häuser gegenüber, oben den Himmel, flach gesehen stärker.
// blick = Richtung von der Scheibe zum Auge, n = Normale der Wand, beide in Weltkoordinaten
vec3 spiegelbild(vec3 blick) { return mix(srgb(vec3(0.44, 0.43, 0.42)), srgb(vec3(0.62, 0.77, 0.90)), clamp(-blick.y * 1.8 + 0.25, 0.0, 1.0)); }
float streiflicht(vec3 blick, vec3 n) { return pow(1.0 - clamp(dot(blick, n), 0.0, 1.0), 2.5); }
vec3 fensterglas(vec3 blick, vec3 n) { return mix(vec3(0.026, 0.036, 0.050), spiegelbild(blick), 0.16 + 0.60 * streiflicht(blick, n)); }

// Bäche, Kanäle und Becken; p = Stelle in Metern, zeit = TIME, nah = 1 in der Nähe
vec3 wasserfarbe(vec2 p, vec3 blick, float zeit, float nah) {
	vec2 w = p * 1.3;
	vec3 wn = normalize(vec3(rauschen(w + zeit * 0.9) - 0.5, 2.6, rauschen(w * 1.1 + 31.0 - zeit * 0.7) - 0.5));
	vec3 flut = mix(srgb(vec3(0.24, 0.36, 0.33)), srgb(vec3(0.62, 0.77, 0.88)), 0.12 + 0.75 * streiflicht(blick, wn));
	return flut + 0.10 * smoothstep(0.70, 0.78, rauschen(w * 1.7 + zeit * vec2(0.8, 0.5))) * nah;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float stufe = smoothstep(0.0, 0.08, ndl) * 0.78 + smoothstep(0.5, 0.58, ndl) * 0.22;
	stufe = mix(stufe, clamp(ndl * 1.12, 0.0, 1.0), 0.4);
	float schatten = smoothstep(0.25, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += stufe * schatten * LIGHT_COLOR / PI;
}
