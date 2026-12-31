shader_type canvas_item;
// What the player sees in the space bar, through eyes that may have had a drink. See SpaceBar.DRINKS.

// Each of them runs from 0 to 1.
uniform float sway = 0.0;    // everything swims
uniform float colors = 0.0;  // colors turn into others
uniform float shock = 0.0;   // red and blue do not agree
uniform float dark = 0.0;    // the edges go black
uniform float frost = 0.0;   // it is very cold and very clear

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

void fragment() {
	vec2 at = UV;
	vec2 out_ = at - 0.5;
	at += sway * vec2(sin(TIME * 1.3 + at.y * 7.0), cos(TIME * 1.1 + at.x * 6.0)) * 0.012 * (1.0 - 2.0 * abs(out_.yx) * 0.6);
	at = 0.5 + (at - 0.5) * (1.0 - 0.02 * sway);
	float jump = shock * step(0.93, noise(vec2(TIME * 9.0, floor(UV.y * 18.0)))) * 0.02;
	vec2 split = out_ * 0.022 * shock + vec2(jump, 0.0);
	vec3 color = vec3(texture(TEXTURE, at + split).r, texture(TEXTURE, at).g, texture(TEXTURE, at - split).b);
	if (sway > 0.01) {
		color = mix(color, texture(TEXTURE, at + vec2(sin(TIME * 0.9), cos(TIME * 0.7)) * 0.010 * sway).rgb, 0.45 * sway);
	}
	if (colors > 0.0) {
		float turn = (sin(TIME * 0.5) + out_.x * 1.5) * 1.6 * colors;
		vec3 axis = vec3(0.57735);
		color = color * cos(turn) + cross(axis, color) * sin(turn) + axis * dot(axis, color) * (1.0 - cos(turn));
	}
	float edge = length(out_ * vec2(1.0, 0.85));
	if (dark > 0.0) {
		float arms = 0.5 + 0.5 * sin(atan(out_.y, out_.x) * 8.0 + sin(edge * 14.0 - TIME * 0.8) * 1.4);
		color *= 1.0 - dark * smoothstep(0.62 - 0.26 * arms, 0.80 - 0.20 * arms, edge) * 0.92;
	}
	if (frost > 0.0) {
		float ice = smoothstep(0.42, 0.72, edge + 0.16 * noise(UV * vec2(34.0, 20.0)) + 0.08 * noise(UV * vec2(120.0, 70.0)));
		color = mix(color * vec3(0.90, 1.02, 1.10), vec3(0.75, 0.92, 1.0), ice * frost * 0.60);
	}
	COLOR = vec4(max(color, vec3(0.0)), 1.0);
}
