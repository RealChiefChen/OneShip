// Colors in this project's shaders are written the way they look on the screen.
// The Compatibility renderer takes them like that. Forward+ and Mobile work with
// linear light, so there they are converted on the way in and out. That way the
// game looks the same whichever renderer you choose.
//
// The parameters have long names on purpose: Godot 4.4 mixes them up with a
// uniform of the same name.

// Use this on every color that comes from a uniform marked source_color.
vec3 from_picker(vec3 picked_color) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return picked_color;
#else
	return max(1.055 * pow(max(picked_color, vec3(0.0)), vec3(0.4166667)) - 0.055, vec3(0.0));
#endif
}

// Use this on the finished color, just before it goes into ALBEDO.
vec3 to_albedo(vec3 screen_color) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return screen_color;
#else
	return screen_color * (screen_color * (screen_color * 0.305306 + 0.682171) + 0.012523);
#endif
}
