shader_type spatial;
// An explosion's expanding ball of fire.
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
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float flame = noise(local * 3.0 + progress * 2.0) * 0.6 + noise(local * 7.0 - progress * 3.0) * 0.4;
	float holes = smoothstep(progress * 1.1 - 0.15, progress * 1.1 + 0.15, flame);
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	vec3 hot = mix(vec3(1.0, 0.95, 0.85), from_picker(tint.rgb), smoothstep(0.0, 0.45, progress));
	ALBEDO = to_albedo(hot * holes * fade * (0.35 + 0.9 * facing) * 1.6 * fog_clear(length(VERTEX)));
}
