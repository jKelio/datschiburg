// Tuschelinien: Kanten aus Tiefe und Oberflaechenrichtung (braucht den Forward+-Renderer).
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D richtung : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 tusche : source_color = vec3(0.13, 0.11, 0.15);
uniform float staerke = 0.85;
uniform float breite = 1.15;

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

float linear(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(tiefe, uv).r, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = breite * max(1.0, VIEWPORT_SIZE.y / 1080.0) / VIEWPORT_SIZE;
	float m = linear(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 nm = texture(richtung, SCREEN_UV).xyz * 2.0 - 1.0;
	vec2 o[4] = {vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y)};
	float summe = 0.0, kante = 0.0;
	for (int i = 0; i < 4; i++) {
		summe += linear(SCREEN_UV + o[i], INV_PROJECTION_MATRIX) - m;
		vec3 n = texture(richtung, SCREEN_UV + o[i]).xyz * 2.0 - 1.0;
		kante = max(kante, 1.0 - dot(normalize(n), normalize(nm)));
	}
	float td = smoothstep(0.012, 0.035, abs(summe) / m);
	float nd = smoothstep(0.25, 0.55, kante) * (1.0 - smoothstep(60.0, 190.0, m));
	float a = max(td * (1.0 - smoothstep(220.0, 520.0, m)), nd * 0.8);
	ALBEDO = tusche;
	ALPHA = m > 1500.0 ? td * 0.25 : a * staerke;
}
