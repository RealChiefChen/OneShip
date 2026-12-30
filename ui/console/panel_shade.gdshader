shader_type spatial;
// Soft shadows where something stands on a control panel. The alpha value of a corner says how
// dark it is there. These are there whatever the settings for shadows are.
render_mode unshaded, depth_draw_never, shadows_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = COLOR.a;
}
