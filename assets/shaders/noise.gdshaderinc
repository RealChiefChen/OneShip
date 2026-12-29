// Smooth random values for the other shaders. Use it with:
//   #include "res://assets/shaders/noise.gdshaderinc"

// A random number from 0 to 1 for each whole-numbered point.
float hash(vec3 point) {
	uvec3 q = uvec3(ivec3(floor(point))) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(n >> 8u) / 16777215.0;
}

// The same, blended between points so that it changes gradually.
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = clamp(p - i, 0.0, 1.0);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}
