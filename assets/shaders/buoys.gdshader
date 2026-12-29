shader_type spatial;
// The lights that lead ships to the opening of a space station. A pulse runs along
// them towards it.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 color : source_color = vec3(0.25, 0.80, 1.0);

varying float along;

void vertex() {
	along = VERTEX.z;
}

void fragment() {
	float pulse = pow(0.5 + 0.5 * sin(along * 0.0314 + TIME * 5.0), 5.0);
	ALBEDO = to_albedo(from_picker(color) * (0.30 + 1.25 * pulse));
}
