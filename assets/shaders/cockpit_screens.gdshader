shader_type spatial;
// The two screens in the Pilot's cockpit, and the keys on the overhead panel. UV2.x picks which
// drawing a screen shows. See radar_page.gd, nav_page.gd and crew_page.gd.
render_mode unshaded, shadows_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/cockpit_blink.gdshaderinc"

uniform sampler2D radar_page : filter_linear, repeat_disable;
uniform sampler2D nav_page : filter_linear, repeat_disable;
uniform sampler2D crew_page : filter_linear_mipmap, repeat_disable;

varying flat int style;

void vertex() {
	style = int(UV2.x + 0.5);
}

void fragment() {
	vec2 at = UV;
	vec3 color = vec3(0.004, 0.011, 0.016);
	if (style == 0) {                 // radar
		color += texture(radar_page, at).rgb * 1.15;
	} else if (style == 1) {          // the places that Comms has sent
		color += texture(nav_page, at).rgb * 1.15;
	} else {                          // a key for one of the stations
		color = texture(crew_page, at).rgb;
	}
	if (style < 2) {                  // the station keys have a battery of their own
		color *= supply();
		color += vec3(0.014, 0.022, 0.028) * smoothstep(0.75, 0.0, at.y + at.x * 0.35);
	}
	ALBEDO = to_albedo(color);
}
