shader_type canvas_item;
// How much space is ionized around the ship, as seen from above. The lighter, the more. It is the
// same sum as in IonStorms.ionization_at(): one inside of a storm, and half as much with every
// step away from its edge. Every line is where it has halved once more.

// The middle of each storm as seen from the ship: to starboard, astern and up, in kilometers.
uniform vec3 storms[3];
uniform int storm_count = 0;
uniform float storm_radius = 10000.0;
uniform float doubles_every = 1000.0;
// The size of the map in pixels, where the ship is on it, and how many kilometers a pixel is wide.
uniform vec2 map_size = vec2(400.0, 300.0);
uniform vec2 ship = vec2(200.0, 150.0);
uniform float km_per_pixel = 60.0;

// One color from dark to light, so that it only says how much there is.
const vec3 RAMP[5] = vec3[5](vec3(0.012, 0.016, 0.026), vec3(0.085, 0.060, 0.200), vec3(0.265, 0.180, 0.560), vec3(0.545, 0.430, 0.930), vec3(0.880, 0.830, 1.000));

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 color_of(float share) {
	float at = clamp(share, 0.0, 1.0) * 4.0;
	int step_below = min(int(at), 3);
	return mix(RAMP[step_below], RAMP[step_below + 1], at - float(step_below));
}

void fragment() {
	vec2 pixel = UV * map_size;
	vec2 at = (pixel - ship) * km_per_pixel;
	float edge = 1000000.0;
	vec2 middle = vec2(0.0);
	for (int i = 0; i < storm_count; i++) {
		float away = length(vec3(at - storms[i].xy, storms[i].z)) - storm_radius;
		if (away < edge) {
			edge = away;
			middle = storms[i].xy;
		}
	}
	float amount = exp2(-max(edge, 0.0) / doubles_every);
	// Dark shades are hard to tell apart, so small amounts get more of them. The scale next to the
	// map is the same.
	vec3 color = color_of(sqrt(amount));
	if (edge < 0.0) {
		// Inside it is all the same. It only churns, so that it does not look like a flat disc.
		vec2 drift = (at - middle) / 2600.0;
		float churn = 0.0;
		float size = 0.52;
		for (int i = 0; i < 4; i++) {
			churn += size * noise(drift + TIME * 0.05 * (float(i) - 1.4));
			// Every layer is turned a little, so that nobody can see the squares that it is made of.
			drift = mat2(vec2(1.25, 1.62), vec2(-1.62, 1.25)) * drift + 7.3;
			size *= 0.5;
		}
		color *= 0.50 + 0.52 * smoothstep(0.20, 0.80, churn);
	} else {
		float steps = edge / doubles_every;
		float to_line = abs(fract(steps + 0.5) - 0.5) * doubles_every / km_per_pixel;
		float line = smoothstep(1.1, 0.3, to_line) * step(0.5, steps) * step(steps, 6.5);
		color += vec3(0.20, 0.17, 0.32) * line * (0.35 + 0.65 * sqrt(amount));
	}
	// The edge of the storm itself.
	color = mix(color, vec3(0.97, 0.95, 1.0), smoothstep(1.6, 0.6, abs(edge) / km_per_pixel) * 0.9);
	COLOR = vec4(color, 1.0);
}
