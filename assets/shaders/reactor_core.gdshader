shader_type spatial;
// The reactor's ball of plasma. Blue when cool, violet as it warms up, orange
// when it is dangerously hot.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform float heat : hint_range(0.0, 1.0) = 0.2;
uniform float output : hint_range(0.0, 1.5) = 1.0;

varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
	float bulge = noise(local * 3.0 + TIME * 0.8) - 0.5;
	VERTEX *= 1.0 + bulge * 0.10 * output;
}

void fragment() {
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float flow = noise(local * 4.0 + vec3(0.0, TIME * 0.5, TIME * 0.3));
	flow = flow * 0.6 + noise(local * 9.0 - vec3(TIME * 0.7, 0.0, 0.0)) * 0.4;
	vec3 cool = mix(vec3(0.06, 0.16, 0.42), vec3(0.35, 0.80, 1.0), flow);
	vec3 hot = mix(vec3(0.55, 0.08, 0.02), vec3(1.0, 0.72, 0.32), flow);
	vec3 warm = mix(vec3(0.20, 0.07, 0.42), vec3(0.82, 0.52, 1.0), flow);
	vec3 plasma = mix(mix(cool, warm, smoothstep(0.35, 0.65, heat)), hot, smoothstep(0.62, 0.92, heat));
	float rim = pow(clamp(1.0 - facing, 0.0, 1.0), 2.2);
	ALBEDO = to_albedo(plasma * (0.35 + 1.15 * output * flow) + plasma * rim * 1.2 * output);
	// Setting ALPHA draws this after solid objects. Without it, the wobbling surface
	// can disagree with the depth drawn beforehand, which shows as dark specks.
	ALPHA = 1.0;
}
