shader_type spatial;
// Every painted model: ships, torpedoes and pods.
render_mode diffuse_burley;

#include "res://assets/shaders/paint.gdshaderinc"

void vertex() {
	paint_color = colors[row_of(COLOR.r)];
	paint_light = lights[row_of(COLOR.r)];
}

void fragment() {
	ALBEDO = paint_color.rgb;
	METALLIC = paint_color.a;
	ROUGHNESS = paint_light.a;
	EMISSION = paint_light.rgb;
}
