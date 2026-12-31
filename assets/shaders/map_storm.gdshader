shader_type spatial;
// The body of an ion storm on the ion map: a ball of clouds. Whatever reaches out of the map is cut off.
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.74, 0.68, 1.0);

varying vec3 place;
varying vec3 spot;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	spot = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(place);
	if (away > 1.0) {
		discard;
	}
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, 2.2);
	vec3 drift = spot * 3.2 + vec3(0.0, TIME * 0.03, TIME * 0.02);
	float clouds = 0.6 * noise(drift) + 0.4 * noise(drift * 2.3 + 5.0);
	// The far side of it is darker than the near one.
	float side = FRONT_FACING ? 1.0 : 0.4;
	float cut = smoothstep(0.985, 1.0, away) * 0.5;
	ALBEDO = to_albedo(from_picker(tint) * mix(0.55, 1.0, max(rim, cut)));
	ALPHA = clamp((0.10 + 0.24 * smoothstep(0.40, 0.75, clouds) + 0.60 * rim) * side + cut, 0.0, 1.0);
}
