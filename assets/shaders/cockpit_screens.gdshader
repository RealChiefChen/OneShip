shader_type spatial;
// The small screens in the Pilot's cockpit, and the keys on the overhead panel. UV2.x picks what a screen shows.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

// How hard the engines are working, 0 to about 1.5.
uniform float effort = 0.2;
// Heat of the port and starboard engines, 0 to 1.
uniform vec2 heats = vec2(0.2);
// These show drawings. See radar_page.gd, systems_page.gd and crew_page.gd.
uniform sampler2D radar_page : filter_linear, repeat_disable;
uniform sampler2D systems_page : filter_linear, repeat_disable;
uniform sampler2D crew_page : filter_linear_mipmap, repeat_disable;

varying flat int style;

void vertex() {
	style = int(UV2.x + 0.5);
}

float wave(float x, float size, float seed) {
	float t = TIME * 1.4 + seed;
	return size * (sin(x * 9.0 + t * 5.0) * 0.5 + sin(x * 23.0 - t * 9.0) * 0.32 + sin(x * 47.0 + t * 13.0 + seed) * 0.18);
}

float trace(vec2 at, float middle, float size, float seed) {
	float y = middle + wave(at.x, size, seed);
	float slope = (middle + wave(at.x + 0.004, size, seed) - y) / 0.004;
	float away = abs(at.y - y) / sqrt(1.0 + slope * slope * 0.20);
	return smoothstep(0.11, 0.04, away) + 0.30 * smoothstep(0.30, 0.0, away);
}

void fragment() {
	vec2 at = UV;
	float ratio = UV2.y;
	vec3 color = vec3(0.004, 0.011, 0.016);
	vec2 cells = fract(vec2(at.x * ratio, at.y) * 3.0);
	float grid = max(step(0.93, cells.x), step(0.93, cells.y));

	if (style == 0) {                 // engine vibration
		color += vec3(0.010, 0.045, 0.040) * grid;
		color += vec3(0.16, 0.95, 0.62) * trace(at, 0.5, 0.06 + 0.24 * effort, 0.0) * step(at.x, 1.0);
	} else if (style == 1) {          // heat of both engines
		color += vec3(0.045, 0.028, 0.008) * grid;
		color += vec3(1.0, 0.52, 0.12) * trace(at, 0.80 - 0.52 * heats.x, 0.05, 3.0);
		color += vec3(1.0, 0.20, 0.10) * trace(at, 0.80 - 0.52 * heats.y, 0.05, 11.0);
	} else if (style == 2) {          // radar
		color += texture(radar_page, at).rgb * 1.15;
	} else if (style == 3) {          // the ship's systems
		color += texture(systems_page, at).rgb * 1.15;
	} else {                          // a key for one of the stations
		color = texture(crew_page, at).rgb;
	}
	color *= style < 2 ? 0.86 + 0.14 * step(0.35, fract(at.y * 19.0)) : 1.0;
	if (style < 4) {                  // the station keys have a battery of their own
		color *= supply();
		color += vec3(0.014, 0.022, 0.028) * smoothstep(0.75, 0.0, at.y + at.x * 0.35);
	}
	ALBEDO = to_albedo(color);
}
