shader_type spatial;
// The fog around the ship, drawn over the finished 3D picture.
//
// Everything within FOG_START is left alone. Beyond it things turn very blurry
// and fade away, and past FOG_END only the fog itself is left: no asteroids, no
// gate, not even stars. The distances are in fog.gdshaderinc.
//
// To use it, put world/space_fog.tscn inside a camera.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 near_color : source_color = vec3(0.27, 0.36, 0.60);
uniform vec3 far_color : source_color = vec3(0.16, 0.44, 0.50);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 offset = vec3(0.0);
// Radius of the blur, as a share of the picture's height.
uniform float blur_size : hint_range(0.0, 0.1) = 0.034;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

const int FIRST_TAPS = 8;
const int MORE_TAPS = 28;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// Godot 4.4 can only read the depth texture inside fragment(), so the value is
// passed in.
vec3 view_position(vec2 uv, float depth, mat4 unproject) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 view = unproject * vec4(ndc, 1.0);
	return view.xyz / view.w;
}

// Slow, soft clouds. They depend only on the direction, so distant things fade
// into exactly the same color as the empty fog behind them.
vec3 fog_color(vec3 dir) {
	vec3 drift = offset + vec3(TIME * 0.006, 0.0, TIME * 0.004);
	vec3 p = dir * 1.7 + drift;
	p += (vec3(noise(p + 3.1), noise(p + 17.7), noise(p + 31.3)) - 0.5) * 1.5;
	float clouds = noise(p) * 0.52 + noise(p * 2.3 + 11.0) * 0.30 + noise(p * 5.1 + 5.0) * 0.18;
	float blend = noise(p.zxy * 0.9 + 23.0);
	vec3 color = mix(from_picker(near_color), from_picker(far_color), smoothstep(0.30, 0.70, blend)) * (0.20 + 0.46 * smoothstep(0.22, 0.80, clouds));
	// The sun cannot be seen through this, but the fog is brighter on its side.
	float toward = max(dot(dir, sun_direction), 0.0);
	return color + from_picker(sun_color) * (pow(toward, 4.0) * 0.10 + pow(toward, 24.0) * 0.18);
}

void fragment() {
	vec3 here = view_position(SCREEN_UV, texture(depth_texture, SCREEN_UV).x, INV_PROJECTION_MATRIX);
	float meters = length(here);
	if (meters < FOG_START) {
		discard;
	}
	vec3 fog = fog_color(normalize((INV_VIEW_MATRIX * vec4(here, 0.0)).xyz));
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));

	// Average what is around this point, but only things that are in the fog
	// too, so that nearby objects keep their crisp edges.
	float reach = blur_size * smoothstep(FOG_START, FOG_START + 160.0, meters);
	vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
	vec3 light = vec3(0.0);
	float solid = 0.0;
	float total = 0.0;
	for (int i = 0; i < FIRST_TAPS + MORE_TAPS; i++) {
		if (i == FIRST_TAPS && solid <= 0.0) {
			break;  // nothing but fog around here, which is most of the picture
		}
		// The first few points already cover the whole circle.
		float k = i < FIRST_TAPS ? (float(i) + 0.5) / float(FIRST_TAPS) : (float(i - FIRST_TAPS) + 0.5) / float(MORE_TAPS);
		float angle = float(i) * 2.39996 + grain * 6.28318;
		vec2 uv = SCREEN_UV + vec2(cos(angle), sin(angle)) * sqrt(k) * reach * aspect;
		float away = length(view_position(uv, texture(depth_texture, uv).x, INV_PROJECTION_MATRIX));
		float counts = smoothstep(FOG_START * 0.96, FOG_START * 1.02, away);
		float clear = fog_clear(away) * counts;
		light += texture(screen_texture, uv).rgb * clear;
		solid += clear;
		total += counts;
	}
	total = max(total, 0.001);
	// A little noise hides the steps between dark shades.
	fog = max(fog + (grain - 0.5) * 0.016 * sqrt(max(fog, vec3(0.001))), vec3(0.0));
	ALBEDO = to_albedo(fog) * (1.0 - solid / total) + light / total;
}
