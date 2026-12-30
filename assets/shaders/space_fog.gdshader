shader_type spatial;
// The fog around the ship. The farther away something is, the blurrier it gets. That takes many
// looks at the picture for each pixel, so it is only done where there is something. Everywhere
// else there is nothing but the fog itself.
//
// Every point of the picture is spread over a circle, which is tiny where the fog begins and
// large where it ends. So there is no line between what is sharp and what is blurry. A pixel
// gets its color from all the circles that it is in.
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#define FIND_THINGS
#include "res://assets/shaders/space_fog.gdshaderinc"

// How many points are averaged where something can be seen in the fog.
uniform int points : hint_range(8, 64) = 40;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// How many of them are only there to find out what is around a pixel.
const int FIRST = 8;
// The points lie on a spiral. Each one is this much farther around it.
const mat2 TURN = mat2(vec2(-0.7373688, 0.6754903), vec2(-0.6754903, -0.7373688));

// How large the circle of something at this distance is, in pixels. It is never smaller than what
// edges need to look smooth. What is closer than the fog has none, because it is not part of this.
float circle(float meters, float widest) {
	return meters < FOG_START * 0.98 ? 0.0 : max(widest * fog_blur(meters), 0.8);
}

void fragment() {
	float grain = grain_at(FRAGCOORD.xy);
	ALBEDO = to_albedo(with_grain(clouds, grain));
	if (occupied > 0.0) {
		vec2 lens = vec2(INV_PROJECTION_MATRIX[2].w, INV_PROJECTION_MATRIX[3].w);
		vec2 on_ray = 2.0 * vec2(INV_PROJECTION_MATRIX[0].x, INV_PROJECTION_MATRIX[1].y);
		float widest = blur_size * VIEWPORT_SIZE.y;
		vec2 spoke = vec2(cos(grain * 6.28318), sin(grain * 6.28318));
		float meters = meters_away(ray, texture(depth_texture, SCREEN_UV).x, lens);
		if (meters < FOG_START * 0.98) {
			// The edge of something closer, and this is the half behind it. Go by what is next to it.
			for (int i = 0; i < 4; i++) {
				vec2 aside = vec2(float((i & 1) * 2 - 1), float((i >> 1) * 2 - 1)) / VIEWPORT_SIZE;
				meters = max(meters, meters_away(ray, texture(depth_texture, SCREEN_UV + aside).x, lens));
			}
		}

		float reach = 0.0;
		if (meters < FOG_END) {
			reach = circle(meters, widest);
		} else {
			// There is nothing here. Is there anything around, and how large are its circles?
			for (int i = 0; i < FIRST; i++) {
				float share = (float(i) + 0.5) / float(FIRST);
				vec2 aside = spoke * share * sqrt(share) * widest / VIEWPORT_SIZE;
				spoke = TURN * spoke;
				float away = meters_away(ray + aside * on_ray, texture(depth_texture, SCREEN_UV + aside).x, lens);
				reach = max(reach, away < FOG_END ? circle(away, widest) : 0.0);
			}
		}

		if (reach > 0.0) {
			// A small circle does not need as many points.
			int count = clamp(int(reach * 3.0) + 4, 6, points - FIRST);
			vec3 light = vec3(0.0);
			float solid = 0.0;
			float total = 0.0;
			for (int i = 0; i < count; i++) {
				float share = (float(i) + 0.5) / float(count);
				float far = share * reach;
				vec2 aside = spoke * far / VIEWPORT_SIZE;
				spoke = TURN * spoke;
				float away = meters_away(ray + aside * on_ray, texture(depth_texture, SCREEN_UV + aside).x, lens);
				// What is closer has a smaller circle, so it only counts next to itself, but more. That
				// is why sharp things keep their edges in front of blurry ones.
				float own = min(circle(away, widest), reach);
				float counts = share * reach * reach / max(own * own, 0.5) * clamp(own - far + 0.5, 0.0, 1.0) * step(0.1, own);
				float clear = fog_clear(away) * counts;
				if (clear > 0.0) {
					light += texture(screen_texture, SCREEN_UV + aside).rgb * clear;
				}
				solid += clear;
				total += counts;
			}
			total = max(total, 0.0001);
			ALBEDO = ALBEDO * (1.0 - solid / total) + light / total;
		}
	}
}
