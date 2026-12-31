shader_type spatial;
// Something large on a map of space, as a hologram: a titan, a kraken or our own ship. Whatever
// reaches out of the part of space that the map shows is cut off. See ui/space_map/map_giants.gd.
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/kraken.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.5, 1.0, 0.7);
uniform float reach = 1.0;
// Parts of a kraken, which only its shader can bend. For its arms, see kraken.gdshaderinc.
uniform bool is_body = false;
uniform bool is_maw = false;

varying vec3 place;

void vertex() {
	if (is_arms) {
		bend_arm(VERTEX, NORMAL, UV, COLOR.r);
	} else if (is_maw) {
		move_maw(VERTEX, NORMAL, UV.y > 0.975, UV2);
	} else if (is_body) {
		move_body(VERTEX, UV2, TIME);
	}
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(place);
	if (away > reach) {
		discard;
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.7);
	// Light from above and to the left, so that its shape is easy to see.
	float lit = 0.5 + 0.5 * dot(normalize(NORMAL), normalize(vec3(-0.45, 0.75, 0.5)));
	float cut = smoothstep(reach * 0.965, reach, away);
	vec3 paint = from_picker(tint);
	ALBEDO = to_albedo(paint * (0.13 + 0.42 * lit * lit + 0.62 * rim) + mix(paint, vec3(1.0), 0.3) * cut * 0.5);
}
