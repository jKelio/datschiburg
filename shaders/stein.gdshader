// Wahrzeichen, Mauern und Brücken. Am Farbton der Ecken erkennt der Shader, was er vor sich hat: Fensterglas, Wasser, Ziegel,
// Kupfer und Bronze, Backstein, Holz, Gold, Naturstein oder Putz. Nur die Bahnsteigdächer sagen es mit einer Nummer im Alphakanal
// (#RRGGBBNN), dort steht in UV die Lage auf dem Dach in Metern. Möbel und alles Bewegte zeichnen moebel.gdshader und fahrzeug.gdshader.
shader_type spatial;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
global uniform vec4 stadtlicht; // Tageslicht (Nachmittag = 1), Lampen (Nacht = 1), siehe daylight.gd
varying vec3 welt;
varying flat vec3 ton; // Farbe einer Ecke, gleich im ganzen Dreieck
varying flat int art;
const int DACHBAHN = 1, OBERLICHT = 2;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ton = COLOR.rgb;
	art = int(COLOR.a * 255.0 + 0.5);
}

void fragment() {
	// Die Kantenglättung rechnet auch Stellen knapp neben dem Dreieck. Auf den feinen Figuren der Brunnen rutscht der Verlauf
	// dort unter null, und es entstehen schwarze Punkte. Darum darf die Farbe nur wenig vom Ton der Ecke abweichen.
	vec3 c = srgb(clamp(COLOR.rgb, ton * 0.7, ton * 1.4));
	vec3 licht = vec3(0.0);
	float metall = 0.0, glanz = 0.35, dunkelster = min(ton.r, min(ton.g, ton.b));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	bool liegt = abs(n.y) > 0.95; // Böden und Deckplatten
	vec3 quer = liegt ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001, 0.0, 0.0));
	vec3 berg = liegt ? vec3(0.0, 0.0, -1.0) : normalize(vec3(0.0, 1.0, 0.0) - n * n.y);
	vec2 d = liegt ? vec2(welt.x, -welt.z) : vec2(dot(welt, quer), welt.y / sqrt(max(1.0 - n.y * n.y, 0.01)));
	vec2 dx = dFdx(d), dy = dFdy(d), ux = dFdx(UV), uy = dFdy(UV);
	Stoff s = Stoff(vec3(1.0), vec3(0.0, 0.0, 1.0), 1.0, 0.86);
	if (art == DACHBAHN) { // zwei Meter breite Bahnen, an den Nähten sammelt sich der Schmutz, Pfützen trocknen mit dunklem Rand
		vec2 q = vec2(abs(fract(UV.x / 2.0) - 0.5) * 2.0, abs(fract(UV.y / 6.0) - 0.5) * 6.0);
		float breit = max(length(ux), length(uy));
		float naht = max(1.0 - smoothstep(0.02, 0.035 + breit, q.x), 0.7 * (1.0 - smoothstep(0.02, 0.035 + breit, q.y))) * min(1.0, 0.05 / breit);
		s = stoff(UV, BETON, ux, uy);
		c = c * 0.74 * mix(vec3(1.0), s.farbe, 0.35) * (0.94 + 0.10 * zufall(floor(UV / vec2(2.0, 6.0) + 0.5))) * (1.0 - 0.34 * naht);
		float pfuetze = rauschen(UV * vec2(0.45, 0.8)) * 0.6 + rauschen(UV * 1.9) * 0.4;
		c *= mix(vec3(1.0), vec3(0.80, 0.77, 0.72), smoothstep(0.45, 0.80, pfuetze) + 0.5 * (1.0 - smoothstep(0.02, 0.5, q.x)));
		s.relief = mix(vec3(0.0, 0.0, 1.0), s.relief, 0.3);
	} else if (art == OBERLICHT) { // Drahtglas zwischen Sprossen, von unten scheint der Himmel durch
		float breit = max(length(ux), length(uy));
		float sprosse = 1.0 - smoothstep(0.025, 0.03 + breit, min(abs(fract(UV.x + 0.5) - 0.5), abs(UV.y - 1.1)));
		if (n.y < 0.0) licht = mix(vec3(0.50, 0.55, 0.56), vec3(0.05), sprosse) * (0.75 + 0.35 * rauschen(UV * vec2(1.0, 2.3))) * stadtlicht.x;
		c = mix(vec3(0.045, 0.058, 0.060) * (0.8 + 0.7 * rauschen(UV * vec2(1.3, 2.9))), c * 0.6, sprosse);
		s.rau = mix(0.22, 0.6, sprosse);
		glanz = mix(GLASGLANZ, 0.35, sprosse);
	} else if (c.b > c.r * 2.0 && c.b > 0.06 && c.b < 0.12) {
		// Alte Scheiben sind nicht plan, darum schwankt die Spiegelung ein wenig
		c = GLAS;
		s.rau = 0.05;
		glanz = GLASGLANZ;
		s.relief = normalize(vec3(0.035 * (rauschen(d * 1.7) - 0.5), 0.035 * (rauschen(d * 1.5 + 7.0) - 0.5), 1.0));
	} else if (c.b > c.r * 2.0 && c.b > 0.5) {
		c = vec3(0.030, 0.055, 0.052);
		s.rau = 0.06;
		glanz = 0.5;
		n = wellen(welt.xz, TIME);
	} else if (c.r > c.g * 2.2 && n.y > 0.25 && n.y < 0.95) {
		s = stoff(d, BIBER, dx, dy);
		s.rau = 1.0; // die Rippen verschatten sich gegenseitig, sonst glänzte das Dach im Gegenlicht rosa
		glanz = 0.10;
		c = entfaerben(c, 0.42) * vec3(0.31, 0.30, 0.26) + 0.012; // auf Fotos sind Ziegel halb so hell wie eine weiße Wand
		c *= s.farbe * mix(0.72, 1.22, rauschen(d * vec2(3.1, 2.7))) * (0.80 + 0.34 * rauschen(welt.xz * 0.23));
	} else if (c.g > c.r * 1.25) {
		if (c.g > 0.35) { // Dächer aus Kupfer: dunkles Blech, auf dem die Patina in hellen Bahnen herunterläuft
			float bahn = 0.55 * rauschen(vec2(d.x * 2.3, d.y * 0.17)) + 0.45 * rauschen(vec2(d.x * 7.0 + 3.0, d.y * 0.45));
			c = entfaerben(c, 0.24) * vec3(0.64, 0.88, 1.0) * mix(0.09, 0.44, smoothstep(0.28, 0.74, bahn * 0.8 + 0.2 * rauschen(welt.xz * 0.5 + welt.y * 0.3)));
		} else c *= 0.70 + 0.50 * rauschen(vec2(d.x * 1.9, d.y * 0.22)); // Bronze
		metall = 0.35;
		s.rau = 0.55;
		s.relief = normalize(vec3(0.05 * (rauschen(d * 1.3) - 0.5), 0.05 * (rauschen(d * 1.1 + 5.0) - 0.5), 1.0));
	} else if (abs(n.y) < 0.3 && c.r > 0.33 && c.r > c.g * 1.42 && c.r < c.g * 2.2 && c.b > c.g * 0.4) {
		s = stoff(d, BACKSTEIN, dx, dy); // Dom. Die Schwelle bei Rot hält Holz heraus, die bei Blau Gold.
		c = c * vec3(0.80, 0.72, 0.66) * s.farbe * (0.84 + 0.28 * rauschen(d * vec2(0.35, 0.60)));
	} else if (c.r > 0.45 && c.b < 0.034) { // vergoldet, das gemalte Feld hinter dem Adler ist heller
		metall = 1.0;
		s.rau = 0.42;
	} else if (c.r > c.g * 1.5 && c.g > c.b * 1.15 && c.r < 0.16) { // Türen und Läden
		s = stoff(d, HOLZ, dx, dy);
		c *= mix(vec3(1.0), s.farbe, 0.7);
		s.rau = 0.62;
	} else {
		if (n.y > 0.95) { // Dächer aus Blech und Bahnen, Deckplatten, Hallenböden: Dort bleibt der Staub liegen
			s = stoff(d, BETON, dx, dy);
			c *= 0.72 * (0.80 + 0.35 * rauschen(d * 0.23));
		} else if (dunkelster > 0.85) s = stoff(d, PUTZ, dx, dy);
		else s = stoff(d, STEIN, dx, dy);
		c = entfaerben(c, 0.12) * 0.80 * mix(vec3(1.0), s.farbe, dunkelster > 0.85 ? 0.7 : 1.0);
		c *= 0.86 + 0.20 * rauschen(d * vec2(0.33, 0.21));
		c *= 1.0 - 0.20 * smoothstep(0.50, 0.95, rauschen(vec2(d.x * 1.3, d.y * 0.10))); // Regenfahnen
	}
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(kippen(s.relief, 1.0, n, quer, berg), 0.0)).xyz);
	METALLIC = metall;
	ROUGHNESS = s.rau;
	SPECULAR = glanz;
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
	AO = s.ao;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = licht;
}
