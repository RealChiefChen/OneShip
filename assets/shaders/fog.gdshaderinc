// How thick the fog around the ship is. Include this in any see-through
// material that can be far away (flames, explosions, the gate's swirl) and
// multiply its light by fog_clear(). Solid things are handled for you by
// space_fog.gdshader.

// How far one can see, as a share of what is normal. That is 1, but a lot less inside of an
// ion storm, and always less in the Gunner's window than for the Pilot. world/universe.gd sets
// it for all shaders at once.
global uniform float visibility;
// Where the fog begins and where it ends then, in meters from the ship. These come from config.gd,
// and world/universe.gd sets them as well.
global uniform float fog_begins;
global uniform float fog_ends;

#define FOG_START (fog_begins * visibility)      // clear up to here
#define FOG_END (fog_ends * visibility)          // nothing is visible from here on
#define BLUR_END (fog_ends * 0.95 * visibility)  // as blurry as it gets

// Both of these begin so gently that nobody can tell where that is, and so they end.

// How hidden something is at this distance: 0 is clear, 1 is invisible.
float fog_amount(float meters) {
	return smoothstep(FOG_START, FOG_END, meters);
}

// How blurry it is: 0 is sharp, 1 is as blurry as it gets.
float fog_blur(float meters) {
	return smoothstep(FOG_START, BLUR_END, meters);
}

// The opposite: 1 is clear, 0 is invisible.
float fog_clear(float meters) {
	return 1.0 - fog_amount(meters);
}
