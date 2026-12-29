shader_type spatial;
// The fog around the ship, without the blur. Distant things only fade away in it. That
// is a lot less work: the finished picture does not have to be copied and read again.
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/space_fog.gdshaderinc"

void fragment() {
	vec2 lens = vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w);
	float amount = fog_amount(meters_away(ray, texture(depth_texture, SCREEN_UV).x, lens));
	if (amount <= 0.0) {
		discard;
	}
	ALBEDO = to_albedo(with_grain(clouds, grain_at(FRAGCOORD.xy)));
	ALPHA = amount;
}
