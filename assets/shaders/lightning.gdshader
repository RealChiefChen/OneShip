shader_type spatial;
// One lightning bolt: a white-hot thread inside a wider glow. The brightness
// comes from the vertex color; lightning.gd builds the shape.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 cool : source_color = vec3(0.42, 0.72, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.52, 0.24);
uniform float heat : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	float thread = smoothstep(0.20, 0.04, off);
	float glow = pow(max(1.0 - off, 0.0), 2.6);
	vec3 tint = mix(from_picker(cool), from_picker(hot), heat);
	ALBEDO = to_albedo((tint * glow * 0.95 + vec3(1.0, 0.98, 0.95) * thread * 2.2) * COLOR.r);
}
