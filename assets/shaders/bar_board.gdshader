shader_type spatial;
// The screen of the job board. See bar/job_board.gd.
render_mode unshaded, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

uniform sampler2D paper : filter_linear_mipmap_anisotropic, repeat_disable;

varying vec3 place;
varying vec3 across;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 color = texture(paper, UV).rgb;
	vec2 edge = min(UV, 1.0 - UV);
	color *= 0.80 + 0.20 * smoothstep(0.0, 0.10, min(edge.x * 1.8, edge.y));
	color *= 0.97 + 0.03 * sin(TIME * 47.0);
	// A little of the room shows in the glass.
	vec3 look = normalize(place - CAMERA_POSITION_WORLD);
	vec3 normal = normalize(across);
	float rim = pow(1.0 - clamp(-dot(look, normal), 0.0, 1.0), 5.0);
	color += reflections(place, reflect(look, normal), 0.05, 32) * mix(0.012, 0.35, rim);
	ALBEDO = to_albedo(color);
}
