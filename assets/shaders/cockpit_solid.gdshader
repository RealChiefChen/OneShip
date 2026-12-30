shader_type spatial;
// Everything solid in the Pilot's cockpit: painted panels, bare metal and the
// mirrors. UV says how metallic and how rough it is.
//
// Two small lamps light the cabin besides the sun. They always hang in the same
// place around the pilot's eyes. Real lights would more than double the work for
// every pixel of the cockpit, and it covers half of the screen.
render_mode diffuse_burley;

#include "res://assets/shaders/lamp.gdshaderinc"

// Where each lamp is as seen by the pilot, its light, and how many meters it reaches.
const vec3 CABIN_LAMP = vec3(0.0, 0.4, -0.25);
const vec3 CABIN_LIGHT = vec3(0.1711, 0.2856, 0.5);
const float CABIN_REACH = 3.0;
const vec3 DASH_LAMP = vec3(0.0, -0.02, -0.62);
const vec3 DASH_LIGHT = vec3(0.32, 0.1932, 0.1095);
const float DASH_REACH = 1.8;

varying vec3 paint;

void vertex() {
	paint = COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	paint = mix(pow((paint + 0.055) / 1.055, vec3(2.4)), paint / 12.92, lessThan(paint, vec3(0.04045)));
#endif
}

void fragment() {
	ALBEDO = paint;
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	vec3 color = from_albedo(paint);
	vec3 matte = color * (1.0 - UV.x);
	vec3 shiny = mix(vec3(0.04), color, UV.x);
	vec3 light = light_from(CABIN_LAMP, CABIN_LIGHT, CABIN_REACH, VERTEX, NORMAL, VIEW, matte, shiny, UV.y);
	light += light_from(DASH_LAMP, DASH_LIGHT, DASH_REACH, VERTEX, NORMAL, VIEW, matte, shiny, UV.y);
	EMISSION = to_emission(light);
}
