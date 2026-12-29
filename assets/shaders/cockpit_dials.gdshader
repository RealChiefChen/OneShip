shader_type spatial;
// Every dial face in the Pilot's cockpit. UV runs from -1 to 1 across the face,
// UV2.x says which dial it is and UV2.y how many marks it has.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

const int COUNT = 24;
const float FROM = 2.4435;
const float SWEEP = 4.5379;

// Where each needle points, 0 to 1. The scale is red below limits.x and above limits.y.
uniform float needles[COUNT];
uniform vec2 limits[COUNT];
uniform vec4 colors[COUNT] : source_color;

varying flat int dial;

void vertex() {
	dial = int(UV2.x + 0.5);
}

float within(float distance, float reach, float soft) {
	return 1.0 - smoothstep(reach - soft, reach + soft, distance);
}

void fragment() {
	vec2 at = UV;
	float far = length(at);
	float soft = max(fwidth(at.x), fwidth(at.y)) * 0.75;
	float share = mod(atan(at.y, at.x) - FROM, TAU) / SWEEP;
	if (share > 1.19) {
		share -= TAU / SWEEP;     // just before the start of the scale
	}
	vec3 color = mix(vec3(0.010, 0.017, 0.026), vec3(0.003, 0.006, 0.010), far);

	float in_scale = step(0.0, share) * step(share, 1.0);
	float red = max(step(limits[dial].y, share), step(share, limits[dial].x)) * in_scale;
	color = mix(color, vec3(0.80, 0.085, 0.05), red * within(abs(far - 0.89), 0.045, soft));

	float marks = UV2.y;
	float nearest = round(share * marks);
	float major = 1.0 - step(0.5, mod(nearest, 5.0));
	float aside = abs(share - nearest / marks) * SWEEP * far;
	float mark = within(aside, mix(0.007, 0.016, major), soft) * within(abs(far - mix(0.885, 0.845, major)), mix(0.045, 0.085, major), soft);
	mark *= step(-0.01, share) * step(share, 1.01);
	color = mix(color, vec3(0.62, 0.72, 0.82), mark * mix(0.35, 0.95, major));

	float angle = FROM + SWEEP * needles[dial];
	vec2 point = vec2(cos(angle), sin(angle));
	float along = dot(at, point);
	float across = abs(dot(at, vec2(-point.y, point.x)));
	float needle = within(across, 0.062 * (1.0 - (along + 0.2) / 1.06), soft) * step(-0.2, along) * step(along, 0.84);
	color = mix(color, from_picker(colors[dial].rgb) * 1.15, needle);
	color = mix(color, vec3(0.13, 0.16, 0.20), within(far, 0.13, soft));
	color = mix(color, vec3(0.012), within(far, 0.055, soft));

	color *= 0.25 + 0.75 * supply();
	// A curved reflection in the glass.
	float sheen = smoothstep(0.45, 1.0, far) * smoothstep(0.35, 1.0, dot(at / max(far, 0.001), vec2(-0.50, -0.86)));
	ALBEDO = to_albedo(color + vec3(0.045, 0.060, 0.075) * sheen);
}
