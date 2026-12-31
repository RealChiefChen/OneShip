// The lamps of the space bar, for everything in it. See bar/bar_plan.gd and tools/build_bar.py.
//
// Lamps are lines that glow, with some thickness, or whole rings. The room has their light painted on
// already and only needs the reflections. Whoever moves around in it is lit by them here.

const int MOST_LAMPS = 32;
const int MOST_RINGS = 8;

uniform vec4 lamp_from[32];    // where it starts, and its thickness
uniform vec4 lamp_to[32];      // where it ends, and what it does
uniform vec3 lamp_light[32];
uniform int lamp_count = 0;
uniform vec4 ring_at[8];       // its middle and its radius
uniform vec4 ring_light[8];    // its color, and what it does
uniform int ring_count = 0;

// The time of the music, in beats.
global uniform float bar_beat;

vec3 rainbow(float turn) {
	return 0.5 + 0.5 * cos(TAU * (turn + vec3(0.0, 0.33, 0.67)));
}

// How a lamp changes with the music. 0 is always the same, 1 pulses, 2 goes through all colors, 3 blinks, 4 is
// a key that somebody plays. `which` makes a difference between those that do the same.
vec3 dance(vec3 light, float does, float which) {
	if (does < 0.5) {
		return light;
	}
	float beat = fract(bar_beat);
	float hit = exp(-4.0 * beat);
	if (does < 1.5) {
		float turn = floor(bar_beat / 4.0) * 0.37 + which * 0.21;
		vec3 other = rainbow(turn) * max(light.r, max(light.g, light.b));
		return mix(light, other, 0.6) * (0.45 + 0.75 * hit);
	}
	if (does < 2.5) {
		return rainbow(bar_beat * 0.03 + which * 0.17) * dot(light, vec3(0.45)) * (0.7 + 0.4 * hit);
	}
	if (does < 3.5) {
		return light * (0.35 + 0.65 * smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(bar_beat * 0.7 + which * 40.0)));
	}
	return light * (0.25 + 1.2 * step(0.86, fract(sin(floor(bar_beat * 2.0) * 12.9 + floor(which * 28.0) * 78.2) * 43758.5)));
}

vec3 closest_on_ring(vec4 ring, vec3 place) {
	vec2 out_ = place.xz - ring.xz;
	out_ = length(out_) > 0.001 ? normalize(out_) : vec2(1.0, 0.0);
	return vec3(ring.x + out_.x * ring.w, ring.y, ring.z + out_.y * ring.w);
}

// How much light gets to something that is not part of the room.
vec3 light_at(vec3 place, vec3 normal) {
	float up = 0.5 + 0.5 * normal.y;
	vec3 total = mix(vec3(0.13, 0.075, 0.115), vec3(0.085, 0.080, 0.140), up);
	for (int i = 0; i < min(lamp_count, MOST_LAMPS); i++) {
		vec3 way = lamp_to[i].xyz - lamp_from[i].xyz;
		float along = clamp(dot(place - lamp_from[i].xyz, way) / max(dot(way, way), 0.0001), 0.0, 1.0);
		vec3 to = lamp_from[i].xyz + way * along - place;
		float away = dot(to, to);
		// Long ones are weaker at each point.
		float spread = away + 0.5 * length(way) * sqrt(away) + 0.10;
		float facing = max((dot(to, normal) / sqrt(away + 0.0001) + 0.35) / 1.35, 0.0);
		total += dance(lamp_light[i], lamp_to[i].w, float(i)) * facing * facing / spread;
	}
	for (int i = 0; i < min(ring_count, MOST_RINGS); i++) {
		vec3 to = closest_on_ring(ring_at[i], place) - place;
		float away = dot(to, to);
		float spread = away + 1.6 * ring_at[i].w * sqrt(away) + 0.10;
		float facing = max((dot(to, normal) / sqrt(away + 0.0001) + 0.35) / 1.35, 0.0);
		total += dance(ring_light[i].rgb, ring_light[i].w, float(i)) * facing * facing / spread;
	}
	return total;
}

// How brightly a lamp shows in something that reflects, where `miss` is how far the reflection passes by it.
float glint(float miss, float thick, float far, float rough) {
	float wide = thick + rough * far + 0.004;
	float share = miss / wide;
	return exp(-share * share) * thick / wide * 16.0;
}

// The lamps as seen in a surface. `rough` is how much a reflection widens with every meter.
vec3 reflections(vec3 place, vec3 way, float rough, int most) {
	vec3 total = vec3(0.0);
	for (int i = 0; i < min(min(lamp_count, most), MOST_LAMPS); i++) {
		// Where the line of the reflection and the lamp come closest to each other.
		vec3 from = lamp_from[i].xyz - place;
		vec3 line = lamp_to[i].xyz - lamp_from[i].xyz;
		float b = dot(way, line);
		float c = dot(line, line);
		float d = dot(way, from);
		float e = dot(line, from);
		float bottom = c - b * b;
		float along = bottom > 0.0001 ? clamp((b * d - e) / bottom, 0.0, 1.0) : 0.0;
		vec3 spot = from + line * along;
		float far = dot(way, spot);
		if (far > 0.0) {
			float strength = glint(length(spot - way * far), max(lamp_from[i].w, 0.02), far, rough);
			total += dance(lamp_light[i], lamp_to[i].w, float(i)) * strength / (1.0 + 0.4 * length(line));
		}
	}
	for (int i = 0; i < min(ring_count, MOST_RINGS); i++) {
		// Where the reflection goes through the plane of the ring, and how far from the ring that is.
		float rise = ring_at[i].y - place.y;
		if (rise * way.y > 0.0) {
			float far = rise / way.y;
			vec2 hit = place.xz + way.xz * far - ring_at[i].xz;
			// Seen at a flat angle, that is not as far as it seems.
			float miss = abs(length(hit) - ring_at[i].w) * mix(1.0, abs(way.y), abs(dot(normalize(hit + 0.0001), normalize(way.xz + 0.0001))));
			total += dance(ring_light[i].rgb, ring_light[i].w, float(i)) * glint(miss, 0.03, min(far, 30.0), rough) * 0.22;
		}
	}
	return total;
}

// From linear light to what is on the screen: bright colors get lighter instead of just stopping.
vec3 as_seen(vec3 light) {
	light *= 1.35;
	vec3 mapped = (light * (2.51 * light + 0.03)) / (light * (2.43 * light + 0.59) + 0.14);
	return pow(clamp(mapped, 0.0, 1.0), vec3(1.0 / 2.2));
}
