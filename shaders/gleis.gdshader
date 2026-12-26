// Schotterbett der Bahn: Schwellen quer zum Gleis, dazwischen derselbe Schotter wie in boden.gdshader.
// UV.x = Nummer der Schwelle, UV.y = Abstand von der Gleismitte in Metern, COLOR.r = 1 für Beton, 0 für Holz
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
varying vec3 welt;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(welt.x, -welt.z);
	vec2 fv = fwidth(p);
	float fw = clamp(max(fv.x, fv.y) * 0.7, 0.004, 2.0);
	float nah = 1.0 - smoothstep(0.04, 0.22, fw);
	float fein = 1.0 - smoothstep(0.02, 0.09, fw);
	vec3 c = schotter(p, fw);
	float quer = abs(UV.y);
	// Schwellen, aus der Ferne ein gleichmäßig hellerer Streifen
	float stelle = abs(fract(UV.x) - 0.5) * 0.62;
	float schwelle = mix(0.42, 1.0 - smoothstep(0.13 - fw, 0.13 + fw, stelle), nah) * (1.0 - smoothstep(1.3 - fw, 1.3 + fw, quer));
	float wahl = zufall(vec2(floor(UV.x), 3.0));
	vec3 beton = srgb(vec3(0.70, 0.685, 0.655)) * (0.92 + 0.12 * wahl);
	vec3 holz = srgb(vec3(0.40, 0.345, 0.30)) * (0.80 + 0.34 * wahl + 0.18 * fein * (rauschen(vec2(UV.y * 3.0, UV.x * 24.0)) - 0.5));
	c = mix(c, mix(holz, beton, COLOR.r), schwelle);
	c *= 1.0 - 0.16 * fein * (1.0 - smoothstep(0.0, 0.05, abs(stelle - 0.135))) * step(quer, 1.32); // Schatten an der Schwelle
	c = mix(c, c * srgb(vec3(0.86, 0.80, 0.75)), 0.5 * (1.0 - smoothstep(0.55, 0.95, abs(quer - 0.7525)))); // Rostflug und Bremsstaub neben den Schienen
	// Schienen: liegen in der Nähe als Körper darauf, in der Ferne bleiben sie als Strich
	float strich = 1.0 - smoothstep(0.05 - fw, 0.05 + fw, abs(quer - 0.7525));
	c = mix(c, srgb(vec3(0.36, 0.33, 0.32)), strich * (1.0 - smoothstep(0.25, 0.8, fw)));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
