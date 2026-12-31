shader_type spatial;
// The glass of the tank in the space bar, and the liquid in it. See tools/build_bar.py.
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

varying vec3 place;
varying vec3 across;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 normal = normalize(across);
	vec3 look = normalize(place - CAMERA_POSITION_WORLD);
	float side = abs(dot(normal, look));
	float rim = pow(1.0 - side, 2.5);
	vec3 color = vec3(0.10, 0.85, 0.30) * (0.35 + 0.65 * rim);
	float cover = 0.30 + 0.60 * rim;
	for (int i = 0; i < 3; i++) {  // bubbles, some of them farther away
		float layer = float(i);
		vec2 at = vec2(UV2.x * (9.0 + 5.0 * layer) + layer * 3.3, UV2.y * (3.0 + 2.0 * layer) - TIME * (0.45 + 0.17 * layer));
		vec2 cell = floor(at);
		vec2 off = fract(at) - vec2(0.3 + 0.4 * hash(cell), 0.5);
		float size = 0.05 + 0.10 * hash(cell + 7.0);
		float bubble = smoothstep(0.030, 0.0, abs(length(off * vec2(1.2, 1.0)) - size)) * step(0.74, hash(cell + 3.0)) * (1.0 - 0.25 * layer);
		color += vec3(0.45, 1.0, 0.65) * bubble;
		cover = max(cover, bubble * 0.8);
	}
	vec3 seen = reflections(place, reflect(look, normal), 0.03, 32) * mix(0.03, 0.7, rim);
	ALBEDO = to_albedo(as_seen(color * 0.55 + seen));
	ALPHA = clamp(cover + max(seen.r, max(seen.g, seen.b)), 0.0, 1.0);
}
