// The shape of the kraken, for its skin and for the way it looks in the Gunner's window.
//
// The body only breathes and waves its fins. The beak opens and shuts, and the lips around it
// follow. The arms move all the time: kraken.gd works out where their joints are, and a corner
// of the model only knows its arm, how far along it is and how thick the arm is there. See
// tools/build_kraken.py.

// The same as in kraken_arms.gd.
const int JOINTS = 16;
// How far each half of the beak opens, in radians, and how deep in the mouth it is while it is
// not needed, in meters.
const float OPENS = 0.60;
const float DRAWN_IN = 34.0;

uniform bool is_arms = false;
// Where the joints are, one arm after the other, and which way the back of the arm is there.
uniform vec4 joints[160];
uniform vec4 backs[160];
// How far the beak is shut, and how far it is out of the mouth, from 0 to 1.
uniform float bite = 0.0;
uniform float thrust = 1.0;

void bend_arm(inout vec3 vertex, inout vec3 normal, vec2 uv, float arm) {
	int first = int(arm * 255.0 + 0.5) * JOINTS;
	float at = uv.y * float(JOINTS - 1);
	int k = min(int(at), JOINTS - 2);
	vec3 a = joints[first + max(k - 1, 0)].xyz;
	vec3 b = joints[first + k].xyz;
	vec3 c = joints[first + k + 1].xyz;
	vec3 d = joints[first + min(k + 2, JOINTS - 1)].xyz;
	// A smooth curve through all joints, and which way it goes here.
	float t = at - float(k);
	float t2 = t * t;
	float t3 = t2 * t;
	vec3 start = (c - a) * 0.5;
	vec3 end = (d - b) * 0.5;
	vec3 middle = b * (2.0 * t3 - 3.0 * t2 + 1.0) + start * (t3 - 2.0 * t2 + t) + c * (3.0 * t2 - 2.0 * t3) + end * (t3 - t2);
	vec3 way = normalize((b - c) * (6.0 * t2 - 6.0 * t) + start * (3.0 * t2 - 4.0 * t + 1.0) + end * (3.0 * t2 - 2.0 * t));
	vec3 side = normalize(cross(way, mix(backs[first + k].xyz, backs[first + k + 1].xyz, t)));
	vec3 back = cross(side, way);
	normal = side * cos(uv.x * TAU) + back * sin(uv.x * TAU);
	vertex = middle + normal * vertex.x;
}

// The lips make room for the beak when it opens, and close around it when it is drawn in.
void move_lips(inout vec3 vertex) {
	vec2 wide = mix(vec2(0.60), mix(vec2(1.0, vertex.y > 0.0 ? 1.24 : 1.34), vec2(0.96, 0.99), bite), thrust);
	vertex.xy *= mix(vec2(1.0), wide, smoothstep(44.0, -14.0, vertex.z));
}

void move_body(inout vec3 vertex, vec2 uv2, float time) {
	float breath = sin(time * 1.15 - vertex.z * 0.009);
	vertex.xy *= 1.0 + 0.035 * breath * smoothstep(120.0, 260.0, vertex.z) * (1.0 - uv2.x);
	move_lips(vertex);
	vertex.y += uv2.x * uv2.x * 44.0 * sin(time * 1.7 - vertex.z * 0.020 - uv2.x * 1.2);
}

// Everything in the mouth. For the beak, `hinge` is where its half turns: how high and how deep.
// That is above the middle for the upper half and below it for the lower one.
void move_maw(inout vec3 vertex, inout vec3 normal, bool is_beak, vec2 hinge) {
	if (!is_beak) {
		move_lips(vertex);
		return;
	}
	float angle = OPENS * (1.0 - bite) * sign(hinge.x);
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vertex.yz = hinge + turn * (vertex.yz - hinge) + vec2(0.0, DRAWN_IN * (1.0 - thrust));
	normal.yz = turn * normal.yz;
}
