shader_type spatial;
// The shield lighting up on the side that was hit.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

instance uniform float flash : hint_range(0.0, 1.0) = 0.0;
instance uniform vec3 hit_side = vec3(0.0, 0.0, -1.0);
instance uniform vec4 tint : source_color = vec4(0.35, 0.75, 1.0, 1.0);

varying vec3 local;

// Distance to the nearest edge of a hexagonal grid.
float hexagons(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float side = smoothstep(0.15, 0.95, dot(normalize(local), hit_side));
	vec2 grid = vec2(atan(local.x, -local.z), local.y) * 5.0;
	float cells = smoothstep(0.14, 0.02, hexagons(grid));
	float strength = pow(clamp(1.0 - facing, 0.0, 1.0), 2.0) * 0.9 + cells * 0.45 + 0.05;
	// Keep it faint from the inside, so that it does not blind the crew.
	float seen_from = FRONT_FACING ? 1.3 : 0.22;
	ALBEDO = to_albedo(from_picker(tint.rgb) * strength * side * flash * flash * seen_from);
}
