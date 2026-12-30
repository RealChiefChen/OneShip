shader_type spatial;
// The skin of the kraken: wet and dark, with spots that glow. They are blue while it is calm
// and red when it is angry. See kraken.gdshaderinc for its shape.
render_mode diffuse_burley;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/kraken.gdshaderinc"

// 0 is calm and 1 is angry.
uniform float rage : hint_range(0.0, 1.0) = 0.0;
// From 0 to 1 it falls apart into embers.
uniform float decay : hint_range(0.0, 1.0) = 0.0;

const vec3 CALM_GLOW = vec3(0.10, 0.80, 0.86);
const vec3 ANGRY_GLOW = vec3(1.0, 0.17, 0.05);

// A place on the skin that moves along with it.
varying vec3 spot;

void vertex() {
	if (is_arms) {
		spot = vec3(cos(UV.x * TAU) * VERTEX.x, sin(UV.x * TAU) * VERTEX.x, UV.y * 620.0 + COLOR.r * 255.0 * 71.0);
		bend_arm(VERTEX, NORMAL, UV, COLOR.r);
	} else {
		spot = VERTEX;
		move_body(VERTEX, UV2, TIME);
	}
}

// Glowing spots on a grid. Each one has its own size and its own place in its cell.
float spots(vec2 at, float missing) {
	vec2 cell = floor(at);
	float lot = hash(vec3(cell, 4.0));
	vec2 middle = 0.5 + 0.3 * (vec2(hash(vec3(cell, 5.0)), hash(vec3(cell, 6.0))) - 0.5);
	float size = mix(0.10, 0.27, hash(vec3(cell, 7.0)));
	float away = length((fract(at) - middle) * vec2(1.0, 1.0));
	return step(missing, lot) * (smoothstep(size, size * 0.4, away) + 0.35 * smoothstep(size * 2.2, size, away));
}

void fragment() {
	float large = noise(spot * 0.030) * 0.6 + noise(spot * 0.095 + 7.0) * 0.4;
	// From far away its pores are smaller than a pixel, and would only flicker.
	float pores = smoothstep(0.50, 0.14, length(fwidth(spot)) * 0.38);
	float small = mix(0.5, noise(spot * 0.38 + 3.0), pores);
	float burnt = large * 0.7 + small * 0.3 - decay * 1.15 + 0.05;
	if (decay > 0.0 && burnt < 0.0) {
		discard;
	}
	vec3 skin = mix(vec3(0.075, 0.075, 0.150), vec3(0.27, 0.16, 0.35), smoothstep(0.36, 0.68, large));
	skin = mix(skin, vec3(0.38, 0.10, 0.14), rage * 0.6 * smoothstep(0.30, 0.75, large));
	skin *= 0.76 + 0.48 * small;

	float glow;
	if (is_arms) {
		// The inner side is pale and has two rows of suckers.
		float across = (UV.x - 0.75) * TAU;
		float inner = smoothstep(0.95, 0.60, abs(across));
		float along = UV.y * (26.0 + 26.0 * UV.y);
		vec2 at = vec2(fract(along) - 0.5, (abs(across) - 0.36) * 1.55);
		float away = length(at);
		float blur = clamp(fwidth(along) * 1.5, 0.02, 1.0);
		float rim = smoothstep(0.46 + blur, 0.40 - blur, away) - smoothstep(0.30 + blur, 0.22 - blur, away);
		float cup = smoothstep(0.30, 0.10, away);
		float seen = inner * (1.0 - smoothstep(0.35, 0.8, blur));
		skin = mix(skin, vec3(0.56, 0.38, 0.44) * (0.75 + 0.4 * small), inner * 0.75);
		skin = mix(skin, vec3(0.80, 0.62, 0.62), rim * seen);
		skin = mix(skin, vec3(0.14, 0.05, 0.08), cup * seen);
		glow = spots(vec2(UV.x * 7.0, UV.y * 40.0), 0.45) * smoothstep(0.9, 1.4, abs(across)) * smoothstep(1.0, 0.8, UV.y);
	} else {
		glow = spots(vec2(UV.x * 26.0, spot.z * 0.052), 0.52) * smoothstep(-5.0, 30.0, spot.z);
	}
	// The light runs over it in waves, faster when it is angry. Its veins only show then.
	float place = is_arms ? UV.y * 9.0 + 1.0 : spot.z * -0.014;
	float wave = pow(0.5 + 0.5 * sin(place * 1.6 - TIME * mix(1.1, 6.0, rage)), 3.0);
	float vein = pow(1.0 - abs(noise(spot * 0.026 + 19.0) * 2.0 - 1.0), 22.0) * rage * (0.35 + 0.65 * wave);
	vec3 tint = mix(CALM_GLOW, ANGRY_GLOW, rage);
	vec3 light = tint * (glow * (0.30 + 1.25 * wave) + vein * 0.8);
	float edge = pow(clamp(1.0 - dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.5);
	light += mix(vec3(0.10, 0.16, 0.24), vec3(0.32, 0.07, 0.05), rage) * edge * 0.55;
	light += vec3(1.0, 0.42, 0.10) * smoothstep(0.10, 0.0, burnt) * step(0.001, decay) * 2.0;

	ALBEDO = to_albedo(skin);
	ROUGHNESS = 0.40 + 0.35 * small;
	SPECULAR = 0.02;  // with more than that it looks like concrete when the sun is low
	EMISSION = to_albedo(light);
}
