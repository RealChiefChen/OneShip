// What the parts of the ion map have in common, see stations/comms/ion_map.gd. All lengths are measured in the
// units of the map.

#include "res://assets/shaders/storm_shape.gdshaderinc"

// The middle of each storm as seen from the ship: to starboard, up and astern. And what makes its shape.
uniform vec3 storms[2];
uniform vec3 looks[2];
uniform int storm_count = 0;
uniform float storm_radius = 0.3333;
uniform float doubles_every = 0.03333;
uniform float calms_every = 0.02667;
// The time of the mission, so that everybody has the same waves, and how the ship is turned in the world, because
// storms do not turn with it.
uniform float clock = 0.0;
uniform mat3 into_world = mat3(1.0);

// How high the waves are at most, as a share of the radius. The same as in IonStorms.
const float WAVES = 0.066;

// How far it is from a point of the map to the edge of a storm. Below zero the point is inside. The same as
// IonStorms.gap(), so the edge on the map is where the fog really closes in.
float to_edge(vec3 point, int i) {
	vec3 off = point - storms[i];
	float away = length(off);
	vec3 way = into_world * (off / max(away, 0.00001));
	float calm = away - storm_radius * storm_bumps(way, looks[i]);
	return calm - storm_radius * storm_waves(way, looks[i], clock) * exp2(-max(calm - storm_radius * WAVES, 0.0) / calms_every);
}

// One color from dark to light, so that it only says how much there is.
const vec3 RAMP[5] = vec3[5](vec3(0.012, 0.016, 0.026), vec3(0.085, 0.060, 0.200), vec3(0.265, 0.180, 0.560), vec3(0.545, 0.430, 0.930), vec3(0.880, 0.830, 1.000));

// Dark shades are hard to tell apart, so small amounts get more of them: pass the square root. The
// scale next to the map is the same.
vec3 color_of(float share) {
	float at = clamp(share, 0.0, 1.0) * 4.0;
	int step_below = min(int(at), 3);
	return mix(RAMP[step_below], RAMP[step_below + 1], at - float(step_below));
}
