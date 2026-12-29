// How brightly a cockpit light is lit at this moment, from 0 to 1. Every light
// in the model carries its own pattern: COLOR.a is the kind, UV2.x shifts it in
// time and UV2.y is its speed.

// 1 while something is badly wrong with the ship. Sets off the alarm lights.
uniform float alarm : hint_range(0.0, 1.0) = 0.0;
// Power reaching the cockpit. When it is low, the lights are dim.
uniform float power : hint_range(0.0, 1.5) = 1.0;

float supply() {
	return power > 0.0 ? clamp(power * 1.6, 0.25, 1.0) : 0.0;
}

float blink(float time, float kind, float shift, float speed) {
	float cycle = fract(time * speed + shift);
	float lit = 1.0;                                    // always on
	if (kind > 0.9) {                                   // alarm
		lit = alarm * step(fract(time * 1.8), 0.55);
	} else if (kind > 0.3) {                            // a short flash
		lit = smoothstep(0.0, 0.03, cycle) * (1.0 - smoothstep(0.12, 0.24, cycle));
	} else if (kind > 0.1) {                            // on for half of the time
		lit = smoothstep(0.0, 0.06, cycle) * (1.0 - smoothstep(0.50, 0.60, cycle));
	}
	return lit * supply();
}
