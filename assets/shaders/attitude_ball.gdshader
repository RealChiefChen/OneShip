shader_type spatial;
// The attitude ball: a globe that stays still in space while the ship turns
// around it. The middle is where the nose points; blue is up and brown is down.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

// Turns a direction seen from the ship into one in space.
uniform mat3 heading = mat3(1.0);
// Direction of the course marker as seen from the ship. Zero while there is none.
uniform vec3 course = vec3(0.0);

float ring(float degrees_off, float width, float soft) {
	return 1.0 - smoothstep(width - soft, width + soft, abs(degrees_off));
}

void fragment() {
	vec2 at = vec2(UV.x, -UV.y);
	float far = min(length(at), 1.0);
	float soft = max(fwidth(UV.x), fwidth(UV.y)) * 0.8;
	vec3 seen = vec3(at, -sqrt(max(1.0 - far * far, 0.0)));
	vec3 way = heading * seen;

	float up = degrees(asin(clamp(way.y, -1.0, 1.0)));
	float round_way = degrees(atan(way.x, -way.z));
	// How many degrees one pixel covers here; wide at the rim of the ball.
	float blur = degrees(soft) / max(-seen.z, 0.18);
	vec3 color = mix(vec3(0.16, 0.075, 0.025), vec3(0.030, 0.155, 0.320), smoothstep(-blur, blur, up));
	color *= 0.75 + 0.5 * abs(up) / 90.0;

	float level = ring(mod(up + 15.0, 30.0) - 15.0, 0.7, blur);
	float turn = ring((mod(round_way + 15.0, 30.0) - 15.0) * cos(radians(up)), 0.6, blur) * step(abs(up), 74.0);
	color = mix(color, vec3(0.72, 0.82, 0.92), max(level, turn) * 0.42);
	color = mix(color, vec3(0.95, 0.98, 1.0), ring(up, 1.5, blur));

	// Shaded like a globe behind glass.
	color *= 0.28 + 0.92 * pow(-seen.z, 0.6);

	if (dot(course, course) > 0.5) {
		vec3 aim = normalize(course);
		vec2 spot = aim.z < 0.0 ? aim.xy : normalize(aim.xy + vec2(0.0001)) * 0.93;
		float away = abs(at.x - spot.x) + abs(at.y - spot.y);
		float mark = 1.0 - smoothstep(0.022, 0.022 + soft * 1.5, abs(away - 0.115));
		color = mix(color, vec3(0.10, 1.00, 0.92), mark * (aim.z < 0.0 ? 1.0 : 0.35 + 0.65 * step(fract(TIME * 1.5), 0.5)));
	}
	// The ship: two short wings and a dot.
	float wings = step(abs(at.y), 0.018) * step(0.20, abs(at.x)) * step(abs(at.x), 0.46);
	wings = max(wings, 1.0 - smoothstep(0.034, 0.034 + soft, length(at)));
	color = mix(color, vec3(1.0, 0.48, 0.08), wings);

	color *= 0.25 + 0.75 * supply();
	float sheen = smoothstep(0.62, 0.0, length(at - vec2(-0.34, 0.50)));
	ALBEDO = to_albedo(color + vec3(0.060, 0.075, 0.090) * sheen);
}
