shader_type sky;
// What mirrors in the metal of a control panel: a dark cabin with a few soft lamps in it. Nobody
// ever sees it directly.

#include "res://assets/shaders/color.gdshaderinc"

float lamp(vec3 dir, vec3 middle, float wide) {
	return smoothstep(wide, wide * 0.4, acos(clamp(dot(dir, normalize(middle)), -1.0, 1.0)));
}

void sky() {
	vec3 color = mix(vec3(0.035, 0.042, 0.055), vec3(0.17, 0.20, 0.25), smoothstep(-0.5, 1.0, EYEDIR.y));
	color += vec3(0.80, 0.90, 1.0) * 0.85 * lamp(EYEDIR, vec3(-0.5, 0.9, 0.6), 0.55);
	color += vec3(0.86, 0.92, 1.0) * 0.45 * lamp(EYEDIR, vec3(0.9, 0.5, 0.8), 0.40);
	COLOR = to_albedo(color);
}
