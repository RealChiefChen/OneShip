shader_type spatial;
// Light in the smoky air of the space bar: a cone below a lamp. See bar/space_bar.gd.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

uniform vec3 tint = vec3(1.0, 0.6, 0.3);
uniform float strength = 0.10;
// What it does with the music, and a number that makes it different from others. See dance().
uniform vec2 does = vec2(0.0);

void fragment() {
	// Like the side of a cone of smoke: dense where one looks through a lot of it.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float down = UV.y * 2.0;  // the other half of the picture is for the lids, which it does not have
	float fade = pow(clamp(1.0 - down, 0.0, 1.0), 1.4) * smoothstep(0.0, 0.04, down);
	// The light is in the color and not in ALPHA, or some renderers would add more of it than others.
	ALBEDO = to_albedo(dance(tint, does.x, does.y) * strength * fade * facing * facing);
}
