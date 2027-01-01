shader_type spatial;
// How much space is ionized on a disc through the ion map. The lighter, the more. It is the same sum
// as in IonStorms.ionization_at(): one inside of a storm, and half as much with every step away from
// its edge. Every line is where it has halved once more. One unit is as far as the map reaches. The edge moves,
// because there are waves on the surface of a storm.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/ions.gdshaderinc"

varying vec3 place;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(place);
	if (away > 1.0) {
		discard;
	}
	float edge = 1000.0;
	vec3 middle = vec3(0.0);
	for (int i = 0; i < storm_count; i++) {
		float gap = to_edge(place, i);
		if (gap < edge) {
			edge = gap;
			middle = storms[i];
		}
	}
	// How wide a pixel is here.
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	float amount = exp2(-max(edge, 0.0) / doubles_every);
	vec3 color = color_of(sqrt(amount));
	if (edge < 0.0) {
		// Inside it is all the same. It only churns, so that it does not look like a flat disc.
		vec2 drift = (place.xz - middle.xz) * 11.5;
		float churn = 0.0;
		float size = 0.52;
		for (int i = 0; i < 4; i++) {
			churn += size * noise(drift + TIME * 0.05 * (float(i) - 1.4));
			// Every layer is turned a little, so that nobody can see the squares that it is made of.
			drift = mat2(vec2(1.25, 1.62), vec2(-1.62, 1.25)) * drift + 7.3;
			size *= 0.5;
		}
		color *= 0.50 + 0.52 * smoothstep(0.20, 0.80, churn);
	} else {
		float steps = edge / doubles_every;
		float to_line = abs(fract(steps + 0.5) - 0.5) * doubles_every / pixel;
		float line = smoothstep(1.1, 0.3, to_line) * step(0.5, steps) * step(steps, 6.5);
		color += vec3(0.20, 0.17, 0.32) * line * (0.35 + 0.65 * sqrt(amount));
	}
	// The edge of the storm itself.
	color = mix(color, vec3(0.97, 0.95, 1.0), smoothstep(1.6, 0.6, abs(edge) / pixel) * 0.9);
	ALBEDO = to_albedo(color);
}
