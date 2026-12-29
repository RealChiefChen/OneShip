shader_type spatial;
// Specks of dust that wrap around the camera forever, so that there is always
// something nearby to show how fast the ship is moving. They stretch into
// streaks at speed.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://assets/shaders/color.gdshaderinc"

/// Distance covered during one streak, in world space. Set by space_dust.gd.
uniform vec3 streak = vec3(0.0);
uniform float box_size = 170.0;
// How far the middle of the scene is from the middle of the world, less whole boxes.
uniform vec3 origin = vec3(0.0);
uniform vec3 color : source_color = vec3(0.62, 0.74, 0.88);

varying float fade;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	vec3 camera = CAMERA_POSITION_WORLD;
	vec3 at = mod(seed - origin - camera, box_size) - box_size * 0.5;
	float distance_away = length(at);
	vec3 along = streak + normalize(streak + vec3(0.0001, 0.0002, 0.0001)) * 0.12;
	vec3 side = normalize(cross(along, at)) * 0.05 * (0.6 + distance_away * 0.012);
	VERTEX = camera + at + along * UV.y + side * (UV.x - 0.5) * 2.0;
	fade = smoothstep(box_size * 0.5, box_size * 0.25, distance_away) * smoothstep(3.0, 14.0, distance_away);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float ends = sin(UV.y * 3.1416);
	ALBEDO = to_albedo(from_picker(color) * across * ends * fade * 0.75);
}
