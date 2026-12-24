// Gemeinsame Comic-Beleuchtung: zwei klare Helligkeitsstufen statt weicher Verlaeufe.
vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }
float zufall(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float stufe = smoothstep(0.0, 0.08, ndl) * 0.78 + smoothstep(0.5, 0.58, ndl) * 0.22;
	float schatten = smoothstep(0.25, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += stufe * schatten * LIGHT_COLOR / PI;
}
