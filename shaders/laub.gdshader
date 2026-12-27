// Laub: Karten mit Zweigen, die sich im Wind bewegen. Die Bilder rechnet werkzeuge/baeume.py.
// UV = Lage im Bild, UV2 = Zufall und Ausschlag im Wind, COLOR = Ton (0,8 = wie im Bild) und Verschattung
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
#include "material.gdshaderinc"
#include "wind.gdshaderinc"
global uniform sampler2DArray laub_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform sampler2DArray laub_relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform int schicht = 0; // wie TreeMesh.LAYERS
varying vec3 rund; // Normale der ganzen Krone, sie macht das Licht weich

void vertex() {
	if (length(MODEL_MATRIX[0].xyz) > 1.45) UV = fract(UV * 2.0); // sehr große Bäume: vier kleine Zweige statt eines großen je Karte
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += (vec4(wind(w, VERTEX.y, UV2), 0.0) * MODEL_MATRIX).xyz; // Drehung zurück ins Modell, die Größe ändert daran wenig
	rund = MODELVIEW_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 uv = vec3(UV, float(schicht));
	float stufe = textureQueryLod(laub_farbe, UV).x;
	vec4 f = texture(laub_farbe, uv);
	ALPHA = f.a * (1.0 + max(stufe, 0.0) * 0.06);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * 1024.0;
	// Richtungen der Karte aus der Änderung von Ort und Bildlage
	vec3 ox = dFdx(VERTEX), oy = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float det = ux.x * uy.y - uy.x * ux.y;
	vec3 quer = normalize((ox * uy.y - oy * ux.y) * sign(det) + 1e-9), hoch = normalize((ox * uy.x - oy * ux.x) * sign(det) + 1e-9); // hoch = nach oben im Bild
	vec3 karte = normalize(cross(ox, oy));
	karte *= sign(dot(karte, VIEW));
	vec2 r = texture(laub_relief, uv).xy * 2.0 - 1.0;
	r *= FRONT_FACING ? 1.0 : -1.0;
	vec3 blatt = normalize(karte * sqrt(max(1.0 - dot(r, r), 0.05)) + quer * r.x + hoch * r.y);
	float nah = 1.0 - smoothstep(1.0, 4.0, stufe);
	NORMAL = normalize(normalize(rund) + blatt * mix(0.25, 0.75, nah));
	vec3 c = f.rgb * srgb(COLOR.rgb) / 0.612; // 0,612 = 0,8 hoch 2,2
	ALBEDO = c;
	ROUGHNESS = 0.55;
	SPECULAR = 0.22 * mix(0.4, 1.0, nah);
	BACKLIGHT = c * vec3(1.25, 1.15, 0.45);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.35;
}
