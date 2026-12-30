shader_type spatial;
// Everything solid about a control panel: painted plates, metal, plastic and the dark ground of
// its screens. The color of a corner is its paint. UV2 says how metallic and how rough it is.
//
// The letters and lights of the panel are a drawing that lies over all of it. UV says which part
// of the drawing a corner shows, and the alpha value of its color whether it shows any.
render_mode diffuse_burley;

#include "res://assets/shaders/color.gdshaderinc"

uniform sampler2D drawing : filter_linear, repeat_disable;
// Brushed metal, and how often it is repeated across the panel.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 grain_scale = vec2(1.0);
// How bright the letters and lights are. They go out when the station has no power.
uniform float light : hint_range(0.0, 1.5) = 1.0;

void fragment() {
	// Four looks at the drawing around the middle of the pixel. That keeps small letters sharp
	// where the panel is bent away.
	vec2 dx = dFdx(UV) * 0.25;
	vec2 dy = dFdy(UV) * 0.25;
	vec4 ink = (texture(drawing, UV + dx + dy) + texture(drawing, UV + dx - dy) + texture(drawing, UV - dx + dy) + texture(drawing, UV - dx - dy)) * 0.25;
	ink *= COLOR.a;
	float brushed = texture(grain, UV * grain_scale).r - 0.5;
	// Smooth things have no grain.
	brushed *= smoothstep(0.2, 0.5, UV2.y);
	ALBEDO = to_albedo(COLOR.rgb * (1.0 + 0.17 * brushed) * (1.0 - ink.a));
	METALLIC = UV2.x * (1.0 - ink.a);
	ROUGHNESS = clamp(UV2.y + 0.16 * brushed, 0.05, 1.0);
	EMISSION = to_albedo(ink.rgb * light);
}
