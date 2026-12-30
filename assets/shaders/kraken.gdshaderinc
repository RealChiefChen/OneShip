// The shape of the kraken, for its skin and for the way it looks in the Gunner's window.
//
// The body only breathes and waves its fins. The arms move all the time: kraken.gd works out
// where their joints are, and a corner of the model only knows its arm, how far along it is
// and how thick the arm is there. See tools/build_kraken.py.

// The same as in kraken.gd.
const int JOINTS = 12;

uniform bool is_arms = false;
// Where the joints are, one arm after the other, and which way the back of the arm is there.
uniform vec4 joints[120];
uniform vec4 backs[120];
// How far the mouth is closed, from 0 to 1.
uniform float bite = 0.0;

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

void move_body(inout vec3 vertex, vec2 uv2, float time) {
	float breath = sin(time * 1.15 - vertex.z * 0.009);
	vertex.xy *= 1.0 + 0.035 * breath * smoothstep(120.0, 260.0, vertex.z) * (1.0 - uv2.x);
	vertex.xy *= 1.0 - 0.30 * bite * smoothstep(40.0, -14.0, vertex.z);
	vertex.y += uv2.x * uv2.x * 44.0 * sin(time * 1.7 - vertex.z * 0.020 - uv2.x * 1.2);
}
