shader_type spatial;
// The warning plates around the attitude ball. UV runs from -1 to 1, UV2.x says
// which plate it is.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

const int COUNT = 8;

// 0 is off, 1 is on, 2 is blinking.
uniform float states[COUNT];
uniform vec4 colors[COUNT] : source_color;

varying flat int plate;

void vertex() {
	plate = int(UV2.x + 0.5);
}

void fragment() {
	vec2 away = abs(UV);
	float state = states[plate];
	float lit = clamp(state, 0.0, 1.0);
	if (state > 1.5) {
		lit = 0.25 + 0.75 * step(fract(TIME * 1.8), 0.55);
	}
	lit *= supply();
	float middle = (1.0 - away.x * away.x * 0.75) * (1.0 - away.y * away.y * 0.5);
	vec3 tint = from_picker(colors[plate].rgb);
	vec3 off = vec3(0.012, 0.016, 0.022);
	float rim = max(step(1.0 - 0.06 * 4.0 / UV2.y, away.x), step(0.86, away.y));
	ALBEDO = to_albedo(mix(off + 0.020 * rim, tint * (0.42 * middle + 0.55 * rim), lit));
}
