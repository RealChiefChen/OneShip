shader_type spatial;
// Fills in the kraken in the Gunner's window once it has been scanned. It looks like
// scanned_fill.gdshader, but bends in the same way as the kraken itself.
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/kraken.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.2);
uniform bool is_maw = false;

void vertex() {
	if (is_arms) {
		bend_arm(VERTEX, NORMAL, UV, COLOR.r);
	} else if (is_maw) {
		move_maw(VERTEX, NORMAL, UV.y > 0.975, UV2);
	} else {
		move_body(VERTEX, UV2, TIME);
	}
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9995;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 paint = from_picker(tint);
	ALBEDO = to_albedo(paint * (0.34 + 0.50 * facing) + mix(paint, vec3(1.0), 0.35) * rim * 0.55);
	ALPHA = fog_clear(length(VERTEX));
}
