#[compute]
#version 460
// Menschen für das Spiegelbild. Godot verrät nicht, wo es seine verformten Netze ablegt, darum biegt dieser Shader sie noch einmal nach
// denselben Knochen und schreibt die Dreiecke so auf, wie strahlen.glsl sie liest. Beim Einkleiden bekommt jedes Dreieck einmal seine
// Farbe, einfacher als in figur.gdshaderinc, danach ändern sich nur noch Ecken und Normale. Aufgerufen in reflections.gd.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Leiber { uint leiber[]; };     // die Netze, wie Godot sie speichert
layout(set = 0, binding = 1, std430) restrict readonly buffer Folgen { uint folgen[]; };     // Nummern der Ecken, je zwei in einer Zahl
layout(set = 0, binding = 2, std430) restrict readonly buffer Knochen { float knochen[]; };  // je Knochen vier Spalten
layout(set = 0, binding = 3, std430) restrict readonly buffer Namen { uint namen[]; };       // Knochen des Netzes -> Stelle in knochen
layout(set = 0, binding = 4, std430) restrict writeonly buffer Ecken { float ecken[]; };
layout(set = 0, binding = 5, std430) restrict buffer Saetze { uvec4 saetze[]; };             // wie in strahlen_packen.glsl, z = 1: zu sehen
layout(set = 0, binding = 6) uniform sampler2DArray figur_farbe;
layout(push_constant, std430) uniform Auftrag {
	uint orte, zahl, erste_nummer, dreiecke; // orte = Beginn des Netzes, zahl = seine Ecken
	uint ziel_ecke, ziel_satz, erster_knochen, was;
	uint farben[11];                         // siehe unten
	int muster;
	float schminke, bart;
	uint leer1, leer2;
};
const uint BIEGEN = 0u, EINKLEIDEN = 1u, LEEREN = 2u;
const uint FIGUR = 12u;                      // wie KINDS in reflections.gd
const int HAUT = 0, HAAR = 1, AUGE = 2, LIPPEN = 3, OBERTEIL = 4, AKZENT = 5, HOSE = 6, SCHUHE = 7, STRUMPF = 8, HUT = 9, KRAWATTE = 10;

vec3 dreier(uint i) { return vec3(uintBitsToFloat(leiber[i]), uintBitsToFloat(leiber[i + 1u]), uintBitsToFloat(leiber[i + 2u])); }
vec2 zweier(uint i) { return vec2(uintBitsToFloat(leiber[i]), uintBitsToFloat(leiber[i + 1u])); }
vec3 farbe(int i) { return pow(unpackUnorm4x8(farben[i]).rgb, vec3(2.2)); }
vec3 entpackt(uint u) { // so packt Godot die Normalen
	vec2 e = unpackUnorm2x16(u) * 2.0 - 1.0;
	vec3 v = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	v.xy -= max(-v.z, 0.0) * sign(v.xy);
	return normalize(v);
}
vec2 achteck(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	return n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
}
void schreibe(uint i, vec3 p) {
	i = ziel_ecke + i * 3u;
	ecken[i] = p.x;
	ecken[i + 1u] = p.y;
	ecken[i + 2u] = p.z;
}

// Farbe in der Mitte eines Dreiecks, w = ist da überhaupt etwas?
vec4 stoff(uint e[3]) {
	uint a[3];
	for (int i = 0; i < 3; i++) a[i] = orte + zahl * 5u + e[i] * 9u; // 20 Byte Ort und Normale, dann je 36 Byte Farbe, UV, UV2, CUSTOM0
	vec4 kennung = unpackUnorm4x8(leiber[a[0]]);
	int art = int(kennung.r * 255.0 + 0.5), schnitt = int(kennung.g * 255.0 + 0.5), blatt = int(kennung.a * 255.0 + 0.5);
	vec2 uv[3] = vec2[3](zweier(a[0] + 1u), zweier(a[1] + 1u), zweier(a[2] + 1u)), uvm = (uv[0] + uv[1] + uv[2]) / 3.0;
	vec2 lage = (zweier(a[0] + 3u) + zweier(a[1] + 3u) + zweier(a[2] + 3u)) / 3.0, tief = (zweier(a[0] + 5u) + zweier(a[1] + 5u) + zweier(a[2] + 5u)) / 3.0;
	vec3 p[3] = vec3[3](dreier(orte + e[0] * 3u), dreier(orte + e[1] * 3u), dreier(orte + e[2] * 3u));
	float grob = max(distance(p[0], p[1]), max(distance(p[1], p[2]), distance(p[2], p[0]))) * 0.5;
	float x = lage.x, ax = abs(x), y = lage.y, z = tief.x;
	bool rumpf = tief.y < 0.05;
	vec3 bild = vec3(1.0), c = farbe(HAUT);
	float marke = 1.0;
	if (blatt < 255) {
		vec2 k = uv[1] - uv[0], l = uv[2] - uv[0];
		float stufe = 0.5 * log2(max(abs(k.x * l.y - k.y * l.x) * 0.5 * 1048576.0, 1.0)) - 0.7;
		vec4 b = vec4(0.0);
		for (int i = 0; i < 3; i++) b += textureLod(figur_farbe, vec3(mix(uvm, uv[i], 0.45), float(blatt)), max(stufe, 0.0)) / 3.0;
		bild = b.rgb * 4.0;
		marke = b.a;
	}
	float da = 1.0;
	if (art == 0) {
		c *= bild;
		float feld = max(max(y - (1.545 - 0.25 * max(0.0, 0.055 - ax)), 1.462 - y - 0.4 * max(0.0, 0.11 - z)), 0.055 - z);
		feld = max(feld, 0.012 - length(vec2(ax * 0.7, y - 1.503)));
		if (rumpf && y > 1.45) c = mix(c, c * 0.35 + farbe(HAAR) * 0.25, smoothstep(0.006, -0.012, feld) * bart * 0.55);
		float t = ax / 0.0235, mund = smoothstep(0.003, -0.003, max(max(y - 1.5096 - 0.0014 * smoothstep(0.0, 0.25, t) + 0.0096 * pow(t, 2.3), 1.4917 + 0.0098 * t * t - y), ax - 0.0235)) * step(0.10, z);
		c = mix(c, farbe(LIPPEN) * 0.9, mund * schminke);
		c = mix(c, farbe(HAAR) * 0.55, marke);
	} else if (art == 1) c = mix(bild * vec3(0.54, 0.49, 0.47), farbe(AUGE) * bild.r * 0.95, marke) * 0.8;
	else if (art == 2) { c = farbe(HAAR) * (blatt == 255 ? vec3(0.95) : bild) * 0.82; da = step(0.42, marke); }
	else if (art == 12) da = 0.0;
	else if (art == 13) { // Bart und krause Haare in Lagen: Von den inneren bleibt so viel, wie im Durchschnitt zu sehen ist
		bool locken = schnitt >= 10;
		c = farbe(HAAR) * (locken ? 0.75 : 0.95);
		da = locken ? step(float(schnitt - 10), 4.0) : step(float(schnitt), 1.0);
	} else if (art == 3 || art == 4) {
		c = farbe(art == 4 ? AKZENT : OBERTEIL);
		vec3 zwei = mix(farbe(AKZENT), c, 0.25);
		if (art == 3 && schnitt != 0 && schnitt != 3 && schnitt != 5) { // Muster, so fein, wie es die Dreiecke hergeben
			if (muster == 1) c = schnitt == 2 ? c * 0.91 : mix(c, zwei, 0.30 * (rumpf ? step(y, 1.335) : 1.0));
			else if (muster == 2) c *= 0.82;
			else if (muster == 3 && rumpf) c = mix(c, zwei, smoothstep(grob, -grob, abs(y - 1.225) - 0.034));
			else if (muster == 4 && rumpf && z > 0.0) c = mix(c, zwei, 0.6 * smoothstep(grob, -grob, length(vec2(x, y - 1.225)) - 0.054));
			else if (muster == 5) c = mix(c, zwei, 0.07);
		}
		c *= bild;
	} else if (art == 5) {
		vec3 h = farbe(HOSE);
		float hell = dot(bild, vec3(0.3, 0.6, 0.1));
		c = h * (schnitt == 0 || schnitt == 3 ? mix(vec3(pow(hell, 0.55)), mix(vec3(hell), bild, 0.45), smoothstep(0.02, 0.10, h.b - h.r)) : bild);
	} else if (art == 6) c = farbe(SCHUHE) * bild;
	else if (art == 7) c = farbe(STRUMPF);
	else if (art == 8) c = schnitt == 0 ? vec3(0.62, 0.61, 0.58) : farbe(HOSE) * 0.45;
	else if (art == 9) c = farbe(HUT) * bild;
	else if (art == 10) c = farbe(KRAWATTE) * 1.1;
	else if (art == 11) c = vec3(0.012, 0.010, 0.010);
	return vec4(c * 0.88, da);
}

void main() {
	uint d = gl_GlobalInvocationID.x;
	if (d >= dreiecke) return;
	const float NICHTS = uintBitsToFloat(0x7fc00000u); // solche Dreiecke lässt die Grafikkarte weg
	if (was == LEEREN) {
		for (uint i = 0u; i < 3u; i++) schreibe(d * 3u + i, vec3(NICHTS));
		return;
	}
	uint e[3];
	for (uint i = 0u; i < 3u; i++) {
		uint n = erste_nummer + d * 3u + i;
		e[i] = folgen[n >> 1] >> ((n & 1u) * 16u) & 0xffffu;
	}
	if (was == EINKLEIDEN) {
		vec4 c = stoff(e);
		saetze[ziel_satz + d] = uvec4(packUnorm4x8(vec4(pow(clamp(c.rgb, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0)), FIGUR, uint(c.a), 0u);
		return;
	}
	if (saetze[ziel_satz + d].z == 0u) {
		for (uint i = 0u; i < 3u; i++) schreibe(d * 3u + i, vec3(NICHTS));
		return;
	}
	vec3 summe = vec3(0.0);
	for (uint i = 0u; i < 3u; i++) {
		uint h = orte + zahl * 14u + e[i] * 4u; // nach Orten, Normalen und Farben: vier Nummern und vier Gewichte
		uvec4 nr = uvec4(leiber[h] & 0xffffu, leiber[h] >> 16, leiber[h + 1u] & 0xffffu, leiber[h + 1u] >> 16);
		vec4 w = vec4(unpackUnorm2x16(leiber[h + 2u]), unpackUnorm2x16(leiber[h + 3u]));
		mat4x3 m = mat4x3(0.0);
		for (int k = 0; k < 4; k++) {
			if (w[k] <= 0.0) continue;
			uint b = (erster_knochen + namen[nr[k]]) * 12u;
			m += w[k] * mat4x3(knochen[b], knochen[b + 1u], knochen[b + 2u], knochen[b + 3u], knochen[b + 4u], knochen[b + 5u],
				knochen[b + 6u], knochen[b + 7u], knochen[b + 8u], knochen[b + 9u], knochen[b + 10u], knochen[b + 11u]);
		}
		schreibe(d * 3u + i, m * vec4(dreier(orte + e[i] * 3u), 1.0));
		summe += mat3(m) * entpackt(leiber[orte + zahl * 3u + e[i] * 2u]);
	}
	saetze[ziel_satz + d].w = packSnorm2x16(achteck(normalize(summe + vec3(0.0, 1e-5, 0.0))));
}
