shader_type spatial;
// Painted models with lamps of their own, like the inside of a space station.
// Paint.with_lamps() sets it up.
render_mode diffuse_burley;

#include "res://assets/shaders/lamp.gdshaderinc"
#include "res://assets/shaders/paint.gdshaderinc"

const int LAMPS = 2;

uniform int lamp_count = 0;
// Where the lamps are in the model, their light, and how many meters it reaches.
uniform vec3 lamps[LAMPS];
uniform vec3 lamp_light = vec3(1.0);
uniform float lamp_reach = 100.0;

varying flat vec3 lamp_1;
varying flat vec3 lamp_2;

void vertex() {
	paint_color = colors[row_of(COLOR.r)];
	paint_light = lights[row_of(COLOR.r)];
	lamp_1 = (MODELVIEW_MATRIX * vec4(lamps[0], 1.0)).xyz;
	lamp_2 = (MODELVIEW_MATRIX * vec4(lamps[1], 1.0)).xyz;
}

void fragment() {
	ALBEDO = paint_color.rgb;
	METALLIC = paint_color.a;
	ROUGHNESS = paint_light.a;
	vec3 color = from_albedo(paint_color.rgb);
	vec3 matte = color * (1.0 - paint_color.a);
	vec3 shiny = mix(vec3(0.04), color, paint_color.a);
	vec3 light = from_albedo(paint_light.rgb);
	light += light_from(lamp_1, lamp_light, lamp_reach, VERTEX, NORMAL, VIEW, matte, shiny, paint_light.a);
	if (lamp_count > 1) {
		light += light_from(lamp_2, lamp_light, lamp_reach, VERTEX, NORMAL, VIEW, matte, shiny, paint_light.a);
	}
	EMISSION = to_emission(light);
}
