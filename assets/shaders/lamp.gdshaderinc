// Light from lamps that never move away from what they shine on, like the ones in the
// cockpit. A shader that adds it to EMISSION gets the same picture as with a real
// OmniLight3D for a fraction of the work, because Godot then does not have to look for
// lights at every pixel.

#include "res://assets/shaders/color.gdshaderinc"

// What one lamp adds to a spot, with the formulas that Godot has for an OmniLight3D.
// Places are as seen by the camera. `matte` is the color of the surface where it
// scatters light, `shiny` where it mirrors it. Use to_emission() on the sum.
vec3 light_from(vec3 lamp, vec3 light, float reach, vec3 spot, vec3 normal, vec3 view, vec3 matte, vec3 shiny, float roughness) {
	vec3 way = lamp - spot;
	float square = dot(way, way);
	float per_meter = inversesqrt(square);
	way *= per_meter;
	float left = square / (reach * reach);
	left = max(1.0 - left * left, 0.0);
	float facing = max(dot(normal, way), 0.0);

	vec3 middle = normalize(way + view);
	float across = max(dot(normal, middle), 0.0);
	float aside = 1.0 - clamp(dot(way, middle), 0.0, 1.0);
	float aside_square = aside * aside;
	float seen = max(dot(normal, view), 0.0001);
	float rough = roughness * roughness;
	float focus = rough / (1.0 - across * across * (1.0 - rough * rough));
	float shine = 0.5 * focus * focus / mix(2.0 * facing * seen, facing + seen, rough);
	vec3 mirrored = mix(shiny, vec3(min(50.0 * shiny.g, 1.0)), aside_square * aside_square * aside);
	return light * (left * left * per_meter * facing) * (matte + mirrored * shine);
}
