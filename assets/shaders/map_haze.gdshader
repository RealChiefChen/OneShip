shader_type spatial;
// The air in the ball of the ion map: every line of sight has the color of the strongest ionization
// that it runs into. So a storm glows all around, from wherever one looks at it. Where it runs into the storm
// itself it is darker, because there one can see the body, see map_storm.gdshader. The disc in the middle
// shows exact numbers, see map_ions.gdshader.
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
	float closest = 1000.0;
	for (int i = 0; i < storm_count; i++) {
		// Where it comes closest to the middle of the storm, and a bit before and after that, because a bump may
		// be closer.
		float back = dot(place - storms[i], way);
		for (int k = -1; k <= 1; k++) {
			vec3 point = place - way * clamp(back + float(k) * 0.45 * storm_radius, 0.0, inside);
			closest = min(closest, to_edge(point, i));
		}
	}
	float amount = exp2(-max(closest, 0.0) / doubles_every) * (1.0 - 0.8 * smoothstep(0.0, 0.10, -closest));
	// Near the rim there is less of it.
	float deep = smoothstep(0.0, 0.7, inside);
	ALBEDO = to_albedo(color_of(sqrt(amount)) * strength * deep);
}
