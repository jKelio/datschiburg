// Himmel aus einem Foto (assets/material/himmel.hdr, nur die obere Hälfte). Es liefert auch das Umgebungslicht und die Spiegelungen,
// dafür ist die Sonne gedeckelt, denn ihr Licht kommt vom DirectionalLight3D. Unten liegt für beides der mittlere Boden einer Straße.
shader_type sky;
uniform sampler2D panorama : filter_linear, repeat_enable, hint_default_black;
uniform float drehung = 0.0;
uniform vec3 dunst = vec3(0.5); // Farbe am Horizont, dieselbe wie die des Nebels: So geht der Rand der Karte in den Himmel über

void sky() {
	vec3 c = texture(panorama, vec2(SKY_COORDS.x + drehung, clamp(SKY_COORDS.y * 2.0, 0.0005, 0.9995))).rgb;
	c = mix(c, dunst, 1.0 - smoothstep(-0.01, 0.10, EYEDIR.y));
	COLOR = min(c, vec3(AT_CUBEMAP_PASS ? 6.0 : 60.0));
	if (AT_CUBEMAP_PASS) COLOR = mix(COLOR, vec3(0.30, 0.28, 0.25), smoothstep(0.02, -0.10, EYEDIR.y));
}
