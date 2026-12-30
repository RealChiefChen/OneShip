shader_type spatial;
// The glass over the screens and dials of a control panel. It only adds what mirrors in it: two
// long lamps that hang behind the player. They move across the glass with the player's head.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.62, 0.76, 0.92);

float lamp(vec2 at, float middle, float wide) {
	float away = abs(at.x * 0.86 + at.y * 0.5 - middle);
	return smoothstep(wide, wide * 0.35, away) * smoothstep(0.95, 0.35, abs(at.y - at.x * 0.3));
}

void fragment() {
	// In space, because the lamps do not move with the camera.
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec2 at = mirrored.xy / max(mirrored.z, 0.2);
	float light = 0.050 * lamp(at, -0.42, 0.24) + 0.030 * lamp(at, 0.16, 0.09);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = to_albedo(tint * (light + 0.35 * rim + 0.006));
}
