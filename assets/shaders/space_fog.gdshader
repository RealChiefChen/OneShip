shader_type spatial;
// The fog around the ship. Distant things turn very blurry in it. That takes many looks at
// the picture for each pixel, so it is only done where there is something. Everywhere else
// there is nothing but the fog itself.
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#define FIND_THINGS
#include "res://assets/shaders/space_fog.gdshaderinc"

// How many points are averaged where something can be seen in the fog.
uniform int points : hint_range(8, 64) = 36;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

const int FIRST = 8;

void fragment() {
	float grain = grain_at(FRAGCOORD.xy);
	ALBEDO = to_albedo(with_grain(clouds, grain));
	if (occupied > 0.0) {
		vec2 lens = vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w);
		float meters = meters_away(ray, texture(depth_texture, SCREEN_UV).x, lens);
		// The edge of something closer, and this is the half behind it. Distances are not exact,
		// so a wall right where the fog begins can seem to be a little closer too. It stays sharp.
		if (meters < FOG_START * 0.98) {
			meters = FOG_END;
		}

		// Average what is around this point, but only things that are in the fog
		// too, so that nearby objects keep their crisp edges.
		float reach = blur_size * smoothstep(FOG_START, FOG_START + 160.0, meters);
		vec2 on_screen = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * reach;
		vec2 on_ray = on_screen * 2.0 * vec2(INV_PROJECTION_MATRIX[0].x, INV_PROJECTION_MATRIX[1].y);
		// The points lie on a spiral. Each one is this much farther around it.
		const mat2 TURN = mat2(vec2(-0.7373688, 0.6754903), vec2(-0.6754903, -0.7373688));
		vec2 spoke = vec2(cos(grain * 6.28318), sin(grain * 6.28318));
		vec3 light = vec3(0.0);
		float solid = 0.0;
		float total = 0.0;
		for (int i = 0; i < points; i++) {
			if (i == FIRST && solid <= 0.0) {
				break;  // nothing but fog around here
			}
			// The first few points already cover the whole circle.
			float k = i < FIRST ? (float(i) + 0.5) / float(FIRST) : (float(i - FIRST) + 0.5) / float(points - FIRST);
			vec2 aside = spoke * sqrt(k);
			spoke = TURN * spoke;
			vec2 uv = SCREEN_UV + aside * on_screen;
			float away = meters_away(ray + aside * on_ray, texture(depth_texture, uv).x, lens);
			float counts = smoothstep(BLUR_START, FOG_START * 1.02, away);
			float clear = fog_clear(away) * counts;
			if (clear > 0.0) {
				light += texture(screen_texture, uv).rgb * clear;
			}
			solid += clear;
			total += counts;
		}
		total = max(total, 0.001);
		ALBEDO = ALBEDO * (1.0 - solid / total) + light / total;
	}
}
