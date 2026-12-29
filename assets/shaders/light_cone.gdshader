shader_type spatial;
// The faint beam that the hologram stands in.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 color : source_color = vec3(0.30, 0.72, 1.0);

void fragment() {
	float down = clamp(UV.y, 0.0, 1.0);
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rays = 0.75 + 0.25 * sin(UV.x * 150.0 + TIME * 0.7);
	ALBEDO = to_albedo(from_picker(color) * pow(down, 1.6) * facing * rays * 0.13);
}
