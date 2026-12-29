shader_type spatial;
// Fills in something that Comms has scanned, on top of the drawing that
// outline_view.gdshader makes. Used as a material overlay.
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.2);

void fragment() {
	// Lighter where it faces the turret, and along the rim.
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 paint = from_picker(tint);
	ALBEDO = to_albedo(paint * (0.34 + 0.50 * facing) + mix(paint, vec3(1.0), 0.35) * rim * 0.55);
	ALPHA = fog_clear(length(VERTEX));
}
