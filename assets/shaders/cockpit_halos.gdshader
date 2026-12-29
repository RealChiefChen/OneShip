shader_type spatial;
// The soft glow around each lit light in the Pilot's cockpit.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

varying float lit;

void vertex() {
	lit = blink(TIME, COLOR.a, UV2.x, UV2.y);
}

void fragment() {
	float near = max(1.0 - length(UV), 0.0);
	ALBEDO = to_albedo(COLOR.rgb * lit * near * near * 0.42);
}
