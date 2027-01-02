shader_type spatial;
// An ion storm on the maps of Comms: a cloud that is full of bumps, with waves that roll over them. The mesh is a ball
// with a radius of one, and this moves its corners to where the surface is. See ui/space_map/map_storm.gd.
//
// On the ion map, whatever reaches out of the map is cut off, and what is behind the disc shimmers through it.
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_back, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/storm_shape.gdshaderinc"

uniform vec3 dark : source_color = vec3(0.150, 0.095, 0.330);
uniform vec3 tint : source_color = vec3(0.74, 0.68, 1.0);
uniform vec3 crest : source_color = vec3(1.0, 0.72, 0.90);
// What makes its shape, and the time of the mission.
uniform vec3 look = vec3(0.0);
uniform float clock = 0.0;
// How much of it there is to see, from 0 to 1.
uniform float solid : hint_range(0.0, 1.0) = 1.0;
// How high the disc is that it reaches through. Far below the map there is none. And how far the map reaches.
uniform float disc = -100.0;
uniform float ends_at = 1.0;

// The light comes from here.
const vec3 LAMP = vec3(-0.44, 0.78, 0.44);

varying vec3 way;
varying vec3 place;
varying flat vec3 eye;

void vertex() {
	way = normalize(VERTEX);
	VERTEX = way * storm_surface(way, look, clock);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// The point of the surface in a direction.
vec3 point_at(vec3 dir) {
	return dir * storm_surface(dir, look, clock);
}

void fragment() {
	float away = length(place) / ends_at;
	if (away > 1.0) {
		discard;
	}
	vec3 dir = normalize(way);
	vec3 spot = point_at(dir);
	vec3 to_eye = normalize(eye - spot);
	// Nothing in here has a depth, so it has to find out by itself whether another bump is in front of this.
	for (int i = 0; i < 9; i++) {
		vec3 before = spot + to_eye * (0.07 + 0.07 * float(i));
		float high = length(before);
		if (high < storm_surface(before / high, look, clock) - 0.030) {
			discard;
		}
	}

	vec3 side = normalize(cross(dir, abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 other = cross(side, dir);
	vec3 normal = normalize(cross(point_at(normalize(dir + other * 0.02)) - spot, point_at(normalize(dir + side * 0.02)) - spot));
	normal *= sign(dot(normal, dir));
	float facing = clamp(dot(normal, to_eye), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	float lit = smoothstep(-0.45, 1.0, dot(normalize(mat3(MODEL_MATRIX) * normal), LAMP));

	// Thin veils of cloud drift over it, and it is darker down between the bumps.
	vec3 drift = dir * 5.0 + vec3(0.0, clock * 0.05, clock * 0.035);
	float veil = 0.6 * noise(drift) + 0.4 * noise(drift * 2.7 + 5.0);
	float high = smoothstep(0.84, 1.16, storm_bumps(dir, look));
	float shade = lit * mix(0.55, 1.0, high) * mix(0.78, 1.12, veil);
	vec3 color = mix(from_picker(dark), from_picker(tint), clamp(shade, 0.0, 1.0));
	// The waves have bright crests.
	float wave = storm_waves(dir, look, clock) / 0.066;
	color = mix(color, from_picker(crest), smoothstep(0.22, 0.85, wave) * (0.30 + 0.55 * lit));
	color += from_picker(tint) * rim * 0.55;
	// Every now and then there is lightning somewhere in it.
	float flicker = hash(vec3(floor(clock * 9.0), 1.0, look.x));
	vec3 where = normalize(vec3(hash(vec3(floor(clock * 1.7), 2.0, look.y)), hash(vec3(floor(clock * 1.7), 3.0, look.y)), hash(vec3(floor(clock * 1.7), 4.0, look.y))) - 0.5);
	color += vec3(0.85, 0.80, 1.0) * step(0.62, flicker) * pow(max(dot(dir, where), 0.0), 14.0) * 0.8;
	// Where the map cuts it off.
	float cut = smoothstep(0.985, 1.0, away) * 0.6;
	ALBEDO = to_albedo(min(color + from_picker(tint) * cut, vec3(1.0)));

	// Does the line of sight go through the disc before it gets here?
	vec3 camera = CAMERA_POSITION_WORLD;
	float share = (camera.y - disc) / (camera.y - place.y);
	bool is_behind = share > 0.0 && share < 1.0 && length(mix(camera, place, share)) < 1.0;
	ALPHA = clamp(mix(0.80, 1.0, max(rim, lit)) * solid, 0.0, 1.0) * (is_behind ? 0.42 : 1.0);
}
