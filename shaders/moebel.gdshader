// Straßenmöbel, Laternen, Masten, Geländer, Schienen und Tauben. Was eine Fläche ist, sagt die Nummer im Alphakanal ihrer Ecken,
// in moebel.py und requisiten.py als #RRGGBBNN geschrieben. Ohne Nummer ist sie lackiertes Metall.
shader_type spatial;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
global uniform vec4 stadtlicht; // Tageslicht (Nachmittag = 1), Lampen (Nacht = 1), siehe daylight.gd
uniform sampler2DArray plakate : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // plakate.webp
varying vec3 ort;        // im Modell
varying vec3 hin;        // Normale im Modell
varying flat vec3 ax;    // seine Achsen im Kameraraum
varying flat vec3 ay;
varying flat vec3 az;
varying flat int art;
varying flat float los;  // Zufallszahl des einzelnen Stücks

const int GRANIT = 1, BETONTEIL = 2, LATTEN = 3, LACKHOLZ = 4, ZINK = 5, GUMMI = 6, TUCH = 7, PAPIER = 8, GEFIEDER = 9, LAMPE = 10, ERDE = 11, SCHIENE = 12;

void vertex() {
	ort = VERTEX;
	hin = NORMAL;
	art = int(COLOR.a * 255.0 + 0.5);
	los = zufall(floor(MODEL_MATRIX[3].xz * 4.0));
	ax = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	ay = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	az = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

// Taube: teil 0 = Körper im Flug, 1 = Körper mit angelegten Flügeln, 2 = offener Flügel. Auf dem Körper läuft u.x vom Schwanz zum
// Schnabel, auf dem Flügel vom Körper zur Spitze und u.y von der Vorder- zur Hinterkante
vec3 gefieder(int teil, vec2 u, float schraeg, out float metall) {
	vec3 grau = vec3(0.128, 0.142, 0.162), dunkel = vec3(0.028, 0.030, 0.035), c = grau;
	metall = 0.0;
	if (teil < 2) {
		float hals = smoothstep(0.42, 0.52, u.x), kopf = smoothstep(0.62, 0.69, u.x);
		vec3 schiller = mix(vec3(0.022, 0.085, 0.058), vec3(0.085, 0.034, 0.080), smoothstep(0.35, 0.8, schraeg + 0.25 * sin(u.x * 60.0)));
		c = mix(vec3(0.26, 0.28, 0.30), c, smoothstep(0.16, 0.22, u.x));         // heller Bürzel
		c = mix(c * 0.75, c, smoothstep(0.08, 0.15, u.x));
		c = mix(dunkel, c, smoothstep(0.025, 0.040, u.x));                       // Schwanzbinde
		c = mix(c, mix(schiller, vec3(0.070, 0.080, 0.096), kopf), hals);
		metall = 0.5 * hals * (1.0 - kopf);
		if (teil == 0) return c;
		// Der Flügel von der Seite: v.x vom Bug zur Spitze, v.y quer dazu, 0 oben und 1 unten
		vec2 p = vec2(-ort.z, ort.y) - vec2(0.066, 0.143), v = vec2(dot(p, vec2(-0.9334, -0.3587)) / 0.259, 0.0);
		float hoch = 0.0475 * pow(smoothstep(-0.05, 0.30, v.x), 0.6) * (1.0 - 0.90 * smoothstep(0.30, 1.05, v.x));
		v.y = 0.5 - 0.5 * dot(p, vec2(-0.3587, 0.9334)) / max(hoch, 0.0001);
		float drauf = step(0.0, v.x) * step(0.0, v.y) * step(v.y, 1.0);
		vec3 f = mix(grau * 1.45, grau * 1.05, v.x);
		float binde = max(step(abs(v.x - 0.47 - 0.12 * v.y), 0.028), step(abs(v.x - 0.63 - 0.12 * v.y), 0.036)) * step(0.16, v.y);
		f = mix(f, dunkel, max(binde, smoothstep(0.76, 0.86, v.x)));
		f *= 0.80 + 0.28 * smoothstep(0.0, 0.3, fract(v.y * 6.0 + v.x * 2.0));   // Federn
		f *= 0.55 + 0.45 * smoothstep(0.0, 0.07, min(v.y, min(1.0 - v.y, v.x * 3.0)));
		metall *= 1.0 - drauf;
		return mix(c * mix(0.6, 1.0, smoothstep(1.0, 1.12, v.y)), f, drauf);
	}
	float binde = max(step(abs(u.y - 0.52), 0.05), step(abs(u.y - 0.74), 0.06)) * step(u.x, 0.55);
	c = mix(mix(grau * 1.45, grau * 1.05, u.x), dunkel, max(binde, smoothstep(0.62, 0.9, u.x + 0.25 * (0.5 - u.y))));
	return c * (0.80 + 0.28 * smoothstep(0.0, 0.25, fract(u.x * 13.0 - u.y * 1.2 * u.x)));
}

void fragment() {
	vec3 c = srgb(COLOR.rgb), h = abs(hin), licht = vec3(0.0);
	float metall = 0.0, glanz = 0.5;
	bool quer = h.x > max(h.y, h.z), liegt = h.y > max(h.x, h.z);
	// Ebene Koordinaten von der Seite, auf die die Fläche schaut
	vec2 q = vec2(quer ? ort.z : ort.x, liegt ? ort.z : ort.y), qx = dFdx(q), qy = dFdy(q), ux = dFdx(UV), uy = dFdy(UV);
	float punkt = max(length(dFdx(ort)), length(dFdy(ort))); // so viele Meter deckt ein Bildpunkt
	Stoff s = Stoff(vec3(1.0), vec3(0.0, 0.0, 1.0), 1.0, 0.46);
	if (art == GRANIT) {
		s = stoff(q, BETON, qx, qy);
		c *= 0.68 * s.farbe * mix(1.0, 0.70 + 0.60 * rauschen(q * 230.0), 1.0 - smoothstep(0.002, 0.006, punkt)) * (0.84 + 0.30 * rauschen(q * 2.3 + los * 40.0));
		s.rau = 0.78;
	} else if (art == BETONTEIL) {
		s = stoff(q, BETON, qx, qy);
		c *= 0.72 * s.farbe * (0.84 + 0.30 * rauschen(q * 3.1 + los * 40.0));
	} else if (art == LATTEN || art == LACKHOLZ) {
		s = stoff(q.yx + los * 5.0, HOLZ, qx.yx, qy.yx);
		c *= art == LATTEN ? 0.80 * s.farbe : 0.50 * mix(vec3(1.0), s.farbe, 0.45);
		s.relief = s.relief.yxz;
		s.rau = art == LATTEN ? s.rau : 0.55;
	} else if (art == ZINK) {
		c *= 0.60 * (0.86 + 0.28 * rauschen(q * 34.0));
		metall = 0.65;
		s.rau = 0.44;
	} else if (art == GUMMI) {
		c *= 0.62;
		s.rau = 0.75;
	} else if (art == TUCH) {
		s = stoff(q, GEWEBE, qx, qy);
		c *= 0.66 * s.farbe * (0.92 + 0.12 * rauschen(q * 1.7));
		glanz = 0.25;
		if (hin.y < -0.2) licht = c * 0.55 * stadtlicht.x; // von unten scheint die Sonne durch
	} else if (art == PAPIER) { // Nr. 0 bis 14 Plakate, an jeder Säule in anderer Reihenfolge, 15 der Aushang
		float nr = floor(UV2.x + 0.5);
		if (nr < 14.5) nr = mod(nr + floor(los * 15.0), 15.0);
		c = textureGrad(plakate, vec3(UV, nr), ux, uy).rgb * 0.72;
		c *= 0.90 + 0.14 * rauschen(ort.xy * 3.0 + nr);
		vec2 beule_ = vec2(rauschen(UV * vec2(4.0, 6.0) + nr), rauschen(UV * vec2(5.0, 4.0) + nr + 9.0)) - 0.5;
		s.relief = normalize(vec3(beule_ * 0.16, 1.0));
		s.rau = 0.52;
	} else if (art == GEFIEDER) {
		c = gefieder(int(UV2.x + 0.5), UV, dot(NORMAL, VIEW), metall);
		s.rau = mix(0.85, 0.42, metall * 2.0);
		glanz = 0.3;
	} else if (art == LAMPE) {
		licht = vec3(0.16, 0.155, 0.14) * stadtlicht.x + vec3(1.0, 0.70, 0.40) * 9.0 * stadtlicht.y;
		s.rau = 0.25;
	} else if (art == ERDE) {
		s = stoff(q, KIES, qx, qy);
		c *= 0.8 * s.farbe;
	} else if (art == SCHIENE) { // oben blank gefahren (UV.x = 1), an den Seiten rostig
		// Schmaler als ein Bildpunkt blitzte der Kopf nur noch als Reihe weißer Punkte auf
		float blank = UV.x * (1.0 - smoothstep(0.025, 0.075, fwidth(UV.y)));
		c = mix(vec3(0.090, 0.056, 0.038) * (0.70 + 0.60 * rauschen(q * vec2(9.0, 9.0))), vec3(0.40, 0.39, 0.38), blank);
		metall = 0.9 * blank;
		s.rau = mix(0.88, 0.30, blank);
	} else {
		c *= 0.62; // die Farben sind heller angelegt, als Lack in echtem Licht sein darf
		float bunt = max(COLOR.r, max(COLOR.g, COLOR.b)) - min(COLOR.r, min(COLOR.g, COLOR.b));
		if (bunt < 0.09 && COLOR.r < 0.65) metall = 0.35;
	}
	ALBEDO = c;
	NORMAL = normalize(NORMAL * s.relief.z + ((quer ? az : ax) * s.relief.x + (liegt ? az : ay) * s.relief.y));
	METALLIC = metall;
	ROUGHNESS = s.rau;
	SPECULAR = glanz;
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
	AO = s.ao;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = licht;
}
