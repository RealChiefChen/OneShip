shader_type spatial;
// Asteroids. They turn by themselves here, which costs nothing, instead of having a
// script move every one of them in each frame.
render_mode diffuse_burley;

uniform vec3 color : source_color = vec3(0.50, 0.46, 0.43);

// The axis that a rock turns around, and by how many radians per second. TIME starts
// over every hour, so an hour has to be a whole number of turns. See asteroid.gd.
instance uniform vec4 spin = vec4(0.0, 1.0, 0.0, 0.0);

vec3 turned(vec3 v, vec3 axis, float s, float c) {
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

void vertex() {
	float s = sin(TIME * spin.w);
	float c = cos(TIME * spin.w);
	VERTEX = turned(VERTEX, spin.xyz, s, c);
	NORMAL = turned(NORMAL, spin.xyz, s, c);
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
}
