// Hausfassaden: Fenster, Laeden, Gesimse und Tueren entstehen aus Wandlaenge und Hoehe.
// UV = Meter auf der Wand, UV2 = (Wandlaenge, Traufhoehe), COLOR.rgb = Putzfarbe, COLOR.a = Fassadentyp.
// Typen: 0 leer, 1 Wohnhaus, 2 Ladenzeile, 3 Nachkriegsbau, 4 Arkaden, 5 Kirche
shader_type spatial;
render_mode specular_disabled;
#include "toon.gdshaderinc"
const float GESCHOSS = 3.25;
varying flat int typ;
varying flat float haus; // Zufallswert je Wand

void vertex() {
	typ = int(COLOR.a * 255.0 / 16.0);
	haus = zufall(floor(COLOR.rg * 255.0 + 0.5) + floor(UV2 * vec2(2.0, 5.0) + 0.5));
}

float kasten(vec2 p, vec2 halb, float fw) {
	vec2 d = abs(p) - halb;
	return 1.0 - smoothstep(-fw, fw, max(d.x, d.y));
}
float bogenfeld(vec2 p, float b, float unten, float oben, float fw) {
	float r = b;
	float e = p.y > oben - r ? length(vec2(p.x, p.y - (oben - r))) - r : max(abs(p.x) - b, unten - p.y);
	return 1.0 - smoothstep(-fw, fw, e);
}

void fragment() {
	vec3 putz = srgb(COLOR.rgb);
	vec3 c = putz;
	if (typ > 0) {
		float L = UV2.x, H = UV2.y, u = UV.x, v = UV.y;
		vec2 fwv = fwidth(UV);
		float fw = clamp(max(fwv.x, fwv.y) * 0.6, 0.004, 0.6);
		float eg = (typ == 2 || typ == 4) ? 4.3 : 3.5;
		vec3 hell = mix(putz, vec3(0.95, 0.92, 0.85), 0.75);
		vec3 dunkel = putz * 0.72;
		vec3 glas = mix(vec3(0.030, 0.062, 0.105), vec3(0.10, 0.17, 0.25), clamp((v - eg) / 14.0, 0.0, 1.0));
		// Sockel und Gesims
		c = mix(c, dunkel, 1.0 - smoothstep(-fw, fw, v - 0.55));
		if (v > eg - 0.25 && typ != 5) {
			c = mix(c, hell, kasten(vec2(0.0, v - eg + 0.02), vec2(1.0, 0.13), fw));
			// Obergeschosse
			float y = mod(v - eg, GESCHOSS);
			float st = floor((v - eg) / GESCHOSS);
			float pitch0 = typ == 3 ? 2.1 : 2.75;
			float n = floor((L - 0.7) / pitch0);
			if (v > eg && n >= 1.0 && v < H - 0.4) {
				float pitch = L / n;
				float sp = floor(u / pitch);
				vec2 p = vec2(u - (sp + 0.5) * pitch, y - 1.72);
				float zuf = zufall(vec2(sp, st) + haus * 40.0);
				vec2 h = typ == 3 ? vec2(0.78, 0.72) : vec2(0.52, 0.86);
				if (typ != 3 && haus > 0.52 && pitch > 2.3) {
					vec3 laden = haus > 0.78 ? srgb(vec3(0.33, 0.47, 0.37)) : srgb(vec3(0.52, 0.36, 0.26));
					float sl = kasten(vec2(abs(p.x) - 0.93, p.y), vec2(0.25, 0.9), fw);
					c = mix(c, laden * (0.86 + 0.14 * step(0.5, fract(v * 6.0))), sl);
				}
				c = mix(c, hell, kasten(p, h + 0.15, fw));
				c = mix(c, dunkel, kasten(p + vec2(0.0, h.y + 0.17), vec2(h.x + 0.24, 0.05), fw));
				vec3 g = zuf > 0.90 ? srgb(vec3(0.98, 0.84, 0.55)) : glas;
				g = mix(g, vec3(0.75, 0.74, 0.70), (zuf < 0.35 ? 0.7 : 0.0) * step(0.28, abs(p.x)) * step(-0.2, p.y));
				g += 0.10 * step(0.0, sin((p.x + p.y) * 5.0 + zuf * 6.0) - 0.55) * step(zuf, 0.9);
				float gl = kasten(p, h, fw);
				c = mix(c, g, gl);
				float sprosse = max(kasten(vec2(p.x, 0.0), vec2(0.035, 1.0), fw), typ == 3 ? 0.0 : kasten(vec2(p.y - 0.28, 0.0), vec2(0.035, 1.0), fw));
				c = mix(c, hell, sprosse * gl * (1.0 - smoothstep(0.05, 0.16, fw)));
			}
		}
		// Erdgeschoss
		if (v < eg - 0.1 && typ != 5) {
			float pe = typ == 1 ? 2.75 : (typ == 4 ? 4.4 : 3.7);
			float n = max(1.0, floor((L - 0.4) / pe));
			float pitch = L / n;
			float sp = floor(u / pitch);
			float zuf = zufall(vec2(sp, 7.0) + haus * 31.0);
			vec2 p = vec2(u - (sp + 0.5) * pitch, v);
			vec3 warm = srgb(vec3(0.99, 0.86, 0.58));
			if (typ == 4) {
				float b = pitch * 0.5 - 0.75;
				c = mix(c, hell, bogenfeld(p, b + 0.25, 0.0, 3.85, fw));
				c = mix(c, zuf > 0.45 ? warm * 0.75 : glas, bogenfeld(p, b, 0.0, 3.6, fw));
				c = mix(c, glas * 0.6, kasten(vec2(p.x, p.y - 2.45), vec2(b, 0.06), fw));
			} else if (typ == 2) {
				const vec3 FARBEN[6] = {vec3(0.20, 0.33, 0.29), vec3(0.62, 0.20, 0.17), vec3(0.17, 0.25, 0.40), vec3(0.22, 0.20, 0.22), vec3(0.80, 0.60, 0.28), vec3(0.88, 0.85, 0.78)};
				vec3 schild = srgb(FARBEN[int(floor(zufall(vec2(floor(sp / 2.0), 3.0) + haus * 17.0) * 5.99))]);
				c = mix(c, dunkel, kasten(p - vec2(0.0, 1.75), vec2(pitch * 0.5 - 0.22, 1.62), fw));
				c = mix(c, zuf > 0.3 ? warm : glas * 1.6, kasten(p - vec2(0.0, 1.78), vec2(pitch * 0.5 - 0.34, 1.32), fw));
				c = mix(c, glas, kasten(p - vec2(0.0, 1.3), vec2(0.05, 1.9), fw));
				c = mix(c, glas * 1.2, kasten(p - vec2((zuf - 0.5) * 1.4, 0.95), vec2(0.42, 0.55), fw) * 0.65);
				c = mix(c, schild, kasten(p - vec2(0.0, 3.62), vec2(pitch * 0.5 - 0.25, 0.27), fw));
			} else {
				bool tuer = abs(sp - floor(n * 0.5)) < 0.5;
				if (tuer) {
					c = mix(c, hell, kasten(p - vec2(0.0, 1.25), vec2(0.72, 1.38), fw));
					c = mix(c, srgb(vec3(0.42, 0.27, 0.18)), kasten(p - vec2(0.0, 1.2), vec2(0.55, 1.22), fw));
				} else {
					vec2 q = p - vec2(0.0, 1.9);
					c = mix(c, hell, kasten(q, vec2(typ == 3 ? 0.98 : 0.68, 0.92), fw));
					c = mix(c, zuf > 0.7 ? warm : glas, kasten(q, vec2(typ == 3 ? 0.84 : 0.54, 0.78), fw));
				}
			}
		}
		if (typ == 5) {
			float n = max(1.0, floor(L / 5.2));
			float pitch = L / n;
			vec2 p = vec2(mod(u, pitch) - pitch * 0.5, v);
			if (L > 3.5) {
				c = mix(c, hell * 0.8, bogenfeld(p, 1.05, 2.6, H - 1.6, fw));
				c = mix(c, glas, bogenfeld(p, 0.8, 2.9, H - 1.9, fw));
			}
		}
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
