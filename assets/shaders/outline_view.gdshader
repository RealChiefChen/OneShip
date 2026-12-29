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

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// One divided by the distance. Across a flat surface this changes evenly, so it
// only bends at an edge. Godot 4.4 can only read the depth texture inside
// fragment(), so the value is passed in.
float nearness(vec2 uv, float depth, mat4 unproject) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 view = unproject * vec4(ndc, 1.0);
	return -view.w / view.z;
}

void fragment() {
	float here = nearness(SCREEN_UV, texture(depth_texture, SCREEN_UV).x, INV_PROJECTION_MATRIX);
	vec2 reach = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * line_width;
	float bend = 0.0;
	for (int i = 0; i < 4; i++) {
		float angle = float(i) * 0.7853982;
		vec2 aside = vec2(cos(angle), sin(angle)) * reach;
		vec2 one = SCREEN_UV + aside;
		vec2 other = SCREEN_UV - aside;
		float sides = nearness(one, texture(depth_texture, one).x, INV_PROJECTION_MATRIX) + nearness(other, texture(depth_texture, other).x, INV_PROJECTION_MATRIX);
		// Only positive on the near side of an edge, so lines stay inside the object.
		bend = max(bend, 2.0 - sides / here);
	}
	float line = smoothstep(threshold * 0.6, threshold * 1.6, bend);
	line = max(line, ridges * smoothstep(threshold * 0.12, threshold * 0.35, bend));
	line *= fog_clear(1.0 / here);
	ALBEDO = to_albedo(mix(from_picker(background), from_picker(line_color), line));
}
