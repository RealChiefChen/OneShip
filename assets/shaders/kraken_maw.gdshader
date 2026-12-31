shader_type spatial;
// The mouth of the kraken: folded lips, a throat that glows deep inside, and a beak like that of
// a squid. See tools/build_kraken.py for what is in the model, and kraken.gdshaderinc for how it
// moves.
render_mode diffuse_burley;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/kraken.gdshaderinc"

uniform float rage : hint_range(0.0, 1.0) = 0.0;
uniform float decay : hint_range(0.0, 1.0) = 0.0;

const vec3 GLOW = vec3(1.0, 0.24, 0.05);

varying vec3 spot;
varying float is_beak;

void vertex() {
	spot = VERTEX;
	is_beak = step(0.975, UV.y);
	move_maw(VERTEX, NORMAL, is_beak > 0.5, UV2);
}

// Horn is almost black at the tip, where it is old, and brown and thin at the other end. It has
// grown in layers, which show as fine lines.
void beak(vec2 uv, float grain, inout vec3 albedo, inout float roughness, inout float specular, inout vec3 light, float facing) {
	float inside = step(1.75, uv.y);
	float to_edge = clamp((uv.y - 1.0 - inside) * 2.0, 0.0, 1.0);
	float old = smoothstep(0.18, 0.80, uv.x + 0.10 * (grain - 0.5));
	float layers = uv.x * 30.0 + noise(spot * 0.07) * 3.0;
	float line = smoothstep(0.9, 0.0, abs(fract(layers) - 0.5) * 2.0) * smoothstep(0.7, 0.2, fwidth(layers)) * noise(spot * 0.16 + 5.0);
	vec3 horn = mix(vec3(0.66, 0.40, 0.20), vec3(0.26, 0.16, 0.13), old);
	horn = mix(horn, vec3(0.80, 0.56, 0.30), pow(to_edge, 5.0) * (0.75 - 0.40 * old));
	albedo = horn * (0.80 + 0.30 * grain) * (1.0 - 0.34 * line) * (1.0 - 0.35 * inside);
	roughness = 0.26 + 0.22 * grain + 0.15 * line;
	specular = 0.55;
	// It is never quite dark, so that everybody can see its shape on the side away from the sun as
	// well. Light shines through where it is thin, and the glow from the throat falls on its inside.
	float rim = pow(1.0 - facing, 2.2);
	light = albedo * mix(vec3(0.13, 0.14, 0.17), vec3(0.22, 0.13, 0.11), rage);
	light += mix(vec3(0.16, 0.24, 0.32), vec3(0.52, 0.20, 0.10), rage) * rim * (0.5 + 0.5 * to_edge);
	light += GLOW * albedo * inside * (0.15 + 0.85 * rage) * smoothstep(0.85, 0.0, uv.x);
}

void fragment() {
	float grain = noise(spot * 0.5);
	float burnt = noise(spot * 0.09) * 0.7 + grain * 0.3 - decay * 1.15 + 0.05;
	if (decay > 0.0 && burnt < 0.0) {
		discard;
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 albedo;
	vec3 light;
	float roughness = 0.45;
	float specular = 0.3;
	if (is_beak > 0.5) {
		beak(UV, grain, albedo, roughness, specular, light, facing);
	} else {
		// The lips have the color of the skin outside, and get lighter and wet further in. Behind
		// them, folds run down the throat, with a glow from below.
		float depth = UV.y / 0.95;
		float lips = smoothstep(0.42, 0.22, depth);
		float folds = 0.5 + 0.5 * sin(UV.x * TAU * 24.0 + sin(depth * 14.0) * 1.5);
		float swallow = 0.5 + 0.5 * sin(depth * 38.0 - TIME * 3.0);
		vec3 throat = mix(vec3(0.24, 0.05, 0.08), vec3(0.44, 0.12, 0.14), folds) * (1.0 - 0.6 * depth);
		vec3 lip = mix(vec3(0.15, 0.09, 0.22), mix(vec3(0.52, 0.30, 0.46), vec3(0.66, 0.24, 0.27), rage), smoothstep(0.0, 0.14, depth));
		albedo = mix(throat, lip * (0.78 + 0.35 * grain), lips);
		light = GLOW * smoothstep(0.25, 0.95, depth) * (0.35 + 0.65 * rage) * (0.55 + 0.45 * swallow) * (0.7 + 0.5 * folds);
		light += lips * (albedo * mix(vec3(0.12, 0.13, 0.17), vec3(0.24, 0.10, 0.09), rage)
			+ mix(vec3(0.10, 0.16, 0.24), vec3(0.32, 0.07, 0.05), rage) * pow(1.0 - facing, 3.0) * 0.5);
	}
	light += vec3(1.0, 0.42, 0.10) * smoothstep(0.10, 0.0, burnt) * step(0.001, decay) * 2.0;
	ALBEDO = to_albedo(albedo);
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = to_albedo(light);
}
