shader_type spatial;
// What the Pilot sees during a jump. The walls of a tunnel close around the ship, until the place that it leaves
// is only a hole far ahead. Then that is gone, too, and light rushes past. In the end the tunnel opens up
// again, and through the hole one can see the new place. See stations/pilot/jump_tunnel.gd.
//
// It covers whatever is farther away than NEAREST, so the cockpit and the bow of the ship are in front of it.
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

const float NEAREST = 45.0;

// How wide the hole ahead is, as the tangent of the angle from the middle. Below zero there is none.
uniform float hole = 3.0;
// How far the walls have rushed past, and how much of their light there is, from 0 to 1.
uniform float travel = 0.0;
uniform float light : hint_range(0.0, 1.0) = 1.0;
// From 0 to 1 everything turns white.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 deep : source_color = vec3(0.16, 0.10, 0.62);
uniform vec3 bright : source_color = vec3(0.42, 0.62, 1.0);

// The way from the camera through this point of the picture is (ray, -1).
varying vec2 ray;

void vertex() {
	ray = VERTEX.xy / vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	vec4 begin = PROJECTION_MATRIX * vec4(0.0, 0.0, -NEAREST / length(vec3(ray, 1.0)), 1.0);
	POSITION = vec4(VERTEX.xy, begin.z / begin.w, 1.0);
}

// A pattern on the wall of the tunnel: so many times around it, and so long.
float wall(float around, float depth, float times, float along, float speed) {
	return noise(vec3(vec2(cos(around), sin(around)) * times, depth * along + travel * speed));
}

void fragment() {
	float off = length(ray);
	// The edge of the hole is not quite round, and it shivers.
	float angle = atan(ray.y, ray.x);
	float rough = (wall(angle, 0.0, 2.2, 0.0, 0.9) - 0.5) * 0.34 + (wall(angle, 3.0, 6.0, 0.0, 1.7) - 0.5) * 0.14;
	float edge = off - hole * (1.0 + rough);
	float cover = smoothstep(-0.02, 0.05 + 0.20 * max(hole, 0.0), edge);

	// How far ahead the wall is that one sees here. It is twisted, and the twist moves on.
	float depth = 1.0 / max(off, 0.03);
	float around = angle + depth * 0.16 + travel * 0.05;
	float fine = smoothstep(0.05, 0.30, off);  // far ahead everything is too small to see
	float clouds = mix(0.5, wall(around, depth, 1.5, 0.55, 0.55) * 0.55 + wall(around + 2.0, depth, 3.4, 1.1, 0.95) * 0.45, fine);
	float threads = wall(around, depth, 17.0, 0.16, 0.62) * 0.6 + wall(around * 1.0, depth, 31.0, 0.24, 1.05) * 0.4;
	threads = pow(smoothstep(0.50, 0.92, threads), 1.6) * fine;
	float bands = pow(0.5 + 0.5 * sin(depth * 3.1 + travel * 2.3 + clouds * 5.0), 6.0) * smoothstep(0.25, 0.9, off);

	vec3 shade = from_picker(deep);
	vec3 glow = from_picker(bright);
	vec3 color = shade * (0.10 + 1.15 * smoothstep(0.25, 0.80, clouds));
	color += glow * (0.85 * pow(clouds, 3.5) * 2.2 + 0.20 * bands);
	color += mix(glow, vec3(1.0), 0.65) * threads * 1.25;
	// The light at the end, as long as there is no hole.
	color += mix(glow, vec3(1.0), 0.6) * exp(-off * 5.5) * 1.3 * smoothstep(0.25, -0.05, hole);
	color *= mix(0.25, 1.0, light);
	// The rim of the hole.
	float rim = exp(-abs(edge) * mix(26.0, 9.0, clamp(hole, 0.0, 1.0)));
	color += mix(glow, vec3(1.0), 0.5) * rim * 1.1;
	// Before the walls are here, some light already rushes past.
	float early = threads * light * 0.9 + rim * 0.5;
	ALBEDO = to_albedo(mix(color, mix(glow, vec3(1.0), 0.8), flash));
	ALPHA = clamp(max(max(cover, early), flash), 0.0, 1.0);
}
