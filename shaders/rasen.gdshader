// Halme rund um die Kamera. Das Feld aus lawn.gd wandert mit. Jede Karte sucht sich selbst Platz, Drehung und Höhe,
// und wo laut Bodenkarte kein Grün ist, verschwindet sie. Die Bilder rechnet werkzeuge/baeume.py.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, alpha_to_coverage;
#include "material.gdshaderinc"
global uniform sampler2DArray laub_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D karte : filter_linear, repeat_disable; // wie in boden.gdshader
uniform sampler2D hoehen : filter_nearest, repeat_disable;
uniform sampler2D ufer : filter_linear, repeat_disable;
uniform float schritt; // Abstand der Karten
uniform float weite;
const vec3 MITTEL = vec3(0.053, 0.083, 0.021); // mittlere Farbe der Halme im Bild
const vec2 ECKE = vec2(-1000.0, -600.0);
const float SEITE = 1600.0;
varying vec2 ost_nord;
varying float hoch;
varying vec3 oben;

float gelaende(vec2 p) {
	vec2 q = p - ECKE, f = fract(q);
	ivec2 i = ivec2(floor(q));
	return mix(mix(texelFetch(hoehen, i, 0).r, texelFetch(hoehen, i + ivec2(1, 0), 0).r, f.x), mix(texelFetch(hoehen, i + ivec2(0, 1), 0).r, texelFetch(hoehen, i + ivec2(1, 1), 0).r, f.x), f.y);
}

void vertex() {
	vec2 feld = round(MODEL_MATRIX[3].xz / schritt);
	vec2 zuf = vec2(zufall(feld), zufall(feld + 17.3));
	vec2 p = (feld + zuf - 0.5) * schritt;
	vec4 k = textureLod(karte, (p - ECKE) / SEITE, 0.0);
	float weg = distance(p, CAMERA_POSITION_WORLD.xz);
	float gross = step(0.504, k.b) * step(k.r, 0.49) * (1.0 - smoothstep(0.55 * weite, weite, weg + 3.0 * zuf.x));
	gross *= step(textureLod(ufer, (p - ECKE) / SEITE, 0.0).r, 0.45); // nichts hängt über die Ufermauer
	gross *= mix(0.55, 1.0, smoothstep(0.504, 0.56, k.b)) * (0.70 + 0.55 * rauschen(p * 0.5)); // am Rand kürzer
	float w = zufall(feld + 5.0) * 6.2832;
	vec3 v = vec3(mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * VERTEX.xz, VERTEX.y).xzy * step(0.01, gross);
	v.xz *= mix(0.3, 1.0, smoothstep(0.504, 0.535, k.b)); // damit nichts über den Weg hängt
	hoch = UV2.y;
	v.y *= gross;
	v.xz += vec2(0.020, 0.012) * (sin(TIME * 1.7 + p.x * 0.8 + p.y * 0.5) + 0.4 * sin(TIME * 4.1 + zuf.x * 20.0)) * hoch * gross;
	ost_nord = vec2(p.x, -p.y);
	bool blumen = zuf.y < 0.35 * smoothstep(0.55, 0.75, rauschen(p * 0.21 + 60.0)); // das vierte Bild hat Gänseblümchen, sie stehen in Gruppen
	float bild = blumen ? 3.0 : floor(zuf.x * 2.999);
	UV = vec2(UV.x + mod(bild, 2.0), 2.0 - floor(bild * 0.5) - UV2.y) * 0.5;
	VERTEX = (VIEW_MATRIX * vec4(vec3(p.x, gelaende(p) - 0.006, p.y) + v, 1.0)).xyz;
	oben = (VIEW_MATRIX * vec4(normalize(vec3(v.x, 0.7, v.z)), 0.0)).xyz;
}

void fragment() {
	vec4 f = texture(laub_farbe, vec3(UV, 5.0));
	ALPHA = f.a * (1.0 + max(textureQueryLod(laub_farbe, UV).x, 0.0) * 0.25);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * 1024.0;
	vec3 c = rasen(ost_nord) * mix(vec3(1.0), f.rgb / MITTEL, 0.6) * mix(0.85, 1.20, hoch);
	NORMAL = normalize(oben); // auf beiden Seiten gleich hell
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.18;
	BACKLIGHT = c * vec3(1.0, 1.0, 0.5);
	AO = mix(0.65, 1.0, hoch);
	AO_LIGHT_AFFECT = 0.3;
}
