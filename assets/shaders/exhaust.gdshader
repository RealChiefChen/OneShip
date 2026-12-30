shader_type spatial;
// Engine flame. Put it on a cone whose tip points along +Y.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"

uniform float power : hint_range(0.0, 1.5) = 0.0;
uniform vec3 color : source_color = vec3(0.30, 0.66, 1.0);
// Height of the cone mesh, so that it can be shortened from the tip.
uniform float height = 9.0;
// How much its length trembles, as a share of it.
uniform float flicker : hint_range(0.0, 0.2) = 0.04;

varying float along;

void vertex() {
	along = clamp(VERTEX.y / height + 0.5, 0.0, 1.0);
	float reach = 0.15 + 0.85 * power;
	VERTEX.y = -height * 0.5 + along * height * reach * (1.0 + flicker * sin(TIME * 41.0));
	VERTEX.xz *= 0.75 + 0.3 * power;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fade = clamp(1.0 - along, 0.0, 1.0);
	float glow = pow(fade, 1.7) * (0.25 + 0.75 * facing);
	vec3 flame = mix(from_picker(color), vec3(0.9, 0.97, 1.0), pow(fade, 4.0) * 0.7) * glow * clamp(power * 2.4, 0.0, 1.8);
	ALBEDO = to_albedo(flame * fog_clear(length(VERTEX)));
}
