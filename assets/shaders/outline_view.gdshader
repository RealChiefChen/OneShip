shader_type spatial;
// Turns a camera's picture into a drawing: the outline of every solid thing on a
// dark background, and nothing else. It works from the distances alone, so new
// objects are included without having to do anything.
//
// To use it, put stations/gunner/outline_view.tscn inside a camera.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

uniform vec3 line_color : source_color = vec3(0.72, 0.90, 1.0);
uniform vec3 background : source_color = vec3(0.010, 0.020, 0.028);
// Thickness of the lines, as a share of the picture's height.
uniform float line_width : hint_range(0.0, 0.03) = 0.0075;
// How much closer than its surroundings something has to be to get an outline,
// as a share of its distance.
uniform float threshold : hint_range(0.001, 0.2) = 0.014;
// Strength of the faint lines along sharp ridges.
uniform float ridges : hint_range(0.0, 1.0) = 0.12;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

// One divided by the distance, for the lowest and the highest value in the depth texture.
varying flat vec2 nearness;

// Across a flat surface this changes evenly, so it only bends at an edge. For the same
// reason everything in between can be blended from the two ends.
float nearness_at(float depth, mat4 unproject) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 view = unproject * vec4(0.0, 0.0, depth, 1.0);
	return -view.w / view.z;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	nearness = vec2(nearness_at(0.0, INV_PROJECTION_MATRIX), nearness_at(1.0, INV_PROJECTION_MATRIX));
}

void fragment() {
	float here = mix(nearness.x, nearness.y, texture(depth_texture, SCREEN_UV).x);
	vec2 reach = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * line_width;
	vec2 slant = reach * 0.70710678;
	// Something is an edge if both sides of it are further away than they should be. The
	// sides are added up first, which works because the depth changes evenly as well.
	vec4 sides = vec4(
		texture(depth_texture, SCREEN_UV + vec2(reach.x, 0.0)).x + texture(depth_texture, SCREEN_UV - vec2(reach.x, 0.0)).x,
		texture(depth_texture, SCREEN_UV + slant).x + texture(depth_texture, SCREEN_UV - slant).x,
		texture(depth_texture, SCREEN_UV + vec2(0.0, reach.y)).x + texture(depth_texture, SCREEN_UV - vec2(0.0, reach.y)).x,
		texture(depth_texture, SCREEN_UV + vec2(-slant.x, slant.y)).x + texture(depth_texture, SCREEN_UV - vec2(-slant.x, slant.y)).x);
	vec4 bends = 2.0 - (2.0 * nearness.x + sides * (nearness.y - nearness.x)) / here;
	// Only positive on the near side of an edge, so lines stay inside the object.
	float bend = max(0.0, max(max(bends.x, bends.y), max(bends.z, bends.w)));
	float line = smoothstep(threshold * 0.6, threshold * 1.6, bend);
	line = max(line, ridges * smoothstep(threshold * 0.12, threshold * 0.35, bend));
	line *= fog_clear(1.0 / here);
	ALBEDO = to_albedo(mix(from_picker(background), from_picker(line_color), line));
}
