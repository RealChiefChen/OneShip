shader_type spatial;
// One flat color with no light or shade, on top of the drawing that
// outline_view.gdshader makes. The Gunner sees our own ship like this.
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled, cull_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	ALBEDO = to_albedo(from_picker(tint));
	ALPHA = 1.0;  // see-through things are drawn after the outlines
}
