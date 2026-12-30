// Spiegelbild der Stadt aus strahlen.glsl, für RADIANCE. Alpha 0 heißt: Dort spiegelt sich der Himmel, den zeichnet Godot selbst.
global uniform sampler2D spiegelwelt : filter_linear, repeat_disable;
global uniform vec4 spiegelauge; // Kamera, für die das Bild gilt. w = 1, wenn die Grafikkarte Strahlen verfolgen kann

bool spiegelt(vec3 kamera) { return spiegelauge.w > 0.5 && distance(kamera, spiegelauge.xyz) < 0.01; }
vec4 spiegelbild(vec2 uv, vec3 kamera) { return spiegelt(kamera) ? textureLod(spiegelwelt, uv, 0.0) : vec4(0.0); }
