shader_type canvas_item;
// Draws the marks of target_markers.gd. To the graphics card, each of them is only a
// rectangle with a number that says what to draw inside, so that all of them together are a
// single order. Drawn as separate lines with soft edges, there would be thousands of shapes.

// The same as in TargetMarkers.Mark.
const int CORNERS = 0;
const int BOLD_CORNERS = 1;
const int DIAMOND = 2;
const int COURSE = 3;
const int RING = 4;
const int FALLING_LINE = 5;
const int RISING_LINE = 6;
const int ARROW = 7;  // points to the right
const int PING = 8;
// The same as in TargetMarkers.
const float STEP = 4096.0;
const float MARGIN = 6.0;

const vec4 SHADOW = vec4(0.0, 0.02, 0.03, 0.75);

// Against a bright background, everything but rings and thin lines gets a shadow.
uniform bool with_shadows = false;

varying vec2 at;           // seen from the middle of the mark
varying flat vec2 reach;   // from the middle to where the mark ends
varying flat float number;
varying flat vec4 tint;

void vertex() {
	at = UV / TEXTURE_PIXEL_SIZE;
	number = round(at.y / STEP);
	at.y -= number * STEP;
	reach = abs(at) - MARGIN;
	tint = COLOR;
}

// How much a line covers of a spot this far from its middle, and this far beyond its end.
// With the same soft edges as in ink.gd.
float line(float across, float beyond, float width) {
	float edge = 1.25 * min(width, 1.0);
	return clamp(min(1.0 + (width * 0.5 - across) / edge, 1.0 - beyond / edge), 0.0, 1.0);
}

// Two short lines from each corner of a square.
float corners(float width) {
	vec2 from_corner = abs(at) - reach.x;
	vec2 beyond = max(from_corner, -from_corner - reach.x * 0.45);
	return max(line(abs(from_corner.y), beyond.x, width), line(abs(from_corner.x), beyond.y, width));
}

float diamond(float size, float width) {
	return line(abs(abs(at.x) + abs(at.y) - size) * 0.7071, 0.0, width);
}

void fragment() {
	int mark = int(number + 0.5);
	float cover = 0.0;
	float shadow = 0.0;
	if (mark == CORNERS) {
		cover = corners(0.6);
		shadow = corners(2.44);
	} else if (mark == BOLD_CORNERS) {
		cover = corners(1.0);
		shadow = corners(3.55);
	} else if (mark == DIAMOND || mark == COURSE) {
		cover = diamond(reach.x, 1.0);
		shadow = diamond(reach.x, 3.55);
		if (mark == COURSE) {
			cover = max(cover, clamp((2.7 - length(at)) / 0.76, 0.0, 1.0));  // with a dot in the middle
		}
	} else if (mark == RING) {
		cover = clamp(1.25 - abs(length(at) - reach.x) / 1.2, 0.0, 1.0);
	} else if (mark == PING) {
		// Two arcs like those of a signal, above and below a dot.
		float away = length(at);
		float upright = step(abs(at.x), abs(at.y) * 0.95);
		cover = max(clamp(3.4 - away, 0.0, 1.0), upright * max(clamp(1.3 - abs(away - reach.x), 0.0, 1.0), clamp(1.3 - abs(away - reach.x * 0.58), 0.0, 1.0)));
	} else if (mark == ARROW) {
		float side = dot(vec2(at.x - reach.x, abs(at.y)), vec2(0.4243, 0.9055));
		cover = clamp(0.5 - max(side, -0.6 * reach.x - at.x), 0.0, 1.0);
	} else {
		vec2 way = normalize(mark == RISING_LINE ? vec2(reach.x, -reach.y) : reach);
		cover = line(abs(at.x * way.y - at.y * way.x), abs(dot(at, way)) - length(reach), 0.5);
	}
	cover *= tint.a;
	shadow = with_shadows ? shadow * SHADOW.a * (1.0 - cover) : 0.0;
	COLOR = vec4(mix(SHADOW.rgb, tint.rgb, cover / max(cover + shadow, 0.001)), cover + shadow);
}
