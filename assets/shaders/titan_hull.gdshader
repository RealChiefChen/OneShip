shader_type spatial;
// The hull of a titan. It is painted like every other model, see paint.gdshaderinc. On top
// of that this draws armor plates and lit windows. There are thousands of them on three
// kilometers of hull, far too many to have them in the model.
//
// Both fade into their average where a pixel is larger than they are, so they never flicker.
render_mode diffuse_burley;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/paint.gdshaderinc"

// Which rows of the paint table have plates and windows, and which ones blink: one bit for each.
uniform int plated = 0;
uniform int blinking = 0;
// Guns and engines have plates but no windows.
uniform bool with_windows = true;
uniform vec3 window_light : source_color = vec3(1.0, 0.80, 0.50);

// The size of the largest plates, and of the space that each window has, in meters.
const vec2 PLATE = vec2(70.0, 30.0);
const vec2 ROOM = vec2(5.0, 11.0);
// Half the size of a window.
const vec2 PANE = vec2(1.5, 0.9);

varying vec3 spot;
varying flat vec3 side;
varying flat float has_plates;

void vertex() {
	int row = row_of(COLOR.r);
	paint_color = colors[row];
	paint_light = lights[row];
	if (((blinking >> row) & 1) == 1) {
		paint_light.rgb *= step(0.72, fract(TIME * 0.55));
	}
	has_plates = float((plated >> row) & 1);
	spot = VERTEX;
	side = NORMAL;
}

// How much of a pixel is covered by something that reaches this far to both sides.
vec2 cover(vec2 from_middle, vec2 half_size, vec2 pixel) {
	return clamp((half_size - abs(from_middle)) / pixel + 0.5, 0.0, 1.0);
}

void fragment() {
	vec3 color = paint_color.rgb;
	vec3 light = paint_light.rgb;
	float rough = paint_light.a;
	if (has_plates > 0.5) {
		// Lay a grid on the surface, along the ship and across.
		vec3 facing = abs(side);
		vec2 grid = facing.z > 0.7 ? spot.xy : facing.y > facing.x ? spot.zx : spot.zy;
		vec2 pixel = max(fwidth(grid), vec2(0.001));

		// Most plates are cut into two or four smaller ones, all of them somewhere else.
		vec2 plate = grid / PLATE;
		vec2 number = floor(plate);
		vec2 within = plate - number;
		vec2 cut = 0.25 + 0.5 * vec2(hash(vec3(number, 1.0)), hash(vec3(number, 2.0)));
		vec2 is_cut = step(vec2(0.25, 0.4), vec2(hash(vec3(number, 3.0)), hash(vec3(number, 4.0))));
		vec2 far = step(cut, within) * is_cut;
		vec2 low = cut * far;
		vec2 high = mix(mix(vec2(1.0), cut, is_cut), vec2(1.0), far);
		float tone = hash(vec3(number * 2.0 + far, 6.0));
		vec2 from_seam = min(within - low, high - within) * PLATE;
		vec2 seam = clamp((vec2(0.22) - from_seam) / pixel + 0.5, 0.0, 1.0);
		vec2 clear = clamp(1.6 - pixel / (PLATE * 0.15), 0.0, 1.0);
		float detail = clear.x * clear.y;
		color *= mix(1.0, 0.88 + 0.22 * tone, detail);
		color *= 1.0 - 0.45 * max(seam.x, seam.y) * detail;
		rough = clamp(rough + (tone - 0.5) * 0.25 * detail, 0.0, 1.0);

		// Windows are only in walls. They come in groups, and somebody is home behind most of them.
		if (with_windows && facing.y < 0.75) {
			vec2 at = grid / ROOM;
			vec2 window = floor(at);
			float group = step(0.62, hash(vec3(floor(window.x / 11.0), window.y, 5.0)));
			float home = step(0.3, hash(vec3(window, 9.0)));
			vec2 pane = cover((fract(at) - 0.5) * ROOM, PANE, pixel);
			vec2 blur = smoothstep(ROOM * 0.35, ROOM * 0.9, pixel);
			pane = mix(pane, 2.0 * PANE / ROOM, blur);
			float glow = group * mix(home, 0.7, max(blur.x, blur.y)) * pane.x * pane.y;
			light += window_light * glow * (0.65 + 0.7 * hash(vec3(window, 2.0)));
			color *= 1.0 - 0.8 * pane.x * pane.y * group;
		}
	}
	ALBEDO = color;
	METALLIC = paint_color.a;
	ROUGHNESS = rough;
	EMISSION = light;
}
