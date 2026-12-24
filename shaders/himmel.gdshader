// Comic-Himmel mit flächigen Wolken.
shader_type sky;
#include "rauschen.gdshaderinc"
uniform vec3 oben : source_color = vec3(0.22, 0.47, 0.77);
uniform vec3 unten : source_color = vec3(0.74, 0.86, 0.93);

float wolken(vec2 p) {
	float w = 0.0, staerke = 0.5;
	for (int i = 0; i < 5; i++) {
		w += rauschen(p) * staerke;
		p = p * 2.07 + vec2(3.1, 7.7);
		staerke *= 0.5;
	}
	return w;
}

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(unten, oben, pow(y, 0.55));
	if (EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.18) * 1.35 + vec2(TIME * 0.004, 2.3);
		float w = wolken(p);
		float decke = smoothstep(0.52, 0.60, w) * smoothstep(0.02, 0.18, EYEDIR.y);
		// Die sonnenabgewandte Seite jeder Wolke liegt im Schatten
		float dicke = wolken(p + normalize(vec2(LIGHT0_DIRECTION.xz) + 0.001) * 0.11) - w;
		vec3 wolke = mix(vec3(0.99, 0.985, 0.97), vec3(0.76, 0.82, 0.89), smoothstep(-0.02, 0.09, dicke + (w - 0.62) * 0.35));
		c = mix(c, wolke, decke * 0.94);
	}
	if (LIGHT0_ENABLED) {
		float s = dot(EYEDIR, LIGHT0_DIRECTION);
		c = mix(c, vec3(1.0, 0.97, 0.85), smoothstep(0.9993, 0.9995, s) + 0.18 * pow(max(s, 0.0), 24.0));
	}
	COLOR = EYEDIR.y < 0.0 ? unten : c;
}
