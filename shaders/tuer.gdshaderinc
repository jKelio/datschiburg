// Türen, die im Spiel aufgehen (Car.open_door). autos.py gibt ihren Ecken in UV2 das Scharnier mit: x = Abstand von der Wagenmitte zur Seite,
// y = Stelle längs (z). Alles andere hat dort null. Welche Seite es ist, sagt VERTEX.x. Die beiden Auto-Shader liegen auf
// demselben Netz, darum hat der Winkel eine feste Nummer.
instance uniform vec2 tueren : instance_index(1) = vec2(0.0); // rechts und links, Bogenmaß, 0 = zu

// Bringt eine Ecke an ihren Platz bei offener Tür, zu ist es die Einheitsmatrix
mat4 tuerlage(vec3 ecke, vec2 scharnier) {
	float w = scharnier.x < 0.5 ? 0.0 : ecke.x > 0.0 ? tueren.x : -tueren.y;
	mat3 dreh = mat3(vec3(cos(w), 0.0, -sin(w)), vec3(0.0, 1.0, 0.0), vec3(sin(w), 0.0, cos(w)));
	vec3 an = vec3(sign(ecke.x) * scharnier.x, 0.0, scharnier.y);
	return mat4(vec4(dreh[0], 0.0), vec4(dreh[1], 0.0), vec4(dreh[2], 0.0), vec4(an - dreh * an, 1.0));
}
