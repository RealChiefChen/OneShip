shader_type canvas_item;
// The brushed metal behind the control panels. The pattern comes from console_grain.gdshader.

uniform vec3 metal : source_color = vec3(0.105, 0.122, 0.148);
uniform sampler2D grain : filter_linear, repeat_disable;

void fragment() {
	float side = abs(UV.x - 0.5) * 2.0;
	float shade = 0.80 + 0.48 * texture(grain, UV).r;
	COLOR = vec4(metal * shade * mix(1.15, 0.72, UV.y) * (1.0 - 0.35 * side * side), 1.0);
}
