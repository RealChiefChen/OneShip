shader_type spatial;
// The barrier of energy in the opening of a space station. Rings spread out from
// where a ship goes through it.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// This renderer adds up the colors of the screen, and not light. In front of something bright, like the
// doors, every wave would look many times stronger than it does with the others, and the whole opening
// would flicker. So here the barrier also hides what is behind it, the more the brighter it is itself.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
#else
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#endif

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

uniform vec3 color : source_color = vec3(0.25, 0.80, 1.0);
// Half the width and height of the opening in meters.
uniform vec2 opening = vec2(54.0, 30.0);
// Where a ship went through or the doors touched it, in meters from the middle, how many seconds ago, and
// how hard. Every dock has a material of its own for this. Values for single instances would be easier,
// but the Compatibility renderer only has room for 16 things that have some.
uniform vec2 ripple_middle = vec2(0.0);
uniform float ripple_age = 100.0;
uniform float ripple_strength = 1.0;

// How much light the grid gives off on average. Where its lines are thinner than a pixel, all of it does.
const float GRID_LIGHT = 0.18;
// How wide one of its cells is, in meters.
const float CELL = 7.0;

varying vec2 at;

float bump(float x) {
	return exp(-x * x);
}

// Distance to the nearest edge of a hexagonal grid.
float hexagons(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}

void vertex() {
	at = VERTEX.xy;
}

void fragment() {
	float meters = length(VERTEX);
	// Waves that roll down the barrier, on a grid that only shows from close by.
	float flow = 0.5 + 0.5 * sin(at.y * 0.30 + TIME * 2.4 + sin(at.x * 0.09 - TIME * 0.7) * 1.8);
	float pixel = 2.0 * max(length(dFdx(at)), length(dFdy(at))) / CELL;
	float cells = mix(1.0 - smoothstep(0.03, 0.16, hexagons(at / CELL)), GRID_LIGHT, smoothstep(0.08, 0.32, pixel));
	cells *= 1.0 - smoothstep(250.0, 700.0, meters);
	vec2 inward = opening - abs(at);
	float rim = exp(-max(min(inward.x, inward.y), 0.0) * 0.14);
	float light = 0.06 + 0.09 * flow + 0.16 * cells * (0.35 + 0.65 * flow) + 0.42 * rim;

	float away = distance(at, ripple_middle);
	float fade = exp(-ripple_age * 1.1) * ripple_strength;
	float front = ripple_age * 46.0;
	float rings = bump((away - front) / 3.0) + 0.6 * bump((away - front + 13.0) / 4.0) * step(0.28, ripple_age);
	float spot = exp(-away * away / 260.0) * exp(-ripple_age * 2.6);
	float splash = (rings * 1.5 + spot * 1.4) * fade + 0.25 * fade * step(ripple_age, 90.0);

	vec3 tint = from_picker(color);
	vec3 seen = (tint * (light + splash) + vec3(0.85, 0.97, 1.0) * (rings * 0.35 + spot * 0.6) * fade) * fog_clear(meters);
	ALBEDO = to_albedo(seen);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALPHA = min(1.2 * dot(seen, vec3(0.30, 0.59, 0.11)), 1.0);
#endif
}
