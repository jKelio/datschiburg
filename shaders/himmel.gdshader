// Comic-Himmel mit flaechigen Wolken.
shader_type sky;
uniform vec3 oben : source_color = vec3(0.16, 0.46, 0.80);
uniform vec3 unten : source_color = vec3(0.68, 0.86, 0.95);

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return n(p) * 0.5 + n(p * 2.1 + 3.1) * 0.27 + n(p * 4.3 + 7.7) * 0.15 + n(p * 9.1) * 0.08; }

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(unten, oben, pow(y, 0.55));
	if (EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.18) * 1.55 + vec2(TIME * 0.004, 2.3);
		float w = fbm(p), w2 = fbm(p + vec2(0.05, 0.09));
		float decke = smoothstep(0.545, 0.565, w) * smoothstep(0.02, 0.16, EYEDIR.y);
		c = mix(c, mix(vec3(1.0), vec3(0.80, 0.88, 0.95), smoothstep(0.0, 0.03, w2 - w + 0.012)), decke * 0.95);
	}
	if (LIGHT0_ENABLED) {
		float s = dot(EYEDIR, LIGHT0_DIRECTION);
		c = mix(c, vec3(1.0, 0.97, 0.85), smoothstep(0.9993, 0.9995, s));
	}
	COLOR = EYEDIR.y < 0.0 ? unten : c;
}
