// Drähte der Oberleitung: Bänder, die sich immer zur Kamera drehen. Dünner als ein Bildpunkt werden sie nie gezeichnet,
// dafür entsprechend blasser. So flimmern sie nicht.
// UV.x = -1 oder 1, Seite des Bandes. CUSTOM0 = Richtung des Drahts, halbe Dicke in Metern
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying float deckt;
varying float seite;

void vertex() {
	vec3 blick = VERTEX - CAMERA_POSITION_WORLD; // der Knoten steht im Ursprung
	float punkt = length(blick) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // halber Bildpunkt an dieser Stelle
	float halb = max(CUSTOM0.w, punkt * 1.1);
	deckt = CUSTOM0.w / halb;
	seite = UV.x;
	VERTEX += normalize(cross(CUSTOM0.xyz, blick)) * UV.x * halb;
}

void fragment() {
	ALBEDO = COLOR.rgb * 0.16;
	ALPHA = deckt * (1.0 - smoothstep(0.55, 1.0, abs(seite)) * 0.6);
}
