shader_type spatial;
// An explosion the way the Gunner's window draws it: a growing circle that
// breaks up as it fades. See outline_view.gdshader.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.28, 1.0);

varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	// 0 in the middle of the ball as we see it, 1 at its edge.
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float outwards = sqrt(1.0 - facing * facing);
	float pixel = max(fwidth(outwards), 0.004);
	float ring = smoothstep(1.0 - pixel * 4.0, 1.0 - pixel * 2.5, outwards);
	float whole = step(progress * 1.25 - 0.35, noise(local * 5.0));
	float flash = (1.0 - smoothstep(0.0, 0.18, progress)) * 0.5;
	float fade = 1.0 - smoothstep(0.55, 1.0, progress);
	ALBEDO = to_albedo(from_picker(tint.rgb) * (ring * whole * 1.3 + flash) * fade * fog_clear(length(VERTEX)));
}
