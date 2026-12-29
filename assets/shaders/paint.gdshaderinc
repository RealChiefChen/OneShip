// The look of a painted model. tools/one_surface.gd joins all the colors of a model
// into one surface when Godot imports it, so that it is drawn in one go. Each corner
// then only says which row of this table its paint is in: COLOR.r times 255.

const int PAINTS = 8;

// The color of each paint. The alpha value says how metallic it is.
uniform vec4 colors[PAINTS] : source_color;
// The light that each paint gives off. The alpha value says how rough it is.
uniform vec4 lights[PAINTS] : source_color;

varying flat vec4 paint_color;
varying flat vec4 paint_light;

int row_of(float corner_color) {
	return int(corner_color * 255.0 + 0.5);
}
