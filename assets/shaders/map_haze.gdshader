shader_type spatial;
// The air in the ball of the ion map: every line of sight has the color of the strongest ionization
// that it runs into. So a storm glows all around, from wherever one looks at it. The disc in the
// middle shows exact numbers, see map_ions.gdshader.
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/ions.gdshaderinc"

uniform float strength = 0.55;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The line of sight leaves the ball here. Where did it get in?
	vec3 way = normalize(place - CAMERA_POSITION_WORLD);
	float inside = 2.0 * max(dot(place, way), 0.0);
	float amount = 0.0;
	for (int i = 0; i < storm_count; i++) {
		// The point on it that is closest to the storm.
		float back = clamp(dot(place - storms[i], way), 0.0, inside);
		float edge = length(place - way * back - storms[i]) - storm_radius;
		amount = max(amount, exp2(-max(edge, 0.0) / doubles_every));
	}
	// Near the rim there is less of it.
	float deep = smoothstep(0.0, 0.7, inside);
	ALBEDO = to_albedo(color_of(sqrt(amount)) * strength * deep);
}
