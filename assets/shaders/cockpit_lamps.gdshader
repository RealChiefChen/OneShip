shader_type spatial;
// The small lights and lit keys in the Pilot's cockpit.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

varying float lit;

void vertex() {
	lit = blink(TIME, COLOR.a, fract(UV2.x), UV2.y);
}

void fragment() {
	bool is_key = UV2.x > 1.5;
	vec2 at = UV;
	float edge = is_key ? pow(max(abs(at.x), abs(at.y)), 4.0) : dot(at, at);
	float middle = 1.0 - clamp(edge, 0.0, 1.0);
	vec3 off = COLOR.rgb * (0.05 + 0.05 * middle) + 0.004;
	vec3 on = COLOR.rgb * (0.55 + 0.95 * middle) + vec3(0.30) * middle * middle * (is_key ? 0.35 : 1.0);
	if (is_key) {
		// A line of lettering across the key.
		float words = step(abs(at.y + 0.12), 0.17) * step(abs(at.x), 0.58) * step(0.22, fract(at.x * 2.3 + UV2.x * 7.0));
		on *= 1.0 - 0.75 * words;
		off += 0.05 * words;
	}
	ALBEDO = to_albedo(mix(off, on, lit));
}
