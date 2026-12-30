shader_type spatial;
// The mouth of the kraken: a throat that glows deep inside, and rings of teeth that turn
// inwards when it bites. See tools/build_kraken.py for what is in the model.
render_mode diffuse_burley;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

// How far the mouth is closed, from 0 to 1.
uniform float bite : hint_range(0.0, 1.0) = 0.0;
uniform float rage : hint_range(0.0, 1.0) = 0.0;
uniform float decay : hint_range(0.0, 1.0) = 0.0;

varying float is_tooth;
varying float depth;
varying vec3 spot;

void vertex() {
	spot = VERTEX;
	is_tooth = step(0.9995, UV.y);
	depth = UV.y;
	if (is_tooth > 0.5) {
		vec3 out_ = vec3(cos(UV.x * TAU), sin(UV.x * TAU), 0.0);
		vec3 axis = vec3(-out_.y, out_.x, 0.0);
		vec3 hinge = out_ * UV2.x + vec3(0.0, 0.0, UV2.y);
		// Out of the mouth to begin with, and across it when it is shut.
		float angle = mix(-0.12, 1.45, bite);
		vec3 arm = VERTEX - hinge;
		float s = sin(angle);
		float c = cos(angle);
		VERTEX = hinge * vec3(vec2(1.0 - 0.22 * bite), 1.0) + arm * c + cross(axis, arm) * s + axis * dot(axis, arm) * (1.0 - c);
		NORMAL = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
		depth = length(arm);
	} else {
		VERTEX.xy *= 1.0 - 0.30 * bite * smoothstep(60.0, -14.0, VERTEX.z);
	}
}

void fragment() {
	float grain = noise(spot * 0.5);
	if (decay > 0.0 && noise(spot * 0.09) * 0.7 + grain * 0.3 < decay * 1.15 - 0.05) {
		discard;
	}
	if (is_tooth > 0.5) {
		ALBEDO = to_albedo(mix(vec3(0.36, 0.24, 0.20), vec3(0.86, 0.80, 0.66), smoothstep(1.0, 9.0, depth)) * (0.8 + 0.3 * grain));
		ROUGHNESS = 0.35;
		SPECULAR = 0.6;
	} else {
		// Folds that run down the throat, and a glow from below.
		float folds = 0.5 + 0.5 * sin(UV.x * TAU * 18.0 + sin(depth * 14.0) * 1.5);
		float swallow = 0.5 + 0.5 * sin(depth * 38.0 - TIME * 3.0);
		ALBEDO = to_albedo(mix(vec3(0.24, 0.05, 0.08), vec3(0.44, 0.12, 0.14), folds) * (1.0 - 0.6 * depth));
		ROUGHNESS = 0.65;
		SPECULAR = 0.15;
		EMISSION = to_albedo(vec3(1.0, 0.24, 0.05) * smoothstep(0.12, 0.95, depth) * (0.35 + 0.65 * rage) * (0.55 + 0.45 * swallow) * (0.7 + 0.5 * folds));
	}
}
