// Schotterbett der Bahn: Schwellen quer zum Gleis, dazwischen derselbe Schotter wie in boden.gdshader.
// UV.x = Nummer der Schwelle, UV.y = Abstand von der Gleismitte in Metern, COLOR.r = 1 für Beton, 0 für Holz
shader_type spatial;
#include "material.gdshaderinc"
varying vec3 welt;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(welt.x, -welt.z);
	vec2 fv = fwidth(p);
	float fw = clamp(max(fv.x, fv.y) * 0.7, 0.004, 2.0);
	float nah = 1.0 - smoothstep(0.04, 0.22, fw);
	Stoff s = stoff(p, SCHOTTER);
	vec3 c = schotter(p) * s.farbe;
	float quer = abs(UV.y);
	// Schwellen, aus der Ferne ein gleichmäßig hellerer Streifen
	float stelle = abs(fract(UV.x) - 0.5) * 0.62;
	float schwelle = mix(0.42, 1.0 - smoothstep(0.13 - fw, 0.13 + fw, stelle), nah) * (1.0 - smoothstep(1.3 - fw, 1.3 + fw, quer));
	float wahl = zufall(vec2(floor(UV.x), 3.0));
	Stoff b = stoff(vec2(UV.y, UV.x * 0.62), BETON), h = stoff(vec2(UV.x * 0.62, UV.y), HOLZ);
	vec3 beton = srgb(vec3(0.60, 0.59, 0.565)) * (0.88 + 0.14 * wahl) * b.farbe;
	vec3 holz = srgb(vec3(0.36, 0.31, 0.27)) * (0.80 + 0.34 * wahl) * h.farbe;
	c = mix(c, mix(holz, beton, COLOR.r), schwelle);
	c *= 1.0 - 0.45 * nah * (1.0 - smoothstep(0.0, 0.05, abs(stelle - 0.140))) * step(quer, 1.32); // Schatten an der Schwelle
	c = mix(c, c * srgb(vec3(0.82, 0.74, 0.68)), 0.6 * (1.0 - smoothstep(0.55, 0.95, abs(quer - 0.7525)))); // Rostflug und Bremsstaub neben den Schienen
	// Schienen: liegen in der Nähe als Körper darauf, in der Ferne bleiben sie als Strich
	float strich = 1.0 - smoothstep(0.05 - fw, 0.05 + fw, abs(quer - 0.7525));
	c = mix(c, srgb(vec3(0.36, 0.33, 0.32)), strich * (1.0 - smoothstep(0.25, 0.8, fw)));
	ALBEDO = c;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(kippen(mix(s.relief, vec3(0.0, 0.0, 1.0), schwelle * 0.8), 1.0, n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0)), 0.0)).xyz);
	ROUGHNESS = 0.92;
	SPECULAR = 0.35;
	AO = mix(s.ao, 1.0, schwelle);
	AO_LIGHT_AFFECT = 0.35;
}
