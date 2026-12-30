shader_type spatial;
// Lightning that jumps through space around the ship in an ion storm. Each bolt is a ribbon that
// goes from the origin of its transform to the end of its y axis. The other two axes are the ways
// in which it can be off that line. See storm_particles.gd.
//
// INSTANCE_CUSTOM: a number that decides its shape, how bright it is, and how wide in meters.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/fog.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.56, 0.62, 1.0);

varying flat float light;
varying float hidden;

// How far a bolt is off the straight line at this point of it, from -1 to 1.
float jag(float along, float number) {
	return (noise(vec3(along * 5.0, number, 0.5)) - 0.5) * 1.2
		+ (noise(vec3(along * 13.0, number, 7.5)) - 0.5) * 0.6
		+ (noise(vec3(along * 31.0, number, 3.5)) - 0.5) * 0.25;
}

vec3 point_on(mat4 bolt, float along, float number) {
	float loose = length(bolt[1].xyz) * 0.30 * sin(PI * clamp(along, 0.0, 1.0));
	return bolt[3].xyz + bolt[1].xyz * along + (bolt[0].xyz * jag(along, number) + bolt[2].xyz * jag(along, number + 40.0)) * loose;
}

void vertex() {
	float number = INSTANCE_CUSTOM.x;
	light = INSTANCE_CUSTOM.y;
	vec3 at = point_on(MODEL_MATRIX, UV.y, number);
	vec3 way = point_on(MODEL_MATRIX, UV.y + 0.02, number) - point_on(MODEL_MATRIX, UV.y - 0.02, number);
	vec3 side = normalize(cross(way, at - CAMERA_POSITION_WORLD));
	VERTEX = at + side * (UV.x - 0.5) * INSTANCE_CUSTOM.z * (1.0 - 0.6 * UV.y);
	hidden = fog_amount(distance(at, CAMERA_POSITION_WORLD));
}

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	float thread = smoothstep(0.16, 0.03, off);
	float glow = pow(max(1.0 - off, 0.0), 3.0);
	ALBEDO = to_albedo((from_picker(color) * glow * 0.8 + vec3(0.95, 0.97, 1.0) * thread * 2.4) * light * (1.0 - hidden));
}
