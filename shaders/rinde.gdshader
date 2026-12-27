// Stamm und Äste der Bäume. UV = Meter um den Ast und an ihm entlang.
shader_type spatial;
#include "material.gdshaderinc"
#include "wind.gdshaderinc"
uniform bool platane = false; // fleckige, abblätternde Borke
varying float hoehe;
varying float zuf;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hoehe = VERTEX.y;
	zuf = fract(dot(MODEL_MATRIX[3].xz, vec2(0.37, 0.71)));
	VERTEX += (vec4(wind(w, VERTEX.y, vec2(0.0)), 0.0) * MODEL_MATRIX).xyz;
}

void fragment() {
	vec3 ox = dFdx(VERTEX), oy = dFdy(VERTEX), n = normalize(NORMAL);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float det = sign(ux.x * uy.y - uy.x * ux.y);
	vec3 quer = normalize((ox * uy.y - oy * ux.y) * det + 1e-9), laengs = normalize((oy * ux.x - ox * uy.x) * det + 1e-9);
	Stoff s = platane ? stoff(UV + zuf * 3.0, PLATANE) : stoff(UV + zuf * 3.0, RINDE);
	vec3 grund = platane ? srgb(vec3(0.56, 0.54, 0.45)) : srgb(vec3(0.42, 0.375, 0.32));
	float moos = smoothstep(0.50, 0.85, rauschen(vec2(UV.x * 3.0 + zuf * 9.0, UV.y * 0.9))) * smoothstep(3.0, 0.4, hoehe);
	vec3 c = grund * (0.88 + 0.24 * zuf) * s.farbe;
	c = mix(c, c * vec3(0.72, 0.92, 0.48), moos * 0.6);
	ALBEDO = c * mix(0.62, 1.0, smoothstep(-0.1, 0.5, hoehe));
	NORMAL = kippen(s.relief, 1.3, n, quer, laengs);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	AO = s.ao;
}
