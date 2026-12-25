// Zufall und weiches Rauschen für alle Shader.
// Gerechnet wird mit ganzen Zahlen. Mit der üblichen sin()-Formel zerfielen die Wolken in Rechtecke, vermutlich
// weil die Grafikkarte denselben Punkt in zwei Nachbarfeldern verschieden rundet.
float zufall(vec2 p) {
	uvec2 q = floatBitsToUint(p + 0.0) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	n = (n ^ (n >> 13u)) * 3266489917u;
	return float((n ^ (n >> 16u)) >> 8u) / 16777216.0;
}

float rauschen(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(zufall(i), zufall(i + vec2(1.0, 0.0)), f.x), mix(zufall(i + vec2(0.0, 1.0)), zufall(i + vec2(1.0, 1.0)), f.x), f.y);
}
