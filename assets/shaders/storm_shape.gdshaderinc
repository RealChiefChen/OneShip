// The surface of an ion storm. It is a ball with bumps, and waves roll over them all the time. Both are measured as a
// share of IonStorms.RADIUS, for a direction as seen from the middle of the storm. That is a direction in the world, no
// matter how the ship is turned.
//
// IonStorms.bumps() and waves() are exactly the same, and they decide where a storm really ends. So if you change
// something in here, change it there as well.

// How far the surface is away from the middle without waves: mostly between 0.8 and 1.2. `look` makes every storm
// different.
float storm_bumps(vec3 way, vec3 look) {
	vec3 p = way * 3.3 + look;
	p += 0.8 * sin(p.yzx * 1.3 + look.zxy);
	vec3 q = way * 7.8 + look.yzx + p * 0.4;
	float large = sin(p.x) * cos(p.y) + sin(p.y) * cos(p.z) + sin(p.z) * cos(p.x);
	float small = sin(q.x) * cos(q.y) + sin(q.y) * cos(q.z) + sin(q.z) * cos(q.x);
	return 1.0 + 0.095 * large + 0.062 * small;
}

// The outline of waves: narrow crests, and wide and shallow troughs. From -0.62 to 1, and zero on average.
vec3 storm_crests(vec3 phase) {
	return (exp(sin(phase)) - 1.2661) / 1.4522;
}

// How much higher it is because of the waves, at a time in seconds since the mission began: 0.066 at most. Most of that
// comes from one train of them that rolls all the way around the storm. The other two cross it and are lower.
float storm_waves(vec3 way, vec3 look, float clock) {
	vec3 course = normalize(sin(look.zxy * 3.0) + vec3(0.011, 0.023, 0.017));
	float bend = 0.9 * sin(dot(way, vec3(3.1, -4.3, 2.7)) + look.y);
	vec3 phase = vec3(dot(way, course) * 19.0 + bend, dot(way, course.yzx) * 15.0 - bend, dot(way, course.zxy) * 24.0);
	return dot(storm_crests(phase - clock * vec3(0.70, 0.52, 0.88)), vec3(0.042, 0.014, 0.010));
}

// How far the surface is away from the middle at that time.
float storm_surface(vec3 way, vec3 look, float clock) {
	return storm_bumps(way, look) + storm_waves(way, look, clock);
}
