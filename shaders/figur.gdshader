// Kleidung und Gesicht der Figur, gemalt nach der Ruhepose: UV2 = (x, y), UV.x = z in Metern.
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
uniform vec3 haut : source_color = vec3(0.93, 0.74, 0.61);
uniform vec3 haar : source_color = vec3(0.25, 0.16, 0.11);
uniform vec3 oberteil : source_color = vec3(0.77, 0.19, 0.17);
uniform vec3 akzent : source_color = vec3(0.95, 0.93, 0.88);
uniform vec3 hose : source_color = vec3(0.20, 0.29, 0.44);
uniform vec3 schuhe : source_color = vec3(0.94, 0.94, 0.92);
uniform int schnitt = 0; // 0 Hoodie, 1 T-Shirt, 2 offene Jacke

float aermel() { return schnitt == 1 ? 0.40 : 0.735; }

float ell(vec2 p, vec2 r) { float d = length(p / r) - 1.0; return 1.0 - smoothstep(-0.08, 0.08, d); }

void fragment() {
	float x = UV2.x, ax = abs(UV2.x), y = UV2.y, z = UV.x;
	vec3 c = haut;
	bool kopf = y > 1.545 && ax < 0.16;
	if (kopf) {
		if (z > 0.02) {
			vec2 a = vec2(ax - 0.0335, y - 1.716);
			c = mix(c, haut * vec3(0.95, 0.72, 0.68), ell(vec2(ax - 0.050, y - 1.681), vec2(0.016, 0.011)) * 0.55);
			c = mix(c, vec3(1.0), ell(a, vec2(0.0185, 0.0205)));
			c = mix(c, vec3(0.07, 0.05, 0.06), ell(a - vec2(-0.002, -0.001), vec2(0.0115, 0.0155)));
			c = mix(c, vec3(1.0), ell(a - vec2(0.002, 0.006), vec2(0.004, 0.0048)));
			c = mix(c, vec3(0.07, 0.05, 0.06), ell(a - vec2(0.001, 0.0195), vec2(0.0205, 0.0038)));
			c = mix(c, haar * 0.8, ell(a - vec2(0.002, 0.036 - 0.25 * max(0.0, ax - 0.034)), vec2(0.021, 0.0050)));
			float mund = y - (1.6555 + 3.2 * x * x);
			c = mix(c, vec3(0.55, 0.20, 0.17), (1.0 - smoothstep(0.0018, 0.0032, abs(mund))) * step(ax, 0.024));
		}
		if (y > 1.70 && z < 0.055 + (y - 1.70) * 0.35 && !(z > -0.02 && y < 1.755)) c = haar;
	} else if (ax > 0.2 || y > 0.93) {
		if ((y < 1.505 || ax > 0.10 + max(0.0, z) * 0.2) && ax < aermel()) {
			c = oberteil;
			if (schnitt == 0) {
				if (ax > 0.700 || (ax < 0.25 && y < 0.965)) c = oberteil * 0.72;
				if (z > 0.0 && ax < 0.115 - (y - 1.0) * 0.35 && y > 1.0 && y < 1.13 && ax > 0.105 - (y - 1.0) * 0.35) c = oberteil * 0.6;
				if (z > 0.0 && y > 1.33 && y < 1.475 && abs(ax - 0.030) < 0.0045) c = akzent;
				if (ax < 0.7 && ax > 0.30 && abs(y - 1.435) < 0.012) c = akzent;
			} else if (schnitt == 1) {
				if (y > 1.21 && y < 1.27 && ax < 0.22) c = akzent;
			} else {
				if (z > 0.0 && ax < 0.045 + max(0.0, y - 1.28) * 0.22) c = akzent;
				else if (z > 0.0 && ax < 0.058 + max(0.0, y - 1.28) * 0.24) c = oberteil * 0.6;
			}
		}
	} else if (y < 0.105) {
		c = y < 0.030 ? vec3(0.96, 0.95, 0.92) : schuhe;
		if (y > 0.05 && y < 0.075 && z > -0.02 && z < 0.09) c = schuhe * 0.6;
	} else {
		c = hose;
		if (y > 0.90) c = vec3(0.16, 0.11, 0.09);
		if (y < 0.135) c = hose * 1.35;
		if (abs(ax - 0.165) < 0.006) c = hose * 0.75;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
