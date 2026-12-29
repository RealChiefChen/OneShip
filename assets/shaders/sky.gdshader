shader_type sky;
// Stars, colored gas, a planet and the sun, behind the menus. During a mission
// there is fog instead: see space_fog.gdshader and fog_sky.gdshader.
//
// The gas is slow to compute, so it is drawn once into the sky's cubemap and
// read back from there. Stars are drawn at full resolution every frame.

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 near_color : source_color = vec3(0.10, 0.20, 0.42);
uniform vec3 far_color : source_color = vec3(0.05, 0.32, 0.36);
uniform vec3 planet_color : source_color = vec3(0.36, 0.55, 0.72);
uniform vec3 planet_direction = vec3(0.45, 0.05, -0.9);
uniform float planet_size = 0.24;
uniform vec3 offset = vec3(0.0);

float fbm(vec3 p) {
	float total = 0.0;
	float weight = 0.5;
	for (int i = 0; i < 5; i++) {
		total += noise(p) * weight;
		p = p * 2.03 + 17.1;
		weight *= 0.5;
	}
	return total;
}

vec3 gas(vec3 dir) {
	float shape = fbm(dir * 1.7 + offset);
	float detail = fbm(dir * 3.6 - offset + shape * 2.4);
	float cloud = smoothstep(0.40, 0.95, shape * 0.55 + detail * 0.65);
	float other = smoothstep(0.42, 0.90, fbm(dir * 2.3 + offset.zxy + 9.0));
	return vec3(0.0045, 0.006, 0.011) + from_picker(near_color) * cloud * 0.42 + from_picker(far_color) * other * 0.30;
}

float stars(vec3 dir, float grid, float amount, float size) {
	vec3 p = dir * grid;
	vec3 cell = floor(p);
	float pick = hash(cell + 3.7);
	if (pick < 1.0 - amount) {
		return 0.0;
	}
	vec3 center = cell + 0.5 + (vec3(hash(cell + 11.0), hash(cell + 23.0), hash(cell + 37.0)) - 0.5) * 0.5;
	float bright = fract(pick * 791.3);
	return smoothstep(size, 0.0, distance(p, center)) * (0.25 + 0.75 * bright * bright);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	if (AT_CUBEMAP_PASS) {
		COLOR = to_albedo(gas(dir));
	} else {
		vec3 color = from_picker(texture(RADIANCE, dir).rgb);
		if (color.b < 0.002) {
			color = gas(dir);  // older versions of Godot leave the cubemap empty
		}
		color += vec3(0.85, 0.92, 1.0) * stars(dir, 95.0, 0.055, 0.20);
		color += vec3(1.0, 0.94, 0.86) * stars(dir, 46.0, 0.020, 0.13) * 1.6;

		vec3 sun = LIGHT0_DIRECTION;
		vec3 center = normalize(planet_direction);
		vec3 surface = from_picker(planet_color);
		float angle = acos(clamp(dot(dir, center), -1.0, 1.0));
		if (angle < planet_size) {
			vec3 right = normalize(cross(center, vec3(0.1, 1.0, 0.0)));
			vec3 up = cross(right, center);
			vec2 disc = vec2(dot(dir, right), dot(dir, up)) / sin(planet_size);
			vec3 normal = normalize(right * disc.x + up * disc.y - center * sqrt(max(0.0, 1.0 - dot(disc, disc))));
			float latitude = dot(normal, up);
			float swirl = noise(vec3(dot(normal, right) * 2.0, latitude * 9.0, 4.0)) * 0.10;
			float bands = noise(vec3(1.0, (latitude + swirl) * 13.0, 2.0)) * 0.6 + noise(vec3(3.0, (latitude + swirl) * 31.0, 5.0)) * 0.4;
			float lit = smoothstep(-0.08, 0.75, dot(normal, sun));
			vec3 ground = surface * (0.45 + 0.75 * bands);
			float rim = pow(clamp(1.0 - dot(normal, -dir), 0.0, 1.0), 3.0);
			color = ground * lit * 0.85 + surface * rim * (0.05 + 0.9 * lit);
		} else {
			float halo = exp(-(angle - planet_size) * 34.0);
			vec3 edge = normalize(dir - center * dot(dir, center));
			color += surface * halo * 0.40 * smoothstep(-0.4, 0.9, dot(edge, sun));
		}

		if (LIGHT0_ENABLED) {
			float toward = max(dot(dir, sun), 0.0);
			color += LIGHT0_COLOR * (smoothstep(0.9993, 0.9997, toward) * 6.0 + pow(toward, 900.0) * 0.9 + pow(toward, 60.0) * 0.12);
		}
		// A little noise hides the steps between very dark shades.
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		COLOR = to_albedo(max(color + (grain - 0.5) * 0.016 * sqrt(max(color, vec3(0.001))), vec3(0.0)));
	}
}
