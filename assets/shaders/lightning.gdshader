shader_type spatial;
// The lightning around the reactor's orb: white-hot threads inside a wider glow.
//
// The mesh is the same all the time. It has a ribbon for every bolt that there can be, and
// each of its corners only knows which one it belongs to and where on it. The rest is
// worked out here from what lightning.gd says about each bolt.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://assets/shaders/color.gdshaderinc"

// The same as in lightning.gd.
const int MAX_BOLTS = 26;
const float STEPS = 13.0;
const float ORB = 1.36;

uniform vec3 cool : source_color = vec3(0.42, 0.72, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.52, 0.24);
uniform float heat : hint_range(0.0, 1.0) = 0.0;

uniform vec4 starts[MAX_BOLTS];  // where a bolt begins, and how wide it is
uniform vec4 ends[MAX_BOLTS];    // where it ends, and how bright it is
// 1 if it crawls over the orb, how high it arches then, and a number that decides its shape.
uniform vec4 shapes[MAX_BOLTS];

varying flat float light;

vec3 some_direction(float number) {
	vec2 dice = fract(sin(number * vec2(12.9898, 78.233)) * vec2(43758.5453, 22578.1459));
	float height = dice.x * 2.0 - 1.0;
	return vec3(vec2(cos(dice.y * TAU), sin(dice.y * TAU)) * sqrt(1.0 - height * height), height);
}

// Where a bolt is after this many steps.
vec3 point_on(int bolt, float number) {
	vec3 from = starts[bolt].xyz;
	vec3 to = ends[bolt].xyz;
	float along = number / STEPS;
	// It drifts off a little with every step and is pinned at both ends.
	vec3 drift = vec3(0.0);
	for (float i = max(number - 6.0, 0.0); i <= number; i += 1.0) {
		drift = drift * 0.55 + some_direction(shapes[bolt].z + i);
	}
	drift *= distance(from, to) * 0.075 * sin(PI * along);
	if (shapes[bolt].x < 0.5) {
		return mix(from, to, along) + drift;
	}
	// Follow the curve of the orb, arching a little above it.
	vec3 a = normalize(from);
	vec3 b = normalize(to);
	float angle = max(acos(clamp(dot(a, b), -1.0, 1.0)), 0.001);
	vec3 direction = (a * sin(angle * (1.0 - along)) + b * sin(angle * along)) / sin(angle);
	return direction * (ORB + shapes[bolt].y * sin(PI * along)) + drift * 0.8;
}

void vertex() {
	int bolt = int(VERTEX.x + 0.5);
	float number = VERTEX.y;
	float width = starts[bolt].w;
	light = ends[bolt].w;
	if (width <= 0.0) {
		VERTEX = vec3(0.0, 0.0, -1.0);  // there is no such bolt now
	} else {
		// The ribbon faces the camera.
		VERTEX = (MODELVIEW_MATRIX * vec4(point_on(bolt, number), 1.0)).xyz;
		float other = number < STEPS ? number + 1.0 : number - 1.0;
		vec3 way = (MODELVIEW_MATRIX * vec4(point_on(bolt, other), 1.0)).xyz - VERTEX;
		vec3 side = normalize(cross(number < STEPS ? way : -way, -VERTEX));
		VERTEX += side * (UV.x * 2.0 - 1.0) * width * (1.0 - 0.45 * number / STEPS);
	}
	COLOR.r = number < STEPS ? 1.0 : 0.35;
}

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	float thread = smoothstep(0.20, 0.04, off);
	float glow = pow(max(1.0 - off, 0.0), 2.6);
	vec3 tint = mix(from_picker(cool), from_picker(hot), heat);
	ALBEDO = to_albedo((tint * glow * 0.95 + vec3(1.0, 0.98, 0.95) * thread * 2.2) * COLOR.r * light);
}
