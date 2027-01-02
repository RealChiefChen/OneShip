// The fog around the ship, drawn over the finished 3D picture.
//
// Everything within FOG_START is left alone. Beyond it things get blurry and fade away little
// by little, and past FOG_END only the fog itself is left: no asteroids, no gate, not even
// stars. The distances are in fog.gdshaderinc.
//
// There are two versions of this, see space_fog.gdshader and space_fog_simple.gdshader.
// To use it, put world/space_fog.tscn inside a camera.
//
// With FIND_THINGS defined, this also works out where something may be in the fog.

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 near_color : source_color = vec3(0.27, 0.36, 0.60);
uniform vec3 far_color : source_color = vec3(0.16, 0.44, 0.50);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 offset = vec3(0.0);
// Lightning somewhere in the clouds of an ion storm: which way it is, and how bright.
uniform vec3 flash_direction = vec3(0.0, 1.0, 0.0);
uniform float flash : hint_range(0.0, 2.0) = 0.0;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 clouds;
// The way from the camera through this point of the picture is (ray, -1).
varying vec2 ray;

#ifdef FIND_THINGS
// Radius of the blur at its largest, as a share of the picture's height.
uniform float blur_size : hint_range(0.0, 0.1) = 0.034;
// Where there are solid things: the middle of a ball around each of them, and its radius.
// world/space_fog.gd takes care of this.
uniform vec4 things[256];
// How many there are. Below zero nobody has counted them, so they can be anywhere.
uniform int thing_count = -1;

// Above zero where there may be something in the fog.
varying float occupied;

// The mesh in world/space_fog.tscn is a grid of this many cells.
const vec2 CELLS = vec2(96.0, 54.0);

// Whether something in the fog is so close to a point of the grid that its blur reaches a
// pixel around this point. The slope is below zero where a renderer draws upside down.
bool is_occupied(vec3 camera, vec3 dir, vec2 slope) {
	float reach = 2.0 * blur_size * abs(slope.y) + length(slope / CELLS);
	float reach_cos = cos(reach);
	float reach_sin = sin(reach);
	for (int i = 0; i < thing_count; i++) {
		vec3 way = things[i].xyz - camera;
		float away = length(way);
		float size = things[i].w;
		if (away < size) {
			return true;  // the camera is in the middle of it, so it is all around
		}
		if (away + size > FOG_START && away - size < FOG_END) {
			// Is the angle to its middle smaller than how big it looks, plus the reach?
			float size_sin = min(size / away, 1.0);
			float size_cos = sqrt(1.0 - size_sin * size_sin);
			if (dot(dir, way) > away * (size_cos * reach_cos - size_sin * reach_sin)) {
				return true;
			}
		}
	}
	return thing_count < 0;
}
#endif

// Slow, soft clouds. They depend only on the direction, so distant things fade
// into exactly the same color as the empty fog behind them.
vec3 fog_color(vec3 dir, float time) {
	vec3 drift = offset + vec3(time * 0.006, 0.0, time * 0.004);
	vec3 p = dir * 1.7 + drift;
	p += (vec3(noise(p + 3.1), noise(p + 17.7), noise(p + 31.3)) - 0.5) * 1.5;
	float thick = noise(p) * 0.52 + noise(p * 2.3 + 11.0) * 0.30 + noise(p * 5.1 + 5.0) * 0.18;
	float blend = noise(p.zxy * 0.9 + 23.0);
	vec3 color = mix(from_picker(near_color), from_picker(far_color), smoothstep(0.30, 0.70, blend)) * (0.20 + 0.46 * smoothstep(0.22, 0.80, thick));
	// The sun cannot be seen through this, but the fog is brighter on its side.
	float toward = max(dot(dir, sun_direction), 0.0);
	color += from_picker(sun_color) * (pow(toward, 4.0) * 0.10 + pow(toward, 24.0) * 0.18);
	// Lightning is behind the clouds, so it shows how thick they are.
	float near_flash = pow(max(dot(dir, flash_direction), 0.0), 7.0);
	return color + vec3(0.62, 0.72, 1.0) * flash * near_flash * (0.25 + 0.75 * smoothstep(0.25, 0.75, thick));
}

// The clouds are expensive to work out, but so soft that it is enough to do it at the
// corners of a grid across the picture. The graphics card blends between them.
void vertex() {
	vec2 slope = 1.0 / vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	ray = VERTEX.xy * slope;
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(ray, -1.0, 0.0)).xyz);
	clouds = fog_color(dir, TIME);
#ifdef FIND_THINGS
	occupied = is_occupied(INV_VIEW_MATRIX[3].xyz, dir, slope) ? 1.0 : 0.0;
#endif
	// Every point of the grid is exactly where the fog begins. So the graphics card leaves
	// out whatever is closer, like the cockpit, and that takes no time at all.
	vec4 begin = PROJECTION_MATRIX * vec4(0.0, 0.0, -FOG_START / length(vec3(ray, 1.0)), 1.0);
	POSITION = vec4(VERTEX.xy, begin.z / begin.w, 1.0);
}

// How many meters away something is, from its value in the depth texture. Godot 4.4 can
// only read that inside fragment(), so it is passed in, like the two numbers that are
// needed from the camera.
float meters_away(vec2 toward, float depth, vec2 lens) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	return sqrt(dot(toward, toward) + 1.0) / (lens.x * depth + lens.y);
}

float grain_at(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// A little noise hides the steps between dark shades.
vec3 with_grain(vec3 color, float grain) {
	return max(color + (grain - 0.5) * 0.016 * sqrt(max(color, vec3(0.001))), vec3(0.0));
}
