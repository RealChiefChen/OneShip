shader_type spatial;
// The glass of the large window in the space bar. All that can be seen of it is what it reflects.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

// How many of the lamps can be seen in it. The first ones are the most important.
uniform int most_reflections = 32;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 look = normalize(place - CAMERA_POSITION_WORLD);
	vec3 normal = vec3(0.0, 0.0, 1.0);
	float edge_on = pow(1.0 - clamp(-dot(look, normal), 0.0, 1.0), 5.0);
	// Just enough to see that there is glass. What matters is behind it.
	vec3 seen = reflections(place, reflect(look, normal), 0.012, most_reflections) * mix(0.0035, 0.45, edge_on);
	ALBEDO = to_albedo(as_seen(seen));
}
