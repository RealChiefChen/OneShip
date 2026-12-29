shader_type canvas_item;
// The brushed metal behind the control panels, with a darker hood along the top
// where the objective and station tabs sit.

uniform vec3 metal : source_color = vec3(0.105, 0.122, 0.148);
// Height of the hood in interface pixels.
uniform float hood = 106.0;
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
	vec3 color = metal * (0.80 + 0.26 * brushed + 0.22 * wear);
	float down = UV.y;
	color *= mix(1.15, 0.72, down);
	float side = abs(UV.x - 0.5) * 2.0;
	color *= 1.0 - 0.35 * side * side;
	// The hood, its shadow, and the bright edge between them.
	float under = at.y - hood;
	color *= mix(1.0, 0.42, step(under, 0.0));
	color *= 1.0 - 0.45 * exp(-max(under, 0.0) / 14.0) * step(0.0, under);
	color += vec3(0.16, 0.19, 0.23) * smoothstep(1.6, 0.0, abs(under));
	COLOR = vec4(color, 1.0);
}
