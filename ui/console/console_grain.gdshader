shader_type canvas_item;
// The pattern of the brushed metal behind the control panels. It is worked out only once,
// into a small picture that console_metal.gdshader uses. See console_backdrop.gd.

uniform vec2 panel_size = vec2(1280.0, 720.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 at = UV * panel_size;
	float brushed = noise(at * vec2(0.012, 1.1)) * 0.6 + noise(at * vec2(0.05, 0.45) + 40.0) * 0.4;
	float wear = noise(at * 0.011) * 0.6 + noise(at * 0.035) * 0.4;
	COLOR = vec4(vec3(0.54 * brushed + 0.46 * wear), 1.0);
}
