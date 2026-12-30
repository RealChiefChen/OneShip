shader_type spatial;
// The eyes of the kraken. The large ones follow the ship, see kraken.gd. The small ones look
// at whoever looks at them.
render_mode diffuse_burley;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform bool is_small = false;
uniform float rage : hint_range(0.0, 1.0) = 0.0;
// From 0 to 1 it falls apart into embers.
uniform float decay : hint_range(0.0, 1.0) = 0.0;
// How far the lids are open.
uniform float open : hint_range(0.0, 1.0) = 0.7;
// Where a large eye looks, as seen from the eye, and on which side of the head it is.
instance uniform vec3 look = vec3(0.0, 0.0, -1.0);
instance uniform float side = 1.0;

varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	vec3 dir = normalize(local);
	if (decay > 0.0 && noise(dir * 5.0) < decay * 1.15 - 0.05) {
		discard;
	}
	vec2 at;
	float ahead;
	if (is_small) {
		vec3 seen = normalize(NORMAL);
		at = seen.xy;
		ahead = seen.z;
	} else {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), look));
		at = vec2(dot(dir, right), dot(dir, cross(look, right)));
		ahead = dot(dir, look);
	}
	float away = ahead > 0.0 ? length(at) : 2.0 - length(at);
	float iris = smoothstep(0.70, 0.64, away);
	float slit = length(vec2(at.x / mix(0.17, 0.075, rage), at.y / 0.56));
	float pupil = smoothstep(1.0, 0.82, slit) * step(0.0, ahead);
	float turn = atan(at.y, at.x);
	float fibers = noise(vec3(cos(turn) * 7.0, sin(turn) * 7.0, away * 3.0 - TIME * 0.15));
	vec3 glow = mix(vec3(0.62, 0.86, 0.30), vec3(1.0, 0.36, 0.05), rage) * (0.35 + 0.95 * fibers) * mix(1.35, 0.55, clamp(away / 0.68, 0.0, 1.0));
	glow *= mix(0.62, 1.5, rage);
	float vein = pow(noise(dir * 9.0 + 5.0), 3.0);
	vec3 white = mix(vec3(0.20, 0.13, 0.17), vec3(0.45, 0.07, 0.06), vein * (0.5 + 0.5 * rage));
	vec3 paint = mix(white, glow * 0.4, iris) * (1.0 - pupil);
	vec3 light = glow * iris * (1.0 - pupil);

	if (!is_small) {
		// Heavy lids. When it is angry the upper one comes down on the side of the mouth.
		float upper = mix(-0.25, 0.80, open) + dir.x * side * 0.30 * rage;
		float lower = mix(-0.25, -0.86, open);
		float lid = max(smoothstep(upper, upper + 0.03, dir.y), smoothstep(lower, lower - 0.03, dir.y));
		float edge = smoothstep(0.16, 0.0, abs(dir.y - upper));
		vec3 skin = mix(vec3(0.17, 0.11, 0.21), vec3(0.33, 0.12, 0.17), rage) * (0.7 + 0.6 * noise(dir * 14.0));
		paint = mix(paint, skin * (1.0 - 0.45 * edge), lid);
		light *= 1.0 - lid;
	}
	ALBEDO = to_albedo(paint);
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	EMISSION = to_albedo(light);
}
