shader_type spatial;
// The core of a drone nest. It glows blue while everybody is calm, and like embers when somebody has
// shot at the nest or at one of its drones. Bands of light run over it, as if it was thinking.
render_mode unshaded;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

// 0 is calm and 1 is angry.
uniform float rage : hint_range(0.0, 1.0) = 0.0;

varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	float pace = mix(0.35, 1.6, rage);
	float flow = noise(local * 5.0 + vec3(0.0, TIME * pace, TIME * pace * 0.6)) * 0.6;
	flow += noise(local * 12.0 - vec3(TIME * pace * 1.3, 0.0, 0.0)) * 0.4;
	vec3 deep = mix(vec3(0.02, 0.16, 0.30), vec3(0.36, 0.05, 0.01), rage);
	vec3 bright = mix(vec3(0.45, 0.95, 1.0), vec3(1.0, 0.62, 0.22), rage);
	vec3 color = mix(deep, bright, smoothstep(0.25, 0.80, flow));
	// Cells, and light that jumps from one to the next.
	vec2 at = vec2(atan(local.z, local.x) * 3.8197, local.y * 9.0);
	at.x += 0.5 * mod(floor(at.y), 2.0);
	vec2 cell = floor(at);
	vec2 inside = abs(fract(at) - 0.5);
	float seam = smoothstep(0.40, 0.48, max(inside.x, inside.y));
	float lit = step(0.72, hash(vec3(cell, floor(TIME * mix(2.0, 9.0, rage)))));
	color = mix(color * (0.75 + 0.9 * lit), deep * 0.35, seam);
	float pulse = 0.85 + 0.15 * sin(TIME * mix(1.8, 9.0, rage));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = to_albedo(color * pulse * (1.0 + 0.7 * pow(1.0 - facing, 2.0)));
}
