shader_type spatial;
// Lines in the space of a map, see ui/space_map/map_lines.gd. Every line is a thin strip that always
// faces the camera and is as wide on the screen as it is meant to be.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"

// How many pixels of the picture one pixel of the layout is wide.
uniform float pixel = 1.0;
// The lines fade out between these two distances from the middle of the map.
uniform vec2 fade = vec2(1000.0, 1001.0);

const float NEAR = -0.06;
// How long a dash is together with the gap after it, in pixels, and its share of that.
const float DASH = 11.0;
const float DASHED = 0.6;

varying vec4 tint;
varying vec2 across;  // from -1 to 1, and half the width in pixels
varying vec3 along;   // where on the line, in pixels, but both that and the next are made for perspective
varying vec3 place;

void vertex() {
	vec4 here = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 there = MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 1.0);
	bool is_hidden = here.z > NEAR && there.z > NEAR;
	// What is behind the camera is cut off.
	float cut = here.z > NEAR ? (here.z - NEAR) / max(here.z - there.z, 0.00001) : 0.0;
	if (there.z > NEAR) {
		there = mix(there, here, (there.z - NEAR) / max(there.z - here.z, 0.00001));
	}
	here = mix(here, there, cut);
	place = (MODEL_MATRIX * vec4(mix(VERTEX, CUSTOM0.xyz, cut), 1.0)).xyz;
	vec4 a = PROJECTION_MATRIX * here;
	vec4 b = PROJECTION_MATRIX * there;
	vec2 way = (b.xy / b.w - a.xy / a.w) * VIEWPORT_SIZE * 0.5;
	float size = length(way);
	way = size > 0.0001 ? way / size : vec2(1.0, 0.0);
	float half_width = UV.y * pixel * 0.5 + 0.7;  // and a soft edge
	a.xy += vec2(-way.y, way.x) * UV.x * half_width / VIEWPORT_SIZE * 2.0 * a.w;
	POSITION = is_hidden ? vec4(3.0, 3.0, 3.0, 1.0) : a;
	bool is_end = UV2.x > 0.5;
	across = vec2(is_end ? -UV.x : UV.x, half_width);
	// Dashes are as long on the screen no matter how far away they are, so perspective has to be undone.
	along = vec3((is_end ? size / pixel : 0.0) * a.w, a.w, UV2.y);
	// The far side of the map is fainter than the near one.
	float far = clamp((-here.z - 3.1) / 2.1, 0.0, 1.0);
	tint = COLOR;
	tint.a *= mix(1.0, 0.42, far);
}

void fragment() {
	if (along.z > 0.5 && fract(along.x / along.y / DASH) > DASHED) {
		discard;
	}
	float edge = clamp((1.0 - abs(across.x)) * across.y, 0.0, 1.0);
	ALBEDO = to_albedo(from_picker(tint.rgb));
	ALPHA = tint.a * edge * (1.0 - smoothstep(fade.x, fade.y, length(place)));
}
