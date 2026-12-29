shader_type sky;
// The background during a mission. The fog hides it, so it only has to give the
// ships and rocks the right light and reflections.

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 near_color : source_color = vec3(0.27, 0.36, 0.60);
uniform vec3 far_color : source_color = vec3(0.16, 0.44, 0.50);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

void sky() {
	vec3 color = mix(from_picker(far_color), from_picker(near_color), 0.5 + 0.35 * EYEDIR.y) * (0.42 + 0.14 * EYEDIR.y);
	COLOR = to_albedo(color + from_picker(sun_color) * pow(max(dot(EYEDIR, sun_direction), 0.0), 5.0) * 0.30);
}
