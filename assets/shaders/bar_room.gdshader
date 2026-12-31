shader_type spatial;
// The space bar and everything that stands in it. The light is in the colors of the model already, see
// tools/build_bar.py. This adds what changes when one moves, which is the reflections, and what a
// surface looks like from close by.
//
// COLOR: the light that a surface gives back, and how much of that is a glow of its own.
// UV: how much it shines, and what it is. UV2: where on it.
render_mode unshaded, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

// How many lamps show in the reflections. Fewer are quicker to draw.
uniform int most_reflections = 32;
// The color of the smoke in the air, and how much of it there is on every meter.
uniform vec4 smoke = vec4(0.085, 0.045, 0.105, 0.017);

const int TILES = 1;
const int PANELS = 2;
const int PADDED = 3;
const int NEON = 4;
const int DANCING = 5;
const int SCREEN = 6;
const int LEVELS = 7;
const int TANK = 8;
const int GLASS = 9;
const int POSTER = 10;

varying vec3 place;
varying vec3 across;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How far it is to the edge of the hexagon that a point is in, and a number for it.
vec2 hexagon(vec2 p) {
	const vec2 STEP = vec2(1.0, 1.7320508);
	vec2 a = mod(p, STEP) - STEP * 0.5;
	vec2 b = mod(p - STEP * 0.5, STEP) - STEP * 0.5;
	vec2 at = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(at);
	return vec2(0.5 - max(dot(q, vec2(0.5, 0.8660254)), q.x), hash(round((p - at) * 4.0)));
}

// Pictures for travellers, in a few flat colors: a sun, hills, and who one may meet there.
vec3 poster(vec2 at, float number) {
	float seed = hash(vec2(number, 3.7));
	vec3 deep = mix(vec3(0.03, 0.05, 0.16), vec3(0.16, 0.03, 0.12), step(0.5, fract(seed * 7.0)));
	vec3 warm = mix(vec3(0.95, 0.42, 0.10), vec3(0.95, 0.22, 0.32), fract(seed * 5.0));
	vec3 cool = mix(vec3(0.08, 0.55, 0.55), vec3(0.32, 0.22, 0.75), fract(seed * 11.0));
	vec3 cream = vec3(0.92, 0.82, 0.62);
	float rough = 0.004;
	vec3 picture = mix(cool, deep, floor(at.y * 7.0) / 7.0 + 0.1);
	// Stars.
	vec2 cell = floor(at * vec2(20.0, 28.0));
	picture = mix(picture, cream, step(0.955, hash(cell + number)) * smoothstep(0.35, 0.1, length(fract(at * vec2(20.0, 28.0)) - 0.5)) * step(0.45, at.y));
	// A sun or a planet with stripes, and maybe a ring.
	vec2 sun = (at - vec2(0.32 + 0.36 * fract(seed * 3.0), 0.66)) * vec2(1.0, 1.4);
	float disc = length(sun) - 0.21 - 0.07 * fract(seed * 13.0);
	float stripe = step(0.0, sin(sun.y * 46.0 + sin(sun.x * 9.0) * step(0.5, seed) * 2.0));
	picture = mix(picture, mix(warm, cream, stripe * 0.75), smoothstep(rough, -rough, disc));
	vec2 lean = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * sun;
	float ring = abs(length(lean * vec2(1.0, 4.2)) - 0.42) - 0.020;
	picture = mix(picture, cream, smoothstep(rough, -rough, ring) * step(0.5, fract(seed * 17.0)) * (1.0 - step(disc, 0.0) * step(0.0, lean.y)));
	// Hills, one behind the other.
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float hill = 0.40 - 0.10 * k + 0.09 * noise(vec2(at.x * (3.0 + k * 2.0) + number * 9.0 + k * 5.0, k)) + 0.05 * abs(sin(at.x * (4.0 + 3.0 * k) + seed * 20.0));
		picture = mix(picture, mix(cool * 0.7, deep * 0.6, k / 2.0), smoothstep(hill + rough, hill - rough, at.y));
	}
	if (fract(seed * 19.0) < 0.5) {
		// Something with many arms comes up from behind the hills.
		vec2 body = (at - vec2(0.60, 0.40)) * vec2(1.0, 1.4);
		float shape = length(body * vec2(1.5, 0.75) - vec2(0.0, 0.12)) - 0.12;
		for (int i = 0; i < 5; i++) {
			float k = float(i) - 2.0;
			shape = min(shape, abs(body.x - k * 0.055 * (1.0 + 4.0 * abs(body.y)) - 0.02 * sin(body.y * 40.0 + k * 2.0)) - 0.014 + step(0.05, body.y));
		}
		picture = mix(picture, deep * 0.45, smoothstep(rough, -rough, shape) * step(0.18, at.y));
	} else {
		// A rocket and its trail.
		vec2 up = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * ((at - vec2(0.60, 0.46)) * vec2(1.0, 1.4));
		float shape = max(abs(up.x) - 0.045 * sqrt(clamp(1.0 - up.y * 7.0, 0.0, 1.0)), -up.y - 0.10);
		float trail = max(abs(up.x) - 0.020 - 0.03 * clamp(-up.y - 0.1, 0.0, 1.0), up.y + 0.10);
		picture = mix(picture, warm, smoothstep(rough, -rough, trail));
		picture = mix(picture, cream, smoothstep(rough, -rough, shape));
	}
	// The name of the place, for those who can read it, and a border.
	vec2 letters = (at - vec2(0.12, 0.055)) * vec2(1.0 / 0.76, 1.0 / 0.085);
	if (letters.x > 0.0 && letters.x < 1.0 && letters.y > 0.0 && letters.y < 1.0) {
		vec2 part = fract(vec2(letters.x * 8.0, letters.y));
		float which = floor(letters.x * 8.0) + number * 8.0;
		float ink = max(step(abs(part.x - 0.22), 0.08) * step(0.3, hash(vec2(which, 1.0))), step(abs(part.x - 0.68), 0.08) * step(0.4, hash(vec2(which, 2.0))));
		ink = max(ink, step(0.14, part.x) * step(part.x, 0.76) * max(step(abs(part.y - 0.12), 0.09) * step(0.4, hash(vec2(which, 3.0))), max(step(abs(part.y - 0.52), 0.09) * step(0.5, hash(vec2(which, 4.0))), step(abs(part.y - 0.88), 0.09))));
		picture = mix(picture, cream, ink);
	}
	vec2 border = min(at, 1.0 - at);
	return mix(cream * 0.9, picture, step(0.028, min(border.x, border.y * 1.4)));
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 color = COLOR.rgb * COLOR.rgb * 2.0;
	float glow = COLOR.a;
	float shine = UV.x;
	int kind = int(UV.y + 0.5);
	vec3 normal = normalize(across);
	vec3 look = normalize(place - CAMERA_POSITION_WORLD);
	float far = length(place - CAMERA_POSITION_WORLD);
	float detail = clamp(1.6 - far * 0.09, 0.0, 1.0);

	if (kind == TILES) {
		vec2 tile = hexagon(place.xz * 1.55);
		float blur = fwidth(tile.x);
		float gap = mix(smoothstep(0.012 - blur, 0.030 + blur, tile.x), 0.92, clamp(blur * 9.0, 0.0, 1.0));
		color *= mix(0.35, 0.80 + 0.35 * tile.y, gap);
		// Worn where everybody walks.
		float worn = noise(place.xz * 0.9) * 0.6 + noise(place.xz * 5.0) * 0.4;
		shine *= mix(0.25, 1.0 - 0.34 * smoothstep(0.35, 0.85, worn), gap);
		normal = normalize(normal + vec3(noise(place.xz * 3.1) - 0.5, 0.0, noise(place.zx * 3.1 + 9.0) - 0.5) * 0.018 + vec3(tile.y - 0.5, 0.0, fract(tile.y * 7.0) - 0.5) * 0.016);
	} else if (kind == PANELS) {
		vec2 size = vec2(1.5, 1.333);
		vec2 cell = UV2 / size;
		vec2 edge = (0.5 - abs(fract(cell) - 0.5)) * size;
		float seam = smoothstep(0.004, 0.014, min(edge.x, edge.y));
		float number = hash(floor(cell) + 3.0);
		color *= mix(0.30, 0.86 + 0.24 * number, seam) * (0.94 + 0.12 * noise(vec2(UV2.x * 3.0, UV2.y * 90.0)) * detail);
		// Rivets in the corners.
		vec2 rivet = edge - 0.07;
		color *= 1.0 + 0.5 * smoothstep(0.020, 0.012, length(rivet)) * (rivet.y > 0.0 ? 1.0 : -0.7) * detail;
	} else if (kind == PADDED) {
		vec2 at = vec2(UV2.x + UV2.y, UV2.x - UV2.y) * 3.4;
		vec2 edge = 0.5 - abs(fract(at) - 0.5);
		float fold = min(edge.x, edge.y);
		color *= mix(0.42, 1.08, smoothstep(0.0, 0.22, fold));
		shine *= smoothstep(0.0, 0.3, fold);
		float button = length(fract(at + 0.5) - 0.5);
		color = mix(color, color * 0.5 + vec3(0.02, 0.010, 0.006), smoothstep(0.09, 0.06, button) * detail);
	} else if (kind == NEON) {
		float hum = 0.97 + 0.03 * sin(TIME * 61.0 + place.x * 9.0);
		color = dance(color, UV2.x, UV2.y) * hum;
	} else if (kind == DANCING) {
		vec2 cell = floor(UV2 * 2.0);
		vec2 edge = 0.5 - abs(fract(UV2 * 2.0) - 0.5);
		float beat = floor(bar_beat);
		float wave = sin(length(cell - 3.5) * 1.3 - bar_beat * 1.57);
		float some = step(0.45, hash(cell + beat * 3.17));
		vec3 tint = rainbow(hash(cell * 1.7 + floor(beat / 8.0)) * 0.5 + bar_beat * 0.02);
		float lit = mix(0.10, 1.0, max(some * exp(-1.6 * fract(bar_beat)), smoothstep(0.5, 1.0, wave) * 0.8));
		color = tint * lit * smoothstep(0.02, 0.07, min(edge.x, edge.y)) * 0.70;
	} else if (kind == SCREEN) {
		// A game that nobody has beaten yet.
		vec2 at = UV2 * vec2(1.0 / 0.72, 1.0 / 0.55);
		vec2 dot_ = floor(at * vec2(24.0, 18.0));
		float time = floor(TIME * 5.0);
		float rows = step(10.0, dot_.y) * step(0.45, hash(vec2(dot_.x + floor(time / 5.0), dot_.y))) * step(1.0, mod(dot_.y, 3.0)) * step(1.0, mod(dot_.x, 4.0));
		float ship_at = 12.0 + floor(9.0 * sin(TIME * 0.7 + color.r * 9.0));
		float ship = step(abs(dot_.x - ship_at), 1.0) * step(abs(dot_.y - 2.0), 0.6);
		float shot = step(abs(dot_.x - ship_at), 0.5) * step(abs(dot_.y - mod(TIME * 16.0, 18.0)), 1.0);
		color = color * 0.05 + (color * rows + vec3(0.6, 1.0, 0.8) * ship + vec3(1.0, 0.8, 0.3) * shot) * (0.75 + 0.25 * sin(at.y * 400.0));
	} else if (kind == LEVELS) {
		// How loud every pitch is, from the bass on the left to the cymbals on the right.
		vec2 grid = vec2(36.0, 16.0);
		vec2 cell = floor(UV2 * grid);
		vec2 edge = 0.5 - abs(fract(UV2 * grid) - 0.5);
		float pitch = cell.x / grid.x;
		float beat = bar_beat * mix(1.0, 2.0, step(0.5, pitch));
		float loud = 0.18 + 0.62 * exp(-2.4 * fract(beat)) * mix(1.0, 0.6, pitch) + 0.25 * noise(vec2(cell.x * 0.6, bar_beat * 2.3));
		float on = step(cell.y / grid.y, loud * (0.75 + 0.35 * noise(vec2(cell.x, floor(beat)))));
		vec3 tint = mix(vec3(0.10, 0.30, 1.0), vec3(1.0, 0.08, 0.45), cell.y / grid.y);
		color = tint * mix(0.030, 0.90, on) * smoothstep(0.06, 0.16, min(edge.x, edge.y * 0.9));
	} else if (kind == TANK) {
		float side = abs(dot(normal, look));
		vec2 at = vec2(UV2.x * 9.0, UV2.y * 3.0 - TIME * 0.35);
		vec2 cell = floor(at);
		vec2 off = fract(at) - vec2(0.3 + 0.4 * hash(cell), 0.5);
		float bubble = smoothstep(0.02, 0.0, abs(length(off * vec2(1.0, 1.1)) - 0.10 * hash(cell + 7.0))) * step(0.72, hash(cell + 3.0));
		color = color * (0.20 + 0.75 * pow(1.0 - side, 1.5)) + vec3(0.35, 1.0, 0.55) * bubble * 0.5;
	} else if (kind == POSTER) {
		// Light falls on it, and a little comes from behind.
		color = poster(vec2(fract(UV2.x), UV2.y), floor(UV2.x * 0.5)) * (0.10 + 0.55 * color);
	} else if (kind == GLASS) {
		float side = abs(dot(normal, look));
		color *= 0.55 + 1.5 * pow(1.0 - side, 2.0);
		shine *= 0.6;
	}

	if (shine > 0.12 && glow < 0.95) {
		vec3 mirrored = reflect(look, normal);
		float rough = mix(0.42, 0.018, clamp(shine, 0.0, 1.0));
		float edge_on = pow(1.0 - clamp(-dot(look, normal), 0.0, 1.0), 5.0);
		float strength = mix(0.040, 0.60, edge_on) * shine;
		vec3 seen = reflections(place + normal * 0.01, mirrored, rough, most_reflections);
		// Metal has the color of its paint in it.
		vec3 tint = mix(vec3(1.0), clamp(color * 3.0 + 0.25, 0.0, 1.0), 0.35);
		color += seen * tint * strength;
	} else if (kind == DANCING) {
		vec3 mirrored = reflect(look, normal);
		color += reflections(place, mirrored, 0.03, most_reflections) * mix(0.05, 0.9, pow(1.0 - clamp(-dot(look, normal), 0.0, 1.0), 5.0));
	}
	// What glows is brighter than anything else can be.
	color *= kind == NEON ? 1.9 : 1.0;
	color = mix(color, smoke.rgb, (1.0 - exp(-far * smoke.a)) * (1.0 - glow * 0.7));
	ALBEDO = to_albedo(as_seen(color) + (hash(FRAGCOORD.xy + fract(TIME)) - 0.5) / 255.0);
}
