shader_type spatial;
// The charged particles in an ion storm, white and pink ones. They wrap around the camera forever, like space dust, but
// no wind carries them anywhere. Each of them circles in a small whirl around nothing, together with its neighbors, and
// trembles all the time like an insect that cannot make up its mind. And now and then it has gathered so much charge
// that it leaps to another place, and leaves a spark behind that looks like tiny lightning.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform float box_size = 180.0;
// How far the middle of the scene is from the middle of the world, less whole boxes. Set by
// storm_particles.gd.
uniform vec3 origin = vec3(0.0);
// How much of the storm there is, from 0 to 1.
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 white : source_color = vec3(1.0, 0.97, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.30, 0.68);
// The share of them that is pink.
uniform float pink_ones : hint_range(0.0, 1.0) = 0.55;

// There is one whirl in every cube of this size, in meters. The box is a whole number of them. Each has an axis of its
// own, so all in all they go nowhere.
const float WHIRL = 30.0;
// Particles are farther away from the middle of their whirl than the first and closer than the second number.
const vec2 ORBIT = vec2(1.5, 20.0);
// How many times in a second a particle trembles, and how far, in meters.
const float TREMBLES = 15.0;
const float TREMBLE = 0.55;
// Seconds from one leap to the next, how long a leap takes, and how far it goes at most in each direction, in meters.
const vec2 WAITS = vec2(0.9, 3.4);
const float LEAP = 0.11;
const float FAR = 5.5;
// For how many seconds one can see where a particle has just been.
const float TRAIL = 0.055;

varying float light;
varying flat float is_pink;
// How much of a spark it is right now, from 0 to 1, and a number that makes the outline of that.
varying flat float spark;
varying flat float number;

vec3 scatter(vec3 seed) {
	return vec3(hash(seed), hash(seed + 31.0), hash(seed + 67.0)) * 2.0 - 1.0;
}

vec3 turned(vec3 v, vec3 axis, float angle) {
	return v * cos(angle) + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - cos(angle));
}

// Where a particle is at a time, as seen from the middle of its whirl.
vec3 path(vec3 seed, vec3 whirl, float one, float two, float time) {
	// It circles around an axis that tips over slowly, faster the closer it is.
	vec3 axis = normalize(scatter(whirl) + 0.6 * sin(vec3(0.31, 0.23, 0.27) * time + whirl) + vec3(0.001));
	vec3 start = normalize(scatter(seed * 16.0 + 3.0) + vec3(0.0013, 0.0007, 0.0021));
	float wide = mix(ORBIT.x, ORBIT.y, two);
	// The pace must never change, or it would get faster and faster the longer the game runs.
	float pace = (hash(whirl + 9.0) < 0.5 ? -1.0 : 1.0) * 30.0 / (wide + 3.0);
	wide *= 1.0 + 0.30 * sin(time * (0.7 + two) + one * 40.0);
	vec3 at = turned(start, axis, pace * time) * wide;
	// It trembles.
	float beat = time * TREMBLES * (0.7 + 0.6 * one) + two * 50.0;
	float share = fract(beat);
	at += mix(scatter(vec3(floor(beat), seed.xy * 8.0)), scatter(vec3(floor(beat) + 1.0, seed.xy * 8.0)), share * share * (3.0 - 2.0 * share)) * TREMBLE;
	// It leaps.
	float wait = mix(WAITS.x, WAITS.y, two);
	float turn = time / wait + one * 17.0;
	return at + mix(scatter(vec3(floor(turn), seed.yz * 8.0)), scatter(vec3(floor(turn) + 1.0, seed.yz * 8.0)), smoothstep(0.0, LEAP / wait, fract(turn))) * FAR;
}

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float one = hash(seed * 16.0);
	float two = hash(seed.zxy * 16.0 + 5.0);
	is_pink = step(hash(seed.yzx * 16.0 + 11.0), pink_ones);
	vec3 whirl = floor(seed / WHIRL);
	vec3 middle = (whirl + 0.5 + scatter(whirl + 17.0) * 0.35) * WHIRL;
	vec3 now = path(seed, whirl, one, two, TIME);
	vec3 at = mod(middle + now - origin - CAMERA_POSITION_WORLD, box_size) - box_size * 0.5;
	float away = length(at);

	float wait = mix(WAITS.x, WAITS.y, two);
	float turn = TIME / wait + one * 17.0;
	float since = fract(turn) * wait;  // the last leap, in seconds
	spark = smoothstep(0.0, 0.02, since) * (1.0 - smoothstep(LEAP, LEAP + TRAIL, since));
	number = floor(turn) + one * 100.0;

	// Large ones are rare. None of them is ever thinner than about a pixel. Its trail follows its own way, no matter how
	// fast the ship is.
	float size = max(0.10 + 0.36 * one * one * one, away * 0.0021);
	vec3 trail = now - path(seed, whirl, one, two, TIME - TRAIL);
	vec3 along = trail + normalize(trail + vec3(0.0001, 0.0002, 0.0001)) * size * 2.0;
	vec3 side = normalize(cross(along, at)) * size * mix(1.0, 3.5, spark);
	VERTEX = CAMERA_POSITION_WORLD + at + along * (UV.y - 0.5) + side * (UV.x - 0.5) * 2.0;

	// It flickers all the time, and it is the brightest when it leaps.
	float buzz = 0.45 + 0.55 * hash(vec3(floor(TIME * 27.0 + one * 90.0), seed.xy * 8.0));
	float glow = 0.85 + 2.2 * exp(-since * 5.0) + 2.6 * spark;
	light = glow * buzz;
	light *= smoothstep(box_size * 0.5, box_size * 0.30, away) * smoothstep(3.0, 9.0, away);
	// The first ones turn up as soon as the storm begins, and the last ones when it is all around.
	light *= clamp((strength - two * 0.8) * 5.0, 0.0, 1.0) * fog_clear(away);
}

void fragment() {
	float ends = sin(UV.y * PI);
	// A spark is a thread that jumps from side to side.
	float jag = (noise(vec3(UV.y * 7.0, number, 0.5)) - 0.5) * 1.1 + (noise(vec3(UV.y * 17.0, number, 7.5)) - 0.5) * 0.5;
	float off = abs(UV.x - 0.5 - jag * ends * spark * 0.45) * 2.0;
	float across = max(1.0 - off * mix(1.0, 1.6, spark), 0.0);
	float halo = across * across * ends;
	float core = pow(across, mix(3.0, 9.0, spark)) * ends;
	vec3 tint = mix(from_picker(white), from_picker(pink), is_pink);
	ALBEDO = to_albedo((tint * halo + vec3(1.0, 0.95, 1.0) * core * 0.75) * light);
}
