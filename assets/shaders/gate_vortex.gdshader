shader_type spatial;
// The swirl inside a jump gate. Brightens as the jump drive charges.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

instance uniform float power : hint_range(0.0, 1.0) = 0.25;
uniform vec3 color : source_color = vec3(0.28, 0.85, 0.95);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float arms = sin(angle * 5.0 + 9.0 * log(radius + 0.06) - TIME * (1.0 + 2.5 * power));
	float fine = sin(angle * 11.0 - 14.0 * radius + TIME * 1.7);
	float swirl = smoothstep(-0.1, 1.0, arms) * 0.7 + smoothstep(0.3, 1.0, fine) * 0.3;
	float body = smoothstep(1.0, 0.80, radius) * (0.18 + 0.82 * radius);
	float core = exp(-radius * (9.0 - 6.0 * power)) * power;
	float rim = exp(-abs(radius - 0.96) * 40.0) * 0.6;
	// In the fog it blurs into a plain glow.
	float meters = length(VERTEX);
	float blur = smoothstep(FOG_START * 0.95, FOG_START * 1.15, meters);
	swirl = mix(swirl, 0.35, blur);
	rim = mix(rim, exp(-abs(radius - 0.85) * 7.0) * 0.25, blur);
	vec3 light = from_picker(color) * (swirl * body * (0.12 + 0.75 * power * power) + rim * step(radius, 1.0));
	ALBEDO = to_albedo((light + vec3(0.8, 0.97, 1.0) * core * 0.9) * fog_clear(meters));
}
