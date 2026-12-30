shader_type spatial;
// The same as panel_solid.gdshader for slow computers. The light is only worked out for the corners
// of everything and not for each pixel. It is made to look as if it came from the same lamps, see
// Panel3D._set_up_scene().
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform sampler2D drawing : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear, repeat_enable;
uniform vec2 grain_scale = vec2(1.0);
uniform float light : hint_range(0.0, 1.5) = 1.0;
// The lamp over the left shoulder: the way to it, and how bright it is. The other one is below the
// panel and has the color of the station.
uniform vec3 key_way = vec3(-0.38, 0.68, 0.64);
uniform float key_light = 1.25;
uniform vec3 accent : source_color = vec3(0.36, 0.78, 0.98);
const vec3 KEY_COLOR = vec3(0.87, 0.93, 1.0);
const vec3 LAMP = vec3(0.0, -5.2, 3.4);
const float LAMP_REACH = 11.0;

varying flat vec2 finish;
varying vec3 lit;

// What there is to see in a direction, in linear light: a dark cabin with a lamp in it.
vec3 cabin(vec3 way, float blur) {
	vec3 color = mix(vec3(0.004, 0.005, 0.007), vec3(0.030, 0.040, 0.060), smoothstep(-0.7, 1.0, way.y));
	float lamp = smoothstep(0.62 - 0.40 * blur, 1.0, dot(way, vec3(-0.42, 0.76, 0.50)));
	return color + vec3(0.62, 0.80, 1.0) * 0.55 * lamp * (1.0 - 0.7 * blur);
}

void vertex() {
	vec3 out_way = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_lamp = LAMP - at;
	float away = length(to_lamp);
	float reach = pow(max(1.0 - pow(away / LAMP_REACH, 4.0), 0.0), 2.0) / away;
	vec3 glow = from_albedo(to_albedo(from_picker(accent))) * 1.1 * reach * max(dot(out_way, to_lamp / away), 0.0);
	vec3 key = KEY_COLOR * key_light * max(dot(out_way, key_way), 0.0);
	vec3 around = cabin(out_way, 1.0) * 1.6 + vec3(0.016, 0.020, 0.028);
	vec3 paint = from_albedo(to_albedo(COLOR.rgb));
	vec3 mirrored = reflect(normalize(at - CAMERA_POSITION_WORLD), out_way);
	vec3 light_on_it = key + glow;
	lit = paint * ((1.0 - 0.65 * UV2.x) * light_on_it + (1.0 - UV2.x) * around) + mix(vec3(0.03), paint, UV2.x) * cabin(mirrored, UV2.y);
	finish = UV2;
}

void fragment() {
	vec2 dx = dFdx(UV) * 0.25;
	vec2 dy = dFdy(UV) * 0.25;
	vec4 ink = (texture(drawing, UV + dx + dy) + texture(drawing, UV - dx - dy)) * 0.5 * COLOR.a;
	float brushed = (texture(grain, UV * grain_scale).r - 0.5) * smoothstep(0.2, 0.5, finish.y);
	vec3 color = lit * (1.0 + 0.37 * brushed) * (1.0 - ink.a) + from_albedo(to_albedo(ink.rgb * light));
	ALBEDO = to_emission(color);
}
