shader_type spatial;
// Everybody and everything that moves in the space bar. See bar/folk.gd and tools/build_folk.py.
//
// COLOR: which paint a surface has, how much light gets there, and how much of the second skin shows.
render_mode unshaded, fog_disabled;

#include "res://assets/shaders/color.gdshaderinc"
#include "res://assets/shaders/bar_light.gdshaderinc"

// Skin, second skin, cloth, second cloth, leather, metal, eyes, whatever glows, and the bartender's face.
// The last number is how much it shines.
uniform vec4 paints[9];
// Where the bartender looks, how far its eyes are open, and how much it smiles.
uniform vec4 face = vec4(0.0, 0.0, 1.0, 0.5);

const int SKIN = 0;
const int EYE = 6;
const int GLOWS = 7;
const int FACE = 8;

varying flat int kind;
varying vec2 more;
varying vec3 light;
varying vec3 place;
varying vec3 across;

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	more = COLOR.gb;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = normalize(mat3(MODEL_MATRIX) * NORMAL);
	light = light_at(place, across);
}

void fragment() {
	vec4 paint = paints[kind];
	vec3 normal = normalize(across);
	vec3 look = normalize(place - CAMERA_POSITION_WORLD);
	float facing = clamp(-dot(look, normal), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 color;
	if (kind == GLOWS) {
		color = paint.rgb * (0.55 + 0.75 * more.y) * (0.75 + 0.45 * facing);
	} else if (kind == FACE) {
		// Two eyes made of small lamps.
		vec2 grid = vec2(UV.x * 21.0, UV.y * 9.0);
		vec2 at = (floor(grid) + 0.5) / vec2(21.0, 9.0) - vec2(face.x * 0.22, 0.5 + face.y * 0.16);
		at.x = abs(at.x) - 0.40;
		float eye = length(at * vec2(1.0, 0.62 / max(face.z, 0.06))) - 0.17;
		float smile = face.w * 0.9 * at.x * at.x * 4.0;
		eye = max(eye, -(at.y + 0.26 - face.w * 0.20 + smile));
		float lamp = smoothstep(0.50, 0.25, length(fract(grid) - 0.5));
		color = paint.rgb * mix(0.03, 1.5, step(eye, 0.0)) * lamp + vec3(0.010, 0.014, 0.018);
		color += pow(1.0 - facing, 4.0) * light * 0.5;
	} else {
		vec3 base = kind == SKIN ? mix(paint.rgb, paints[1].rgb, more.y) : paint.rgb;
		color = base * light * more.x;
		// Light from behind shows at the edges.
		color += (base * 0.5 + 0.06) * rim * light * more.x;
		if (paint.a > 0.3) {
			vec3 mirrored = reflect(look, normal);
			vec3 seen = reflections(place, mirrored, mix(0.5, 0.06, paint.a), 32);
			color += seen * mix(0.05, 0.7, rim) * paint.a * mix(vec3(1.0), clamp(base * 2.5 + 0.2, 0.0, 1.0), kind == EYE ? 0.0 : 0.6);
		}
	}
	float smoke = 1.0 - exp(-length(place - CAMERA_POSITION_WORLD) * 0.017);
	color = mix(color, vec3(0.085, 0.045, 0.105), smoke * (kind == GLOWS ? 0.3 : 1.0));
	ALBEDO = to_albedo(as_seen(color));
}
