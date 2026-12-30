shader_type particles;
// Drops, mist and lumps of the hose. Each is sent off by hand (emit_particle) with its own place,
// speed and colour. CUSTOM = size in m, how far through its life, a random number, how long it lives (0 .. 1).

uniform float weight = 9.8;
uniform float drag = 0.6;            // 1/s
uniform float ground = -100.0;       // m, nothing falls deeper

void process() {
	CUSTOM.y += DELTA / (LIFETIME * max(CUSTOM.w, 0.05));
	VELOCITY.y -= weight * DELTA;
	VELOCITY *= exp(-drag * DELTA);
	TRANSFORM[1].xyz = normalize(VELOCITY + vec3(0.0, 0.0001, 0.0));
	if (CUSTOM.y >= 1.0 || TRANSFORM[3].y < ground) {
		ACTIVE = false;
	}
}
