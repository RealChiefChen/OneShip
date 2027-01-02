shader_type spatial;
// Asteroids. They turn by themselves here, which costs nothing, instead of having a
// script move every one of them in each frame.
//
// How one of them turns follows from its size. There can be thousands of asteroids, and not
// every version of Godot has room for so many values that are different for each of them.
// Large ones are left alone, because ships run into them exactly where they are.
//
// The smallest ones in a cluster are only there when they are close. So that nobody can see them turn
// up, they begin with nothing and grow on the way. See world/asteroid_cluster.gd.
render_mode diffuse_burley;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.50, 0.46, 0.43);
// Asteroids have their full size when they are closer than the first number, and none beyond the second
// one, in meters. At zero they always have their full size.
uniform vec2 grows = vec2(0.0);

// Sizes come in steps of one divided by this, in meters. The same as in asteroid.gd.
const float STEPS = 64.0;
// Nothing larger than this turns here. Also the same as in asteroid.gd.
const float EXACT_RADIUS = 25.0;

vec3 turned(vec3 v, vec3 axis, float s, float c) {
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

void vertex() {
	float radius = length(MODEL_MATRIX[0].xyz);
	float number = floor(radius * STEPS);
	// Any axis, and up to a third of a radian per second. Large ones are slower.
	float height = hash(vec3(number, 1.0, 0.0)) * 2.0 - 1.0;
	float around = hash(vec3(number, 2.0, 0.0)) * TAU;
	vec3 axis = vec3(vec2(cos(around), sin(around)) * sqrt(1.0 - height * height), height);
	float speed = mix(0.02, 0.35, hash(vec3(number, 3.0, 0.0))) * 10.0 / max(radius, 6.0);
	// TIME starts over every hour, so an hour has to be a whole number of turns.
	float angle = TIME * max(round(speed * 3600.0 / TAU), 1.0) * TAU / 3600.0;
	if (radius <= EXACT_RADIUS) {
		float s = sin(angle);
		float c = cos(angle);
		VERTEX = turned(VERTEX, axis, s, c);
		NORMAL = turned(NORMAL, axis, s, c);
	}
	if (grows.y > 0.0) {
		VERTEX *= 1.0 - smoothstep(grows.x, grows.y, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	}
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
}
