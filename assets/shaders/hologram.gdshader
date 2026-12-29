shader_type spatial;
// The Engineer's hologram: dark see-through-looking surfaces with bright edges
// and scan lines. Damaged parts break up and flicker.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.35, 0.80, 1.0);
uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform float selected : hint_range(0.0, 1.0) = 0.0;
// Extra shaking after the ship is hit.
uniform float disturbance : hint_range(0.0, 1.0) = 0.0;
// 1 for the mesh of bright lines, 0 for the surfaces between them.
uniform float is_line = 0.0;

varying vec3 at;

void vertex() {
	VERTEX += NORMAL * 0.035 * is_line;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Every so often a slice of the picture slips sideways.
	float slice = floor(at.y * 1.6);
	float slip = step(0.988 - disturbance * 0.5, hash(vec3(slice, floor(TIME * 11.0), 3.0)));
	VERTEX.x += slip * (0.25 + disturbance * 1.6) * (hash(vec3(slice, floor(TIME * 23.0), 7.0)) - 0.5);
}

void fragment() {
	float scan = 0.80 + 0.20 * sin(at.y * 20.0 - TIME * 4.0);
	float sweep = exp(-abs(fract(at.y * 0.05 - TIME * 0.16) - 0.5) * 34.0);
	float pulse = selected * (0.55 + 0.45 * sin(TIME * 5.5));

	// Blocks of the damaged parts drop out, more of them as it gets worse.
	float holes = hash(floor(at * 1.4) + floor(TIME * 7.0) * vec3(0.0, 17.0, 0.0));
	float broken = step(holes, damage * 0.55);

	vec3 color = from_picker(tint);
	vec3 light;
	if (is_line > 0.5) {
		light = color * (1.15 + 0.9 * pulse) + vec3(0.40) * pulse;
	} else {
		float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
		float rim = pow(1.0 - facing, 1.8);
		light = color * (0.11 + 0.46 * rim + 0.20 * pulse);
	}
	light *= scan * (1.0 - 0.72 * broken);
	ALBEDO = to_albedo(light + color * sweep * (0.16 + 0.35 * is_line));
}
