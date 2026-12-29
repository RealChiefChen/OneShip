shader_type spatial;
// The panes of the Pilot's cockpit. COLOR.a says which kind: 0 is the head-up
// display, where UV runs from -1 to 1, and 1 is a reflection in the canopy,
// where UV runs from 0 to 1 and UV2.x is its strength.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

void fragment() {
	float light;
	if (COLOR.a < 0.5) {
		// Slightly green all over, brighter at the bottom where the projector is.
		vec2 away = abs(UV);
		light = 0.006 + 0.016 * smoothstep(0.1, 1.0, UV.y);
		light += 0.018 * smoothstep(0.93, 1.0, max(away.x, away.y));
		float streak = UV.x * 0.8 + UV.y * 0.55;
		light += 0.012 * smoothstep(0.07, 0.0, abs(streak + 0.62)) + 0.007 * smoothstep(0.035, 0.0, abs(streak + 0.44));
	} else {
		float across = 1.0 - abs(UV.x * 2.0 - 1.0);
		light = 0.055 * UV2.x * smoothstep(0.0, 1.0, across) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
	}
	ALBEDO = to_albedo(COLOR.rgb * 2.2 * light);
}
