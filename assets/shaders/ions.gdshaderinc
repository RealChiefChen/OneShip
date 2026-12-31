// What the parts of the ion map have in common, see stations/comms/ion_map.gd. All lengths are measured in the
// units of the map.

// The middle of each storm as seen from the ship: to starboard, up and astern.
uniform vec3 storms[3];
uniform int storm_count = 0;
uniform float storm_radius = 0.8333;
uniform float doubles_every = 0.08333;

// One color from dark to light, so that it only says how much there is.
const vec3 RAMP[5] = vec3[5](vec3(0.012, 0.016, 0.026), vec3(0.085, 0.060, 0.200), vec3(0.265, 0.180, 0.560), vec3(0.545, 0.430, 0.930), vec3(0.880, 0.830, 1.000));

// Dark shades are hard to tell apart, so small amounts get more of them: pass the square root. The
// scale next to the map is the same.
vec3 color_of(float share) {
	float at = clamp(share, 0.0, 1.0) * 4.0;
	int step_below = min(int(at), 3);
	return mix(RAMP[step_below], RAMP[step_below + 1], at - float(step_below));
}
