shader_type spatial;
// The charged particles that fly around in an ion storm. They wrap around the camera forever,
// like space dust, but they glow, flicker and whirl around on the wind of the storm.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform float box_size = 180.0;
// How far the wind has carried them, and how far the middle of the scene is from the middle of
// the world, less whole boxes. Set by storm_particles.gd.
uniform vec3 origin = vec3(0.0);
// How far one of them gets while it leaves its trail, as seen from the ship.
uniform vec3 streak = vec3(0.0);
// How much of the storm there is, from 0 to 1.
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cold : source_color = vec3(0.40, 0.80, 1.0);
uniform vec3 warm : source_color = vec3(0.66, 0.42, 1.0);

varying float light;
varying float kind;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	kind = hash(seed * 16.0);
	float other = hash(seed.zxy * 16.0 + 5.0);
	vec3 at = mod(seed - origin - CAMERA_POSITION_WORLD, box_size) - box_size * 0.5;
	at += 3.5 * sin(vec3(1.7, 1.3, 1.1) * TIME * (0.6 + other) + seed.yzx);
	float away = length(at);
	// Large ones are rare. None of them is ever thinner than about a pixel.
	float size = max(0.08 + 0.34 * kind * kind * kind, away * 0.0019);
	vec3 along = streak + normalize(streak + vec3(0.0001, 0.0002, 0.0001)) * size * 2.0;
	vec3 side = normalize(cross(along, at)) * size;
	VERTEX = CAMERA_POSITION_WORLD + at + along * (UV.y - 0.5) + side * (UV.x - 0.5) * 2.0;
	// Each of them flares up now and then and glows for a while.
	float beat = fract(TIME * (0.25 + 0.9 * other) + kind * 7.0);
	light = 0.60 + 3.2 * exp(-beat * 6.0);
	light *= smoothstep(box_size * 0.5, box_size * 0.30, away) * smoothstep(3.0, 9.0, away);
	// The first ones turn up as soon as the storm begins, and the last ones when it is all around.
	light *= clamp((strength - other * 0.8) * 5.0, 0.0, 1.0) * fog_clear(away);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float ends = sin(UV.y * PI);
	vec3 tint = mix(from_picker(cold), from_picker(warm), step(0.45, fract(kind * 13.0)));
	float core = across * across * ends;
	ALBEDO = to_albedo((tint * core + vec3(0.9, 0.95, 1.0) * core * core * 0.6) * light);
}
