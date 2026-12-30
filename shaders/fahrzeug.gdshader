// Autos, Straßenbahn und ihre Innenräume. Was eine Fläche ist, sagt die Nummer im Alphakanal ihrer Ecken, die Liste steht oben
// in werkzeuge/blech.py. Auch Rückseiten sind zu sehen: Durch die Scheiben schaut man von innen auf Dach und Türen.
shader_type spatial;
render_mode cull_disabled;
#include "material.gdshaderinc"
#include "spiegel.gdshaderinc"
#include "tuer.gdshaderinc"
global uniform vec4 stadtlicht; // Tageslicht (Nachmittag = 1), Lampen (Nacht = 1), siehe daylight.gd
uniform vec3 lack : source_color = vec3(1.0);
uniform float metallic = 0.0; // 1 = Metalliclack, schräg gesehen dunkler
uniform vec3 innenseite = vec3(0.030, 0.030, 0.032); // Türverkleidung, in der Bahn die Wände
uniform float raumlicht = 0.0;  // Licht der Lampen im Wagen
uniform bool innenraum = false; // das ganze Netz steht drinnen
// Blinker links, Blinker rechts, Bremslicht (0 bis 1, dazu 2, wenn das Tagfahrlicht brennt) und der Versatz im Blinktakt, negativ bei
// Wagen, deren Blinker hinter dunkelrotem Glas sitzt
instance uniform vec4 leuchten : instance_index(0) = vec4(0.0);
varying vec3 ort; // im Modell, bei geschlossenen Türen
varying vec3 hin; // Normale im Modell, ebenso
varying flat int art;
varying flat float spiegel; // -1, wo Godots Physik ein Rad gespiegelt aufstellt. Dort sind Vorder- und Rückseite vertauscht.

const int LACK = 0x01, FUGE = 0x02, GUMMI = 0x03, RAHMEN = 0x04, PLASTIK = 0x05, CHROM = 0x06, FELGE = 0x07, FELGENTIEFE = 0x08;
const int BREMSE = 0x09, REFLEKTOR = 0x0A, LICHT = 0x0B, BLINKER = 0x0C, ROT = 0x0D, DUNKELROT = 0x0E, SCHILD = 0x0F, EURO = 0x10;
const int STOFF = 0x11, LEDERSITZ = 0x12, INNEN = 0x13, CREME = 0x15, REIFEN = 0x16, GRILL = 0x17, KUNSTSTOFF = 0x18, KLARGLAS = 0x19;
const int VERKLEIDUNG = 0x1A, LEUCHTE = 0x1B;

void vertex() {
	ort = VERTEX;
	hin = NORMAL;
	art = int(COLOR.a * 255.0 + 0.5);
	spiegel = sign(determinant(mat3(MODEL_MATRIX)));
	mat4 lage = tuerlage(VERTEX, UV2);
	VERTEX = (lage * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(lage) * NORMAL;
}

void fragment() {
	bool vorn = FRONT_FACING == (spiegel > 0.0);
	NORMAL *= spiegel;
	vec3 c = srgb(COLOR.rgb), h = abs(hin);
	float metall = 0.0, glatt = 0.5, glanz = 0.5, klar = 0.0, kraft = 0.0, ao = 1.0;
	// Ebene Koordinaten von der Seite, auf die die Fläche schaut, und ihre beiden Richtungen
	vec3 t = h.x > max(h.y, h.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), b = h.y > max(h.x, h.z) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec2 q = vec2(dot(ort, t), dot(ort, b));
	vec2 qx = dFdx(q), qy = dFdy(q);
	float punkt = max(length(dFdx(ort)), length(dFdy(ort))); // so viele Meter deckt ein Bildpunkt
	float fein = 1.0 - smoothstep(0.002, 0.007, punkt);      // Muster von einem Zentimeter verschwinden, bevor sie flimmern
	vec3 relief = vec3(0.0, 0.0, 1.0);
	if (!vorn && art < STOFF) {
		c = hin.y > 0.5 ? vec3(0.20, 0.195, 0.185) : innenseite; // oben der Dachhimmel
		glatt = 0.85;
		ao = 0.30;
	} else if (art == LACK || art == FUGE || art == CREME) {
		c *= lack;
		c *= mix(0.42, 0.80, dot(c, vec3(0.3, 0.6, 0.1))) * mix(1.0, mix(0.50, 1.20, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.4)), metallic);
		glatt = 0.09;
		glanz = 0.55;
		if (art == FUGE) {
			c *= mix(0.05, 0.55, smoothstep(0.004, 0.030, punkt));
			glatt = 0.6;
		}
		float staub = smoothstep(0.60, 0.15, ort.y) * (0.55 + 0.45 * rauschen(q * vec2(4.0, 7.0))) * 0.42; // Schmutz von der Straße
		c = mix(c, vec3(0.072, 0.064, 0.054), staub);
		glatt = mix(glatt, 0.60, staub * 1.5);
	} else if (art == CHROM) { c = vec3(0.62, 0.63, 0.64); metall = 1.0; glatt = 0.12; }
	else if (art == FELGE) { c = vec3(0.46, 0.47, 0.48); metall = 1.0; glatt = 0.30; }
	else if (art == BREMSE) { c = vec3(0.30, 0.29, 0.28); metall = 1.0; glatt = 0.40; }
	else if (art == RAHMEN) { c = vec3(0.010); glatt = 0.16; }
	else if (art == FELGENTIEFE) { c = vec3(0.012); glatt = 0.8; }
	else if (art == GUMMI) { c = vec3(0.014); glatt = 0.85; }
	else if (art == REIFEN) {
		float r = length(ort.yz), w = atan(ort.y, ort.z) * r;
		c = vec3(0.020, 0.019, 0.018);
		glatt = 0.82;
		if (h.x < 0.6) { // Lauffläche: vier Rillen rundum, dazwischen schräge Einschnitte
			float rille = abs(fract(ort.x / 0.042 + 0.5) - 0.5) * 0.042, schnitt = abs(fract((w + abs(ort.x) * 0.6) / 0.030) - 0.5) * 0.030;
			c *= mix(1.0, 0.30 + 0.70 * smoothstep(0.002, 0.005, min(rille, schnitt + 0.001)), fein);
			c += vec3(0.020, 0.018, 0.015) * rauschen(vec2(w * 6.0, ort.x * 9.0)); // Straßenstaub
		} else c *= 1.0 + 0.8 * fein * step(0.93, fract(r / 0.017));
	} else if (art == GRILL) {
		vec2 g = q / vec2(0.034, 0.018);
		g.x += 0.5 * floor(mod(g.y, 2.0));
		vec2 f = (0.5 - abs(fract(g) - 0.5)) * vec2(0.034, 0.018); // Abstand zum nächsten Steg
		float steg = mix(0.35, 1.0 - smoothstep(0.0022, 0.0022 + punkt + 0.0008, min(f.x, f.y)), fein);
		c = mix(vec3(0.002), vec3(0.022), steg);
		glatt = 0.5;
	} else if (art == REFLEKTOR) { // Gehäuse eines Scheinwerfers, senkrecht gerippt
		c = vec3(0.42, 0.43, 0.45);
		metall = 1.0;
		glatt = 0.24;
		relief.x = 0.5 * sin(q.x * 520.0) * fein;
		relief = normalize(relief);
		kraft = 1.0;
	} else if (art == LICHT) { c = vec3(0.09, 0.095, 0.10); glatt = 0.03; glanz = GLASGLANZ; }
	else if (art == BLINKER || art == ROT || art == DUNKELROT || art == KLARGLAS) { // geriffelt, außen glatt
		c *= art == KLARGLAS ? vec3(0.17) : art == BLINKER ? vec3(0.20, 0.15, 0.10) : vec3(0.20, 0.10, 0.10);
		vec2 zelle = fract(q / vec2(0.022, 0.007)) - 0.5;
		relief = normalize(vec3(zelle * vec2(0.35, 0.7) * fein, 1.0));
		c *= mix(1.0, 0.80 + 0.8 * (0.5 - max(abs(zelle.x), abs(zelle.y))), fein);
		kraft = 1.0;
		glatt = 0.28;
		klar = 1.0;
	} else if (art == SCHILD || art == EURO) { c *= 0.80; glatt = 0.45; }
	else if (art == STOFF || art == LEDERSITZ || art == INNEN || art == PLASTIK) {
		bool gewebt = art == STOFF;
		Stoff s = stoff(q, gewebt ? GEWEBE : LEDER, qx, qy);
		if (art == PLASTIK) c = vec3(0.026, 0.027, 0.028);
		else if (art == INNEN) c = vec3(0.034, 0.035, 0.038);
		else c *= 0.9 * s.farbe;
		relief = s.relief;
		kraft = art == LEDERSITZ || gewebt ? 0.8 : 0.45;
		glatt = gewebt ? 0.95 : art == LEDERSITZ ? 0.46 : 0.58;
		ao = art == PLASTIK ? 1.0 : 0.42; // unter dem Dach kommt nur wenig Licht vom Himmel an
	} else if (art == KUNSTSTOFF) { c *= 0.75; glatt = 0.42; }
	else if (art == VERKLEIDUNG) { c *= 0.75; glatt = 0.5; ao = 0.42; }
	else { c *= 0.80; glatt = 0.30; }
	if (kraft > 0.0) {
		mat3 m = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
		NORMAL = kippen(relief, kraft, NORMAL, normalize(m * t), normalize(m * b));
	}
	ALBEDO = c;
	METALLIC = metall;
	ROUGHNESS = glatt;
	SPECULAR = glanz;
	RADIANCE = spiegelbild(SCREEN_UV, CAMERA_POSITION_WORLD);
	CLEARCOAT = klar;
	CLEARCOAT_ROUGHNESS = 0.04;
	AO = innenraum ? min(ao, 0.45) : ao;
	AO_LIGHT_AFFECT = 0.0;
	if (innenraum || !vorn) EMISSION = art == LEUCHTE ? vec3(1.5, 1.48, 1.42) * (1.0 + stadtlicht.y) : c * raumlicht * (1.0 + 1.6 * stadtlicht.y);
	if (leuchten.x + leuchten.y + leuchten.z > 0.0 && vorn) {
		bool blinker = art == BLINKER || art == DUNKELROT && leuchten.w < 0.0;
		float an = float(art == ROT) * max(mod(leuchten.z, 2.0), 0.30 * stadtlicht.y * step(1.5, leuchten.z)) + float(art == LICHT) * step(1.5, leuchten.z) * (1.0 + 1.5 * stadtlicht.y)
			+ float(blinker) * (ort.x < 0.0 ? leuchten.x : leuchten.y) * step(fract(TIME * 1.5 + leuchten.w), 0.5);
		if (an > 0.0) { // hinter dem geriffelten Glas ist jede Zelle in der Mitte am hellsten
			vec2 zelle = abs(fract(q / vec2(0.022, 0.007)) - 0.5);
			ALBEDO *= 0.5;
			EMISSION = an * (art == LICHT ? vec3(3.0, 2.95, 2.8) : (blinker ? vec3(1.9, 0.80, 0.03) : vec3(1.7, 0.028, 0.012)) * mix(1.0, 1.5 - 1.6 * max(zelle.x, zelle.y), fein));
		}
	}
}
