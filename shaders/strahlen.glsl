#[compute]
#version 460
#extension GL_EXT_ray_query : enable
// Spiegelungen: Für jeden Bildpunkt auf Glas, Lack oder Wasser läuft ein Strahl durch die Stadt. Was er trifft, wird hier noch einmal
// gezeichnet, einfacher als in den Shadern der Oberflächen, aber mit denselben Farben und demselben Licht. Das Ergebnis legen sie mit
// spiegelbild() aus spiegel.gdshaderinc über den Himmel. Netze und Zahlen liefert reflections.gd.
#include "rauschen.gdshaderinc"
#include "platz.gdshaderinc"
layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 0) uniform accelerationStructureEXT stadt;
layout(set = 0, binding = 1) uniform accelerationStructureEXT bewegt;
layout(set = 0, binding = 2, std430) restrict readonly buffer Saetze { uvec4 saetze[]; }; // siehe strahlen_packen.glsl
layout(set = 0, binding = 3, std430) restrict readonly buffer Mehr { uint mehr[]; };
layout(set = 0, binding = 4, std430) restrict readonly buffer Dinge { uvec4 dinge[]; };   // erster Satz, erster Satz des Laubs, Lack, Lichter
layout(set = 0, binding = 5, std430) restrict readonly buffer Lampen { vec4 lampen[]; };  // je drei: Ort und Reichweite, Farbe und Abfall, Richtung und Kegel
layout(set = 0, binding = 6, std430) restrict readonly buffer Felder { uint felder[]; };  // je Feld von 16 m bis zu 16 Lampen
layout(set = 0, binding = 7) uniform sampler2D karte;
layout(set = 0, binding = 8) uniform sampler2D belag;
layout(set = 0, binding = 9) uniform sampler2D ufer;
layout(set = 0, binding = 10) uniform sampler2DArray laub_farbe;
layout(set = 0, binding = 11) uniform sampler2DArray raum_laeden;

layout(set = 1, binding = 0) uniform sampler2D tiefe;
layout(set = 1, binding = 1) uniform sampler2D lage; // Normale im Kameraraum und Rauheit
layout(set = 1, binding = 2, rgba16f) uniform restrict writeonly image2D bild;
layout(set = 1, binding = 3) uniform sampler2D himmel; // grob, für Glas in der Spiegelung
layout(set = 1, binding = 5) uniform sampler2D fertig; // nur zum Messen: das Bild der Engine
layout(set = 1, binding = 4, std140) uniform Szene {
	vec4 kamera[3];     // Kameraraum -> Welt, zeilenweise
	vec4 linse;         // P00, |P11|, P22, P32 der Projektion
	vec4 sonne;         // Richtung, w = Zeit
	vec4 sonnenlicht;   // w = Breite eines Bildpunkts je Meter Abstand
	vec4 umgebung[6];   // Himmelslicht auf Flächen nach +x, -x, +y, -y, +z, -z
	vec4 dunst;         // Farbe, w = Streuung der Sonne
	vec4 dunst_weite;   // Beginn, Ende, Kurve, Dichte
	vec4 stadtlicht;    // wie in den Shadern
	ivec4 wahl;         // Breite, Höhe, Strahlen je Bildpunkt, 1 = Prüfbild: die ganze Stadt mit Strahlen gezeichnet, 2 = messen, wie weit es danebenliegt
};
const uint STEIN = 0u, FASSADE = 1u, DACH = 2u, MOEBEL = 3u, LAUB = 4u, RINDE = 5u, FAHRZEUG = 6u, ZUG = 7u, GLEIS = 8u, WASSER = 9u, BODEN = 10u, SCHEIBE = 11u, FIGUR = 12u;
const vec2 ECKE = vec2(-1000.0, -600.0);
const float SEITE = 1600.0;
const float PI = 3.14159265;
const vec3 GLAS = vec3(0.017, 0.020, 0.024); // wie in material.gdshaderinc
const vec3 GRAU = vec3(0.30, 0.59, 0.11);

vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }
vec3 entfaerben(vec3 c, float m) { return mix(c, vec3(dot(c, GRAU)), m); }
vec3 achteck(uint u) {
	vec2 e = unpackSnorm2x16(u);
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	if (n.z < 0.0) n.xy = (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
	return normalize(n);
}
vec3 himmelsbild(vec3 d) { return textureLod(himmel, vec2(atan(-d.x, -d.z) / (2.0 * PI) + (d.x > 0.0 ? 1.0 : 0.0), acos(clamp(d.y, -1.0, 1.0)) / PI), 0.0).rgb; }

// ------------------------------------------------------------------------------------------------ Suche
struct Fund {
	float t;
	uvec4 satz;
	uvec4 ding;
	vec3 b;     // Anteile der drei Ecken
	vec3 n;     // Normale, zur Kamera gedreht
	bool hinten;
};
rayQueryEXT q;
int merk = 0;       // zum Messen: Art der Oberfläche * 64 + Unterart
float merk_hell = 0.0, merk_weit = 0.0;

// Ist an dieser Stelle eines Blatts oder des Bodens am Wasser gar nichts?
bool luft(bool zweite, vec3 von, vec3 zu, float fuss, float winkel) {
	uvec4 ding = dinge[rayQueryGetIntersectionInstanceCustomIndexEXT(q, false)];
	uvec4 satz = saetze[(rayQueryGetIntersectionGeometryIndexEXT(q, false) == 0 ? ding.x : ding.y) + uint(rayQueryGetIntersectionPrimitiveIndexEXT(q, false))];
	float t = rayQueryGetIntersectionTEXT(q, false);
	uint art = satz.y & 255u;
	if (art == BODEN) {
		vec2 p = von.xz + zu.xz * t;
		return (textureLod(ufer, (p - ECKE) / SEITE, 0.0).r - 0.5) * 8.0 > -0.10;
	}
	if (art == LAUB) {
		vec2 b = rayQueryGetIntersectionBarycentricsEXT(q, false);
		vec2 uv = unpackUnorm2x16(mehr[satz.z]) * (1.0 - b.x - b.y) + unpackUnorm2x16(mehr[satz.z + 1u]) * b.x + unpackUnorm2x16(mehr[satz.z + 2u]) * b.y;
		float stufe = clamp(log2(max((fuss + t * winkel) * 1024.0 / 1.6, 1.0)), 0.0, 6.0); // ein Bild zeigt etwa 1,6 m Zweige
		return textureLod(laub_farbe, vec3(uv, float(satz.y >> 8 & 255u)), stufe).a * (1.0 + stufe * 0.06) < 0.5;
	}
	return false;
}

// Godot zählt die Ecken andersherum als Vulkan: Was hier vorn heißt, ist im Spiel die Rückseite.
bool suche(bool zweite, vec3 von, vec3 zu, float weit, float fuss, float winkel, out Fund f) {
	if (zweite) rayQueryInitializeEXT(q, bewegt, gl_RayFlagsCullFrontFacingTrianglesEXT, 0xFF, von, 0.0, zu, weit);
	else rayQueryInitializeEXT(q, stadt, gl_RayFlagsCullFrontFacingTrianglesEXT, 0xFF, von, 0.0, zu, weit);
	while (rayQueryProceedEXT(q)) {
		if (!luft(zweite, von, zu, fuss, winkel)) rayQueryConfirmIntersectionEXT(q);
	}
	if (rayQueryGetIntersectionTypeEXT(q, true) != gl_RayQueryCommittedIntersectionTriangleEXT) return false;
	f.t = rayQueryGetIntersectionTEXT(q, true);
	f.ding = dinge[rayQueryGetIntersectionInstanceCustomIndexEXT(q, true)];
	f.satz = saetze[(rayQueryGetIntersectionGeometryIndexEXT(q, true) == 0 ? f.ding.x : f.ding.y) + uint(rayQueryGetIntersectionPrimitiveIndexEXT(q, true))];
	vec2 b = rayQueryGetIntersectionBarycentricsEXT(q, true);
	f.b = vec3(1.0 - b.x - b.y, b);
	f.n = normalize(mat3(rayQueryGetIntersectionObjectToWorldEXT(q, true)) * achteck(f.satz.w));
	f.hinten = rayQueryGetIntersectionFrontFaceEXT(q, true);
	return true;
}

bool verdeckt(bool zweite, vec3 von, vec3 zu, float weit) {
	const uint WIE = gl_RayFlagsCullFrontFacingTrianglesEXT | gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsSkipClosestHitShaderEXT;
	if (zweite) rayQueryInitializeEXT(q, bewegt, WIE, 0xFF, von, 0.0, zu, weit);
	else rayQueryInitializeEXT(q, stadt, WIE, 0xFF, von, 0.0, zu, weit);
	while (rayQueryProceedEXT(q)) {
		if (!luft(zweite, von, zu, 0.03, 0.0)) rayQueryConfirmIntersectionEXT(q);
	}
	return rayQueryGetIntersectionTypeEXT(q, true) != gl_RayQueryCommittedIntersectionNoneEXT;
}

// ------------------------------------------------------------------------------------------------ Licht
vec3 himmelslicht(vec3 n) {
	vec3 a = n * n;
	return a.x * umgebung[n.x < 0.0 ? 1 : 0].rgb + a.y * umgebung[n.y < 0.0 ? 3 : 2].rgb + a.z * umgebung[n.z < 0.0 ? 5 : 4].rgb;
}

vec3 lampenlicht(vec3 ort, vec3 n) { // Abfall wie bei den Lampen von Godot
	if (stadtlicht.y < 0.004) return vec3(0.0);
	ivec2 z = ivec2(floor((ort.xz - ECKE) / 16.0));
	if (min(z.x, z.y) < 0 || max(z.x, z.y) > 99) return vec3(0.0);
	vec3 summe = vec3(0.0);
	uint feld = uint(z.y * 100 + z.x) * 16u;
	for (uint i = 0u; i < 16u; i++) {
		uint l = felder[feld + i] * 3u;
		if (felder[feld + i] == 0xffffffffu) break;
		vec4 wo = lampen[l], wie = lampen[l + 1u], wohin = lampen[l + 2u];
		vec3 w = wo.xyz - ort;
		float d = max(length(w), 0.0001);
		if (d > wo.w) continue;
		w /= d;
		float a = d / wo.w;
		a = max(1.0 - a * a * a * a, 0.0);
		a *= a * pow(d, -wie.w);
		if (wohin.w < 1.0) a *= 1.0 - max((1.0 - max(dot(-w, wohin.xyz), wohin.w)) / (1.0 - wohin.w), 0.0001);
		summe += wie.rgb * a * max(dot(n, w), 0.0);
	}
	return summe * stadtlicht.y;
}

vec3 im_dunst(vec3 c, vec3 zu, float t) {
	float a = pow(smoothstep(dunst_weite.x, dunst_weite.y, t), dunst_weite.z) * dunst_weite.w;
	return mix(c, dunst.rgb + sonnenlicht.rgb * PI * pow(max(dot(zu, sonne.xyz), 0.0), 8.0) * dunst.w, a);
}

// ------------------------------------------------------------------------------------------------ Oberflächen
struct Flaeche {
	vec3 farbe;
	vec3 glut;
	vec3 durch;  // Licht, das von hinten durchscheint
	float glas;  // so viel davon spiegelt wie Glas
	float ao;
};
float kasten(vec2 p, vec2 halb, float fw) {
	vec2 d = abs(p) - halb;
	return 1.0 - smoothstep(-fw, fw, max(d.x, d.y));
}
float streifen(float x, float halb, float w) { return (clamp(x + 0.5 * w, -halb, halb) - clamp(x - 0.5 * w, -halb, halb)) / w; }
float raster(vec2 p, vec2 halb, vec2 zelle, vec2 w) {
	vec2 a = p - 0.5 * w, z = p + 0.5 * w, i = floor(a / zelle + 0.5), k = floor(z / zelle + 0.5);
	vec2 s = ((k - i) * 2.0 * halb + clamp(z - k * zelle, -halb, halb) - clamp(a - i * zelle, -halb, halb)) / w;
	return s.x * s.y;
}
const float EINZELN = 100000.0;
float bogenabstand(vec2 p, float b, float unten, float oben) {
	return p.y > oben - b ? length(vec2(p.x, p.y - (oben - b))) - b : max(abs(p.x) - b, unten - p.y);
}
float bogenfeld(vec2 p, float b, float unten, float oben, float fw) { return 1.0 - smoothstep(-fw, fw, bogenabstand(p, b, unten, oben)); }
float oberkante(float u, vec4 k, vec2 r) {
	return u < k.z ? mix(k.y, k.w, clamp((u - k.x) / max(k.z - k.x, 0.01), 0.0, 1.0)) : mix(k.w, r.y, clamp((u - k.z) / max(r.x - k.z, 0.01), 0.0, 1.0));
}
vec2 meter(uint u) { return vec2(float(bitfieldExtract(int(u), 0, 16)), float(bitfieldExtract(int(u), 16, 16))) * 0.01; }
float brennt(float los, float anteil, float gross) { return mix(step(1.0 - anteil, los), anteil, smoothstep(0.45, 1.1, gross)); }
vec3 lampenfarbe(float los) { return mix(vec3(1.0, 0.72, 0.42), vec3(1.0, 0.86, 0.68), fract(los * 53.0)) * (0.65 + 0.7 * fract(los * 17.0)); }
vec3 ladenlicht(float los) { return vec3(0.42 * stadtlicht.x) + mix(vec3(0.28), vec3(1.0, 0.86, 0.68) * 5.0, stadtlicht.y) * step(1.0 - stadtlicht.w, fract(los * 37.0)); }
vec3 zimmerwand(vec2 s, vec2 sicht, vec3 mass) {
	vec2 r = -sicht + vec2(0.0001, 0.00013);
	vec2 t = (vec2(r.x > 0.0 ? mass.x * 0.5 : -mass.x * 0.5, r.y > 0.0 ? mass.z : 0.0) - s) / r;
	float weit = clamp(min(t.x, t.y), 0.0, mass.y);
	float k = mass.y / (mass.y + weit);
	vec2 o = vec2((s.x + r.x * weit) / mass.x, (s.y + r.y * weit) / mass.z - 0.5) * k;
	return vec3(0.5 + o.x, 0.5 - o.y, k);
}
void ueber(inout Flaeche f, vec3 farbe, vec3 glut, float glas, float ao, float m) {
	f.farbe = mix(f.farbe, farbe, m);
	f.glut = mix(f.glut, glut, m);
	f.glas = mix(f.glas, glas, m);
	f.ao = mix(f.ao, ao, m);
}

// Ein Fenster samt Laibung, Rahmen und Vorhang, p ab seiner Mitte, h = halbe Maße
void fenster(inout Flaeche f, vec2 p, vec2 h, vec2 sicht, vec3 wand, vec3 rahmen, float wohn, float zuf, vec3 lampe, float an, float fw) {
	if (an <= 0.0) return;
	const float T = 0.17;
	vec2 s = p - sicht * T;
	float glas = kasten(s, h, fw), fein = 1.0 - smoothstep(0.10, 0.30, fw);
	float holz = max(1.0 - kasten(s, h - 0.10, fw), linie(s.x, 0.055, fw)) * fein + (1.0 - fein) * (1.0 - (1.0 - 0.155 / h.x) * (1.0 - 0.10 / h.y));
	float weit = clamp(wohn < 0.22 ? 0.0 : wohn < 0.46 ? 0.75 : wohn < 0.70 ? step(h.x * (0.35 + 0.45 * zuf), abs(s.x)) : wohn < 0.86 ? step(h.y * (1.0 - 1.7 * zuf), s.y) : 0.84 * step(s.y, 0.0), 0.0, 1.0);
	weit = mix(0.40, weit, fein);
	Flaeche g = Flaeche(wand * 0.80, vec3(0.0), vec3(0.0), 0.0, 0.65);
	vec3 tuch = vec3(0.60, 0.585, 0.545);
	ueber(g, GLAS + tuch * weit * 0.55, (vec3(0.054, 0.052, 0.050) * stadtlicht.x + vec3(0.49, 0.475, 0.46) * lampe) * (1.0 - 0.6 * weit), 1.0, 0.9, glas);
	ueber(g, rahmen, vec3(0.0), 0.0, 0.8, glas * holz);
	ueber(f, g.farbe, g.glut, g.glas, g.ao, an);
}

void fassade(inout Flaeche f, uvec4 satz, vec3 b, vec3 n, vec3 zu, vec2 w) {
	uint m = satz.z;
	vec2 uv = meter(mehr[m]) * b.x + meter(mehr[m + 1u]) * b.y + meter(mehr[m + 2u]) * b.z, LH = meter(mehr[m + 3u]);
	vec4 kante = vec4(unpackHalf2x16(mehr[m + 4u]), unpackHalf2x16(mehr[m + 5u])), eigen = vec4(unpackHalf2x16(mehr[m + 6u]), unpackHalf2x16(mehr[m + 7u]));
	vec4 unten = unpackUnorm4x8(mehr[m + 8u]), rahmung = unpackUnorm4x8(mehr[m + 9u]), farbe = unpackUnorm4x8(satz.x);
	int art = int(farbe.a * 255.0 + 0.5), typ = art >> 4, angaben = int(eigen.w + 0.5), schalter = int(unten.a * 255.0 + 0.5);
	int achsen = angaben & 63, geschosse = angaben >> 6 & 7, laeden = angaben >> 9;
	float L = LH.x, H = LH.y, u = uv.x, v = uv.y, haus = eigen.z, groesse = float(art & 15) / 8.0, fw = clamp(max(w.x, w.y) * 0.6, 0.003, 0.6);
	bool laden = typ == 2 || typ == 4, gross = (schalter & 64) != 0 || groesse > 1.05;
	// Geschosse wie in fassade.gdshader
	float eg = laden ? 4.3 : 3.5, etagen = floor((H - eg - 0.35) / 3.25 + 0.42), hoch = (H - 0.35) / (float(geschosse) + (laden ? 0.30 : 0.10));
	if (geschosse > 1 && hoch > 2.4 && hoch < (gross ? 8.5 : 5.0)) {
		etagen = float(geschosse) - 1.0;
		eg = laden ? clamp(hoch * 1.3, 4.05, 5.2) : clamp(hoch * 1.1, 2.9, gross ? 7.0 : 4.6);
	} else if (gross && H > 9.0) {
		etagen = floor(H / 6.2 - 0.6);
		eg = (H - 0.35) / (etagen + 1.0);
	}
	float gesch = etagen > 0.5 ? (H - eg - 0.35) / etagen : 3.25;
	vec3 putz = srgb(typ > 0 && typ != 5 && v < eg - 0.10 ? unten.rgb : farbe.rgb);
	putz = entfaerben(putz, 0.20);
	putz *= 0.76 - 0.16 * smoothstep(0.45, 0.95, dot(putz, GRAU));
	vec3 glatt = putz;
	putz *= 0.835 + 0.20 * rauschen(uv * vec2(0.33, 0.21) + haus * 90.0);
	putz *= mix(0.80, 1.0, smoothstep(0.1, 1.6, v + 0.25));
	f.farbe = putz;
	if (typ == 0) return;
	if ((schalter & 128) != 0) {
		float feld = L / max(floor(L / 2.3 + 0.5), 1.0), rand = (0.5 - abs(fract(u / feld) - 0.5)) * feld;
		f.farbe *= mix(1.0, 0.8, (1.0 - smoothstep(-fw, fw, rand - 0.17)) * step(0.6, v));
		return;
	}
	vec3 hell = rahmung.a > 0.5 ? srgb(rahmung.rgb) * 0.80 : mix(putz, vec3(0.74, 0.715, 0.66), 0.72);
	vec3 entlang = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.00001, 0.0, 0.0));
	vec2 sicht = vec2(dot(-zu, entlang), -zu.y) / max(dot(-zu, n), 0.12);
	f.farbe = mix(f.farbe, glatt * vec3(0.62, 0.61, 0.62), 1.0 - smoothstep(-fw, fw, v - 0.55));
	if (v > eg - 0.22 && typ != 5) {
		f.farbe = mix(f.farbe, hell, streifen(v - eg + 0.02, 0.13, w.y));
		f.farbe *= 1.0 - 0.5 * streifen(v - eg + 0.18, 0.035, w.y);
		float zahl = float(achsen);
		if (v > eg && zahl >= 1.0) {
			float pitch = L / zahl, sp = clamp(floor(u / pitch), 0.0, zahl - 1.0), st = floor((v - eg) / gesch);
			bool giebel = st >= etagen, bogen = (schalter & 64) != 0 && !giebel;
			vec2 h = typ == 3 ? vec2(min(0.78, pitch * 0.40), 0.72) : (giebel ? vec2(0.40, 0.56) : vec2(clamp(pitch * 0.20, 0.42, 0.62), min(1.02, gesch * 0.285)));
			if (bogen) h = vec2(clamp(pitch * 0.20, 0.45, 0.85), min(1.25, gesch * 0.28));
			else if (typ != 3 && !giebel && st == etagen - 1.0 && etagen > 2.5) h.y *= 0.8;
			h = min(h * groesse, vec2(pitch * 0.5 - 0.15, gesch * 0.5 - 0.35));
			vec2 mitte = vec2((sp + 0.5) * pitch, eg + (st + 0.5) * gesch + 0.10);
			if (mitte.y + h.y + 0.3 < min(oberkante(mitte.x - h.x - 0.35, kante, eigen.xy), oberkante(mitte.x + h.x + 0.35, kante, eigen.xy))) {
				vec2 p = vec2(u, v) - mitte, zelle = vec2(pitch, gesch);
				float zuf = zufall(vec2(sp, st) + floor(haus * 997.0)), wohn = zufall(vec2(floor(sp / 2.0) + 17.0, st) + floor(haus * 713.0));
				if (laeden > 0 && typ != 6 && !giebel && pitch > 2.0 * h.x + 1.15) {
					const vec3 FARBEN[3] = {vec3(0.353, 0.459, 0.376), vec3(0.490, 0.373, 0.298), vec3(0.557, 0.231, 0.204)};
					f.farbe = mix(f.farbe, srgb(FARBEN[laeden - 1]) * 0.80, min(raster(p - vec2(h.x + 0.36, 0.0), vec2(0.25, h.y + 0.04), zelle, w) + raster(p + vec2(h.x + 0.36, 0.0), vec2(0.25, h.y + 0.04), zelle, w), 1.0));
				}
				if (rahmung.a > 0.5) f.farbe = mix(f.farbe, hell, bogen ? bogenfeld(p, h.x + 0.17, -h.y, h.y + 0.17, fw) : raster(p, h + 0.14, zelle, w));
				if ((schalter & 4) != 0 && !giebel && !bogen && (st < 0.5 || etagen < 3.5 && st < 1.5)) f.farbe = mix(f.farbe, hell, raster(p - vec2(0.0, h.y + 0.30), vec2(h.x + 0.26, 0.07), vec2(pitch, EINZELN), w));
				f.farbe = mix(f.farbe, hell, raster(p + vec2(0.0, h.y + 0.07), vec2(h.x + 0.18, 0.065), zelle, w));
				f.farbe *= 1.0 - 0.4 * raster(p + vec2(0.0, h.y + 0.17), vec2(h.x + 0.16, 0.035), zelle, w);
				vec3 rahmen = (schalter & 8) != 0 ? srgb(vec3(0.36, 0.28, 0.23)) : (typ == 3 ? vec3(0.62, 0.62, 0.60) : vec3(0.74, 0.73, 0.69));
				bool buero = typ == 3 && haus > 0.6;
				float zusammen = floor((sp + step(0.5, haus)) / 2.0);
				float los = fract(zuf * 5.0) < 0.75 ? zufall(vec2(zusammen + 41.0, st) + floor(haus * 619.0)) : fract(zuf * 91.0);
				float an = brennt(los, buero ? mix(0.2, stadtlicht.z * 0.55, stadtlicht.y) : stadtlicht.z, max(w.x / pitch, w.y / gesch));
				vec3 lampe = an * mix(vec3(0.34), lampenfarbe(los) * (buero ? vec3(1.3, 1.6, 2.1) : vec3(1.7)), stadtlicht.y);
				fenster(f, p, h, sicht, glatt, rahmen, buero ? wohn * 0.3 : wohn, zuf, lampe, bogen ? bogenfeld(p, h.x, -h.y, h.y, fw) : raster(p, h, zelle, w), fw);
			}
		}
	}
	if (v < eg - 0.22 && typ != 5) {
		float pe = typ == 4 ? 4.4 : (typ == 2 ? 3.7 : 2.75), achse = L / max(float(achsen), 1.0);
		float zahl = max(1.0, floor(float(achsen) / max(1.0, floor(pe / achse + 0.5)) + 0.5));
		if (L / zahl < pe * 0.62) zahl = max(1.0, floor(L / pe));
		float pitch = L / zahl, sp = clamp(floor(u / pitch), 0.0, zahl - 1.0), zuf = zufall(vec2(sp, 71.0) + floor(haus * 991.0));
		vec2 p = vec2(u - (sp + 0.5) * pitch, v);
		int gewerbe = int(floor(zufall(vec2(3.0, 11.0) + floor(haus * 577.0)) * 15.99));
		if (typ == 4) {
			float halb = pitch * 0.5 - 0.72;
			f.farbe = mix(f.farbe, hell, bogenfeld(p, halb + 0.24, 0.0, 3.86, fw));
			ueber(f, glatt * 0.36 + 0.03, vec3(0.016, 0.015, 0.013) * stadtlicht.x + vec3(0.15, 0.115, 0.075) * stadtlicht.y, 0.1, 0.45, bogenfeld(p, halb, 0.0, 3.6, fw));
		} else if (typ == 2) {
			float paar = floor(sp / 2.0), felder_ = min(2.0, zahl - paar * 2.0), nr = sp - paar * 2.0, los = zufall(vec2(paar, 5.0) + floor(haus * 331.0));
			int l = (gewerbe + int(paar) * 5) % 16;
			const vec3 FARBEN[6] = {vec3(0.17, 0.22, 0.20), vec3(0.36, 0.15, 0.13), vec3(0.15, 0.19, 0.27), vec3(0.14, 0.14, 0.15), vec3(0.60, 0.50, 0.34), vec3(0.80, 0.78, 0.72)};
			vec3 brett = srgb(FARBEN[int(floor(los * 5.99))]), rahmen = los < 0.6 ? vec3(0.045, 0.045, 0.048) : brett * 0.8 + 0.01;
			vec2 mass = vec2(pitch * 0.5 - 0.30, 1.59), s = p - vec2(0.0, mass.y) - sicht * 0.14;
			float an = raster(p - vec2(0.0, mass.y), mass, vec2(pitch, EINZELN), w), glas = kasten(s, mass - 0.05, fw) * innen(s.y + mass.y - 0.30, fw);
			float mitte = felder_ < 1.5 ? 0.0 : (nr < 0.5 ? pitch * 0.5 : -pitch * 0.5);
			vec2 mal = vec2(7.0 / (pitch * 2.0), 1.0);
			vec3 o = zimmerwand(vec2(s.x - mitte, s.y + mass.y) * mal, sicht * mal, vec3(7.0, 5.5, 3.2));
			vec3 drin = textureLod(raum_laeden, vec3(o.xy, float(l)), clamp(log2(max(fw * 130.0, 1.0)), 0.0, 8.0)).rgb * 0.24 * (0.8 + 0.5 * zuf) * ladenlicht(los);
			ueber(f, mix(rahmen, GLAS + vec3(0.03), glas), drin * glas, glas, 0.85, an);
			vec2 t = vec2(u - (paar * 2.0 + felder_ * 0.5) * pitch, v - 3.60);
			if (fract(los * 43.0) < 0.55) f.farbe = mix(f.farbe, brett, raster(t, vec2(min(felder_ * pitch - 0.5, 6.4) * 0.5, 0.27), vec2(EINZELN), w));
		} else if ((schalter & 16) != 0 && L > 7.0 && pitch > 2.0 && abs(sp - floor(zahl * 0.5)) < 0.5) {
			float halb = min(1.35, pitch * 0.5 - 0.22), oben = min(3.15, eg - 0.55);
			f.farbe = mix(f.farbe, hell, bogenfeld(p, halb + 0.18, 0.0, oben + 0.18, fw));
			ueber(f, srgb(haus > 0.5 ? vec3(0.42, 0.30, 0.21) : vec3(0.29, 0.36, 0.32)), vec3(0.0), 0.0, 0.55, bogenfeld(p, halb, 0.0, oben, fw));
		} else if ((schalter & 32) != 0 && pitch > 1.8) {
			float halb = clamp(pitch * 0.5 - 0.50, 0.42, 1.40), oben = min(eg - 0.55, 2.0 * halb + 2.2), von = abs(sp - floor(zahl * 0.5)) < 0.5 ? 0.05 : 0.95;
			f.farbe = mix(f.farbe, hell, bogenfeld(p, halb + 0.22, von - 0.12, oben + 0.22, fw));
			ueber(f, GLAS * 2.0 + 0.03, vec3(0.03) * stadtlicht.x, 0.8, 0.7, bogenfeld(p, halb, von, oben, fw));
		} else if (abs(sp - ((schalter & 16) != 0 ? 0.0 : floor(zahl * 0.5))) < 0.5 && (L > 3.4 || fract(haus * 17.0 + L * 3.7) < 0.4)) {
			vec2 h = vec2(0.56, 1.20), s = p - vec2(0.0, 1.24);
			f.farbe = mix(f.farbe, hell, raster(s, h + 0.16, vec2(EINZELN), w));
			const vec3 TUER[5] = {vec3(0.40, 0.28, 0.20), vec3(0.24, 0.31, 0.28), vec3(0.30, 0.17, 0.13), vec3(0.22, 0.26, 0.33), vec3(0.48, 0.37, 0.27)};
			ueber(f, srgb(typ == 6 ? vec3(0.17, 0.39, 0.29) : TUER[int(floor(haus * 4.99))]), vec3(0.0), 0.0, 0.6, raster(s, h, vec2(EINZELN), w));
		} else if (H > 2.9) {
			vec2 h = vec2(typ == 3 ? min(0.84, pitch * 0.40) : clamp(pitch * 0.20, 0.40, 0.60), min(0.85, eg * 0.23)), s = p - vec2(0.0, min(eg * 0.54, H - 1.25));
			f.farbe = mix(f.farbe, hell, raster(s, h + 0.13, vec2(pitch, EINZELN), w));
			fenster(f, s, h, sicht, glatt, (schalter & 8) != 0 ? srgb(vec3(0.36, 0.28, 0.23)) : vec3(0.72, 0.71, 0.67), 0.24 + 0.75 * zufall(vec2(sp, 23.0) + floor(haus * 419.0)), zuf,
				brennt(fract(zuf * 61.0), stadtlicht.z * stadtlicht.y, w.x / pitch) * lampenfarbe(zuf) * 1.7, raster(s, h, vec2(pitch, EINZELN), w), fw);
		}
	}
	if (typ == 5 && L > 3.5 && H > 6.0) {
		float zahl = max(1.0, floor(L / 5.2)), pitch = L / zahl;
		vec2 p = vec2(mod(u, pitch) - pitch * 0.5, v);
		f.farbe = mix(f.farbe, hell * 0.86, bogenfeld(p, 1.08, 2.6, H - 1.6, fw));
		ueber(f, GLAS * vec3(1.3, 1.5, 1.4), vec3(0.0), 0.8, 0.7, bogenfeld(p, 0.8, 2.9, H - 1.9, fw));
	}
	if (L > 6.0 && H > 5.0 && v < H + 0.4 && typ != 5) f.farbe = mix(f.farbe, fract(haus * 71.0) < 0.35 ? vec3(0.13, 0.085, 0.06) : vec3(0.27, 0.28, 0.285), streifen(u - (haus > 0.5 ? L - 0.20 : 0.20), 0.05, w.x));
}

void stein(inout Flaeche f, vec4 farbe, vec3 n, vec3 ort) {
	vec3 c = srgb(farbe.rgb);
	float dunkelster = min(farbe.r, min(farbe.g, farbe.b));
	int nr = int(farbe.a * 255.0 + 0.5);
	if (nr == 1) c *= 0.70;
	else if (nr == 2) {
		if (n.y < 0.0) f.glut = vec3(0.45, 0.50, 0.51) * stadtlicht.x;
		c = vec3(0.045, 0.058, 0.060);
		f.glas = 0.8;
	} else if (c.b > c.r * 2.0 && c.b > 0.06 && c.b < 0.12) { c = GLAS; f.glas = 1.0; }
	else if (c.b > c.r * 2.0 && c.b > 0.5) { c = vec3(0.030, 0.055, 0.052); f.glas = 0.5; }
	else if (c.r > c.g * 2.2 && n.y > 0.25 && n.y < 0.95) c = (entfaerben(c, 0.42) * vec3(0.31, 0.30, 0.26) + 0.012) * 0.94;
	else if (c.g > c.r * 1.25) c = c.g > 0.35 ? entfaerben(c, 0.24) * vec3(0.64, 0.88, 1.0) * 0.26 : c * 0.95;
	else if (abs(n.y) < 0.3 && c.r > 0.33 && c.r > c.g * 1.42 && c.r < c.g * 2.2 && c.b > c.g * 0.4) c *= vec3(0.80, 0.72, 0.66) * 0.98;
	else if (c.r > 0.45 && c.b < 0.034) c *= 0.9;
	else if (!(c.r > c.g * 1.5 && c.g > c.b * 1.15 && c.r < 0.16)) {
		if (n.y > 0.95) c *= 0.70;
		c = entfaerben(c, 0.12) * 0.80 * 0.93;
	}
	f.farbe = c;
}

void dach(inout Flaeche f, vec4 farbe, vec3 n, vec3 ort) {
	vec3 c = entfaerben(srgb(farbe.rgb), 0.28) * vec3(0.54, 0.485, 0.40);
	int deckung = int(round(255.0 * (1.0 - farbe.a))) & 7;
	if (deckung == 0) deckung = n.y < 0.945 ? 1 : (n.y < 0.985 ? 2 : 3);
	float flecken = rauschen(ort.xz * 0.23) * 0.6 + rauschen(ort.xz * 0.9) * 0.4;
	if (deckung == 1) c = (c * 0.60 + 0.022 + 0.032 * (1.0 - smoothstep(0.0, 0.06, dot(c, GRAU)))) * (0.86 + 0.22 * flecken);
	else c *= 0.84 + 0.26 * flecken;
	f.farbe = c;
}

void moebel(inout Flaeche f, vec4 farbe, vec3 n) {
	const float DUNKLER[13] = {0.62, 0.68, 0.72, 0.80, 0.50, 0.60, 0.62, 0.66, 0.72, 0.62, 0.62, 0.80, 0.62};
	int art = int(farbe.a * 255.0 + 0.5);
	vec3 c = srgb(farbe.rgb) * (art < 13 ? DUNKLER[art] : 0.62);
	if (art == 7) { if (n.y < -0.2) f.glut = c * 0.55 * stadtlicht.x; }
	else if (art == 8) c = vec3(0.30, 0.27, 0.24);
	else if (art == 10) f.glut = vec3(0.16, 0.155, 0.14) * stadtlicht.x + vec3(1.0, 0.70, 0.40) * 9.0 * stadtlicht.y;
	else if (art == 12) c = vec3(0.12, 0.09, 0.07);
	f.farbe = c;
}

void fahrzeug(inout Flaeche f, vec4 farbe, bool lack, uvec4 ding, bool hinten) {
	int art = int(farbe.a * 255.0 + 0.5);
	vec3 c = srgb(farbe.rgb);
	if (hinten && art < 0x11) { f.farbe = vec3(0.03); f.ao = 0.3; return; }
	if (art == 0x01 || art == 0x02 || art == 0x15) {
		if (lack) c *= srgb(unpackUnorm4x8(ding.z).rgb);
		c *= mix(0.42, 0.80, dot(c, GRAU)) * (art == 0x02 ? 0.55 : 1.0);
		f.glas = 0.55;
	} else if (art == 0x06 || art == 0x07 || art == 0x09 || art == 0x0A) c = vec3(0.32);
	else if (art == 0x04 || art == 0x08 || art == 0x03 || art == 0x16 || art == 0x17) c = vec3(0.016);
	else if (art == 0x0B) { c = vec3(0.09, 0.095, 0.10); f.glas = 1.0; if ((ding.w & 1u) != 0u) f.glut = vec3(3.0, 2.95, 2.8) * (1.0 + 1.5 * stadtlicht.y); }
	else if (art == 0x0D) { c *= vec3(0.20, 0.10, 0.10); if ((ding.w & 2u) != 0u) f.glut = vec3(1.7, 0.028, 0.012) * 0.30 * stadtlicht.y; }
	else if (art == 0x0C || art == 0x0E) c *= vec3(0.20, 0.15, 0.10);
	else if (art == 0x05 || art == 0x13) c = vec3(0.03);
	else c *= 0.78;
	f.farbe = c;
}

void zug(inout Flaeche f, uvec4 satz, uvec4 ding) {
	vec4 farbe = unpackUnorm4x8(satz.x);
	uint art = satz.z & 255u;
	vec3 c = srgb(farbe.rgb);
	if (min(farbe.r, min(farbe.g, farbe.b)) > 0.995) c *= srgb(unpackUnorm4x8(ding.z).rgb);
	if (art == 3u || art == 1u && (satz.z >> 8) != 0u) {
		c = vec3(0.010);
		f.glas = 0.9;
		f.glut = vec3(0.20, 0.21, 0.22) * 0.26 * 0.8 * (0.35 + 0.65 * stadtlicht.x + 2.0 * stadtlicht.y);
	} else if (art == 5u || art == 7u) {
		if (max(farbe.r, max(farbe.g, farbe.b)) < 0.24) { c = vec3(0.012, 0.014, 0.017); f.glas = 1.0; }
		else { c *= mix(0.62, 0.84, dot(c, GRAU)) * 0.9; f.glas = 0.25; }
	} else if (art == 4u || art == 6u) c = vec3(0.02);
	else c = art == 2u ? c * 0.5 : mix(c * 0.72, vec3(0.075, 0.060, 0.048), 0.30);
	f.farbe = c;
}

void boden(inout Flaeche f, vec3 ort, vec3 n, float fw) {
	vec2 uv = (ort.xz - ECKE) / SEITE, p = vec2(ort.x, -ort.z);
	vec4 k = textureLod(karte, uv, 0.0), bd = (textureLod(belag, uv, 0.0) - 0.5) * 8.0;
	vec3 d = (k.rgb - 0.5) * 8.0;
	if ((textureLod(ufer, uv, 0.0).r - 0.5) * 8.0 > -3.97) bd.g = -4.0;
	float flecken = rauschen(p * 0.11) * 0.55 + rauschen(p * 0.63 + 40.0) * 0.45, grau = 0.80 + 0.36 * flecken;
	float strasse = innen(d.r, fw), rest = 1.0 - strasse;
	float kies = innen(bd.r, fw) * rest; rest -= kies;
	float gruen = innen(d.b, fw) * rest; rest -= gruen;
	float platz = innen(d.g, fw) * rest; rest -= platz;
	vec3 teer = mix(srgb(vec3(0.300, 0.300, 0.306)), srgb(vec3(0.372, 0.368, 0.360)), smoothstep(0.44, 0.58, rauschen(p * 0.045 + 11.0) * 0.7 + rauschen(p * 0.21) * 0.3)) * (0.82 + 0.30 * flecken);
	vec3 c = mix(teer * 1.13, srgb(vec3(0.440, 0.428, 0.415)) * grau * 0.88, innen(bd.b, fw)) * strasse;
	c += srgb(vec3(0.50, 0.475, 0.455)) * grau * kies;
	c += mix(srgb(vec3(0.215, 0.275, 0.150)), srgb(vec3(0.330, 0.352, 0.205)), rauschen(p * 0.35) * 0.6 + rauschen(p * 1.9) * 0.4) * 0.90 * gruen;
	bool rathaus = p.y > -50.0 && p.y < 48.0 && p.x > -64.0 && p.x < 44.0 - 0.133 * p.y;
	c += (rathaus ? mix(srgb(vec3(0.40, 0.405, 0.42)), srgb(vec3(0.77, 0.75, 0.705)), muster(p, 14.0 - 0.133 * p.y, fw)) : srgb(vec3(0.480, 0.464, 0.440))) * grau * platz;
	c += srgb(vec3(0.478, 0.470, 0.454)) * grau * rest;
	c = mix(c, srgb(vec3(0.570, 0.562, 0.545)) * 0.92, innen(d.r + 0.13, fw) * (1.0 - innen(d.r, fw)) * step(bd.r, -0.2)); // Bordstein
	float g = k.a * 4.0;
	c = mix(c, srgb(vec3(0.440, 0.432, 0.418)) * 0.95, (1.0 - innen(g - 1.12, fw)) * 0.85);
	c = mix(c, vec3(0.075, 0.066, 0.060), linie(g - 0.4975, 0.0725, fw) * (1.0 - smoothstep(0.10, 0.4, fw)));
	float steil = smoothstep(0.80, 0.70, n.y) * step(d.b, 0.5);
	c = mix(c, srgb(vec3(0.60, 0.56, 0.49)) * 0.95, steil);
	float nass = innen(bd.g, fw);
	merk = g < 1.12 ? 7 : nass > 0.5 ? 8 : steil > 0.5 ? 9 : strasse > 0.9 ? (bd.b > 0.0 ? 6 : 1) : kies > 0.9 ? 2 : gruen > 0.9 ? 3 : platz > 0.9 ? 4 : rest > 0.9 ? 5 : 0;
	f.farbe = mix(c, vec3(0.022, 0.040, 0.034), nass);
	f.glas = 0.5 * nass;
}

// Licht, das der Strahl von seinem Treffer mitbringt. w = Meter auf der Fläche je Bildpunkt, schräg gesehen mehr
vec3 zeichne(Fund f, vec3 von, vec3 zu, float punkt) {
	vec3 ort = von + zu * f.t, n = f.n;
	vec4 farbe = unpackUnorm4x8(f.satz.x);
	uint art = f.satz.y & 255u;
	if (dot(n, zu) > 0.0 && art != BODEN) n = -n;
	float schraeg = max(abs(dot(n, zu)), 0.08);
	Flaeche s = Flaeche(vec3(0.5), vec3(0.0), vec3(0.0), 0.0, 0.9);
	float sonnig = 1.0;
	if (art == FASSADE) {
		vec3 entlang = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.00001, 0.0, 0.0));
		float quer = abs(dot(zu, entlang)), hoch = abs(zu.y);
		fassade(s, f.satz, f.b, n, zu, clamp(punkt * vec2(mix(1.0, 1.0 / schraeg, quer), mix(1.0, 1.0 / schraeg, hoch)) * 1.2, 0.004, 40.0));
	} else if (art == BODEN) boden(s, ort, n, clamp(punkt / schraeg * 0.7, 0.004, 2.0));
	else if (art == STEIN) stein(s, farbe, n, ort);
	else if (art == DACH) dach(s, farbe, n, ort);
	else if (art == MOEBEL) moebel(s, farbe, n);
	else if (art == FAHRZEUG) fahrzeug(s, farbe, (f.satz.y >> 16 & 1u) != 0u, f.ding, f.hinten);
	else if (art == ZUG) zug(s, f.satz, f.ding);
	else if (art == LAUB) {
		vec2 uv = unpackUnorm2x16(mehr[f.satz.z]) * f.b.x + unpackUnorm2x16(mehr[f.satz.z + 1u]) * f.b.y + unpackUnorm2x16(mehr[f.satz.z + 2u]) * f.b.z;
		vec4 blatt = textureLod(laub_farbe, vec3(uv, float(f.satz.y >> 8 & 255u)), clamp(log2(max(punkt * 1024.0 / 1.6, 1.0)), 0.0, 6.0));
		s.farbe = blatt.rgb * srgb(farbe.rgb) / 0.612 * vec3(1.05, 1.02, 0.95);
		s.durch = s.farbe * s.farbe * vec3(1.25, 1.15, 0.45);
		s.ao = farbe.a;
		sonnig = mix(1.0, farbe.a, 0.35) * 0.85;
		n = f.n; // die Normale der ganzen Krone
	} else if (art == RINDE) s.farbe = srgb((f.satz.y >> 8 & 255u) == 1u ? vec3(0.56, 0.54, 0.45) : vec3(0.42, 0.375, 0.32)) * vec3(0.71, 0.71, 0.66);
	else if (art == GLEIS) s.farbe = mix(srgb(vec3(0.50, 0.475, 0.455)), srgb(vec3(0.56, 0.55, 0.52)), 0.35 * farbe.r);
	else if (art == WASSER) { s.farbe = vec3(0.044, 0.066, 0.043); s.glas = 0.4; }
	else if (art == SCHEIBE) { s.farbe = vec3(0.012); s.glas = 1.0; }
	else if (art == FIGUR) { s.farbe = srgb(farbe.rgb); s.ao = 0.76; }

	merk = int(art) * 64 + (art == BODEN ? merk : art == STEIN || art == MOEBEL || art == FAHRZEUG ? int(farbe.a * 255.0 + 0.5) & 63 : art == DACH ? int(round(255.0 * (1.0 - farbe.a))) & 7 : art == ZUG ? int(f.satz.z & 7u) : 0);
	merk_weit = f.t;
	float ns = dot(n, sonne.xyz);
	vec3 licht = himmelslicht(n) * s.ao + lampenlicht(ort, n);
	float hell = 0.0;
	if (ns > 0.0 || dot(s.durch, s.durch) > 0.0) {
		vec3 ab = ort + n * (0.02 + f.t * 0.0005);
		hell = verdeckt(false, ab, sonne.xyz, 400.0) || verdeckt(true, ab, sonne.xyz, 60.0) ? 0.0 : sonnig;
	}
	merk_hell = hell;
	vec3 c = s.farbe * (licht + sonnenlicht.rgb * max(ns, 0.0) * hell) + s.durch * sonnenlicht.rgb * (1.0 - max(ns, 0.0)) * hell + s.glut;
	// Auch Mattes glänzt ein wenig, auf Dunklem sieht man es
	float matt = art == LAUB || art == BODEN || art == MOEBEL && int(farbe.a * 255.0 + 0.5) == 7 ? 0.006 : art == DACH ? 0.003 : 0.018;
	c += himmelslicht(normalize(reflect(zu, n) + vec3(0.0, 0.001, 0.0))) * matt * s.ao * (1.0 - s.glas);
	if (s.glas > 0.0) { // Glas zeigt den Himmel, unten die Häuser gegenüber
		vec3 r = reflect(zu, n);
		float f0 = 0.12 * s.glas, f1 = f0 + (1.0 - f0) * pow(1.0 - schraeg, 5.0) * s.glas;
		c += himmelsbild(vec3(r.x, abs(r.y) + 0.02, r.z)) * mix(0.42, 1.0, smoothstep(0.30, 0.40, r.y)) * f1;
	}
	return im_dunst(c, zu, f.t);
}

vec4 sieh(vec3 von, vec3 zu, float fuss, float winkel) {
	Fund f, g;
	bool a = suche(false, von, zu, 1500.0, fuss, winkel, f), b = suche(true, von, zu, a ? f.t : 1500.0, fuss, winkel, g);
	if (b) f = g;
	return a || b ? vec4(zeichne(f, von, zu, fuss + f.t * winkel), 1.0) : vec4(0.0);
}

vec3 zur_welt(vec3 v) { return vec3(dot(kamera[0].xyz, v), dot(kamera[1].xyz, v), dot(kamera[2].xyz, v)); }
vec3 blick(vec2 px) { // Richtung durch eine Stelle des Bildes, im Kameraraum, z = -1
	vec2 uv = px / vec2(wahl.xy);
	return vec3((uv.x * 2.0 - 1.0) / linse.x, (1.0 - uv.y * 2.0) / linse.y, -1.0);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, wahl.xy))) return;
	vec3 auge = vec3(kamera[0].w, kamera[1].w, kamera[2].w);
	vec4 summe = vec4(0.0);
	if (wahl.w == 2) {
		vec3 zu = normalize(zur_welt(blick(vec2(px) + 0.5)));
		vec4 c = sieh(auge, zu, 0.0, sonnenlicht.w);
		float weit = linse.w / (texelFetch(tiefe, px, 0).r + linse.z) * length(blick(vec2(px) + 0.5));
		vec3 e = max(texelFetch(fertig, px, 0).rgb, 0.0001);
		c.rgb = max(c.rgb, 0.0001);
		summe = c.a > 0.0 && abs(merk_weit / weit - 1.0) < 0.012 ? vec4(log2(c.rgb / e), float(merk) + 0.5 * merk_hell) : vec4(merk_weit, weit, 0.0, -1.0);
	} else if (wahl.w == 1) {
		vec3 zu = normalize(zur_welt(blick(vec2(px) + 0.5)));
		summe = sieh(auge, zu, 0.0, sonnenlicht.w);
		if (summe.a == 0.0) summe = vec4(himmelsbild(zu), 1.0);
	} else {
		float d = texelFetch(tiefe, px, 0).r;
		vec4 g = texelFetch(lage, px, 0);
		float rau = (g.w > 0.5 ? 1.0 - g.w : g.w) * 255.0 / 127.0;
		float glatt = 1.0 - smoothstep(0.30, 0.55, rau);
		if (d > 0.0 && glatt > 0.0) {
			// Normalen liegen nur auf acht Bit genau vor. Der Durchschnitt mit gleich gerichteten Nachbarn ist feiner, sonst
			// bekämen gerade Kanten im Spiegelbild Treppen.
			vec3 n = normalize(g.xyz * 2.0 - 1.0), mittel = n, quer = vec3(0.0), hoch = vec3(0.0);
			vec2 zahl = vec2(4.0);
			for (int y = -2; y <= 2; y++) {
				for (int x = -2; x <= 2; x++) {
					vec4 nachbar = texelFetch(lage, clamp(px + ivec2(x, y), ivec2(0), wahl.xy - 1), 0);
					vec3 m = normalize(nachbar.xyz * 2.0 - 1.0);
					float gleich = step(abs(nachbar.w - g.w), 0.012), rund = gleich * step(0.9, dot(m, n));
					mittel += m * step(0.9996, dot(m, n)) * gleich;
					quer += (m - n) * float(x) * rund;
					hoch += (m - n) * float(y) * rund;
					zahl += vec2(x * x, y * y) * rund;
				}
			}
			n = normalize(zur_welt(mittel));
			// So weit dreht sich die Fläche von einem Bildpunkt zum nächsten. Auf Leisten, Rundungen und Wellen sieht einer deshalb
			// viel mehr als auf einer ebenen Scheibe, ohne das glitzert es dort.
			quer = zur_welt(quer) / zahl.x;
			hoch = zur_welt(hoch) / zahl.y;
			float krumm = max(length(quer), length(hoch));
			float z = linse.w / (d + linse.z); // Abstand nach vorn, die Tiefe läuft von 1 (nah) bis 0
			vec3 ort = auge + zur_welt(blick(vec2(px) + 0.5)) * z;
			float vorne = dot(ort - auge, n);
			const vec2 STELLE[4] = {vec2(-0.125, -0.375), vec2(0.375, -0.125), vec2(-0.375, 0.125), vec2(0.125, 0.375)};
			int viele = rau > 0.2 ? 1 : clamp(krumm > 0.02 ? wahl.z * 2 : wahl.z, 1, 4);
			float breit = sonnenlicht.w + 2.0 * krumm / sqrt(float(viele));
			for (int i = 0; i < viele; i++) {
				vec2 neben = viele > 1 ? STELLE[i] : vec2(0.0);
				vec3 v = normalize(zur_welt(blick(vec2(px) + 0.5 + neben)));
				float nah = dot(v, n);
				vec3 p = nah < -0.05 ? auge + v * (vorne / nah) : ort;
				vec3 r = reflect(v, normalize(n + quer * neben.x + hoch * neben.y));
				float weit = distance(p, auge);
				vec4 c = sieh(p + n * (0.012 + weit * 0.0006), r, weit * sonnenlicht.w, breit);
				summe += vec4(min(c.rgb, 40.0), c.a);
			}
			if (summe.a > 0.0) summe = vec4(summe.rgb / summe.a, summe.a / float(viele) * glatt);
		}
	}
	imageStore(bild, px, summe);
}
