shader_type spatial;
// The fog around the ship, without the blur. Distant things only fade away in it. That
// is a lot less work: the finished picture does not have to be copied and read again.
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/space_fog.gdshaderinc"

void fragment() {
	vec2 lens = vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w);
	float meters = meters_away(ray, texture(depth_texture, SCREEN_UV).x, lens);
	if (meters < FOG_START) {
		// The edge of something closer, and this is the half behind it. Go by what is next to it.
		for (int i = 0; i < 4; i++) {
			vec2 aside = vec2(float((i & 1) * 2 - 1), float((i >> 1) * 2 - 1)) / VIEWPORT_SIZE;
			meters = max(meters, meters_away(ray, texture(depth_texture, SCREEN_UV + aside).x, lens));
		}
	}
	ALBEDO = to_albedo(with_grain(clouds, grain_at(FRAGCOORD.xy)));
	ALPHA = fog_amount(meters);
}
