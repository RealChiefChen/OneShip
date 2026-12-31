shader_type spatial;
// Drawn on top of one section of the ship: scorch marks and embers as it is damaged.
render_mode unshaded, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform float damage : hint_range(0.0, 1.0) = 0.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float pattern = noise(local * 0.8) * 0.6 + noise(local * 2.7 + 5.0) * 0.4;
	float edge = 0.86 - damage * 0.62;
	float burnt = smoothstep(edge, edge + 0.10, pattern) * step(0.02, damage);
	float ember = smoothstep(edge + 0.10, edge + 0.22, pattern) * step(0.02, damage);
	ember *= 0.75 + 0.25 * sin(TIME * 5.0 + pattern * 40.0);

	ALBEDO = to_albedo(mix(vec3(0.015, 0.012, 0.012), vec3(1.6, 0.42, 0.08), ember));
	ALPHA = burnt * 0.88;
}
