shader_type canvas_item;
// What the driver sees of the goggles: the soft edge of the frame, a faint reflection
// along it, and the dust that settles on the lens until the glove wipes it off.

uniform sampler2D dirt : filter_linear, repeat_disable;       // see lens.gd
#ifdef RAIN
uniform sampler2D behind : hint_screen_texture, filter_linear, repeat_disable;    // costs a copy of the screen
#endif
uniform float film = 0.0;            // the finest dust, a veil all over
uniform float rain = 0.0;            // drops on the glass
uniform float water = 0.0;           // a gush from a puddle, running down
uniform float seconds = 0.0;
uniform vec3 light = vec3(1.0);      // of the day, on the dirt
uniform vec2 slip = vec2(0.0);       // the goggles move on the face
uniform vec3 dust_color = vec3(0.6, 0.45, 0.3);
uniform vec2 sun = vec2(0.5, 0.2);   // on the screen
uniform float glare = 0.0;           // 1 = looking into the sun
uniform float aspect = 1.78;

#ifdef RAIN
float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float waves(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}

// how thick the running water is: broad tongues, thinner threads in them
float sheet(vec2 q) {
	q.x += 0.25 * waves(q * 1.7 + 3.0);
	return 0.62 * waves(vec2(q.x * 4.2, q.y * 1.3 - seconds * 1.5)) + 0.38 * waves(vec2(q.x * 13.0 + 7.0, q.y * 2.6 - seconds * 2.6));
}
#endif

void fragment() {
	vec2 at = UV - slip * 0.5;            // everything on the lens moves with it
	vec2 p = at * 2.0 - 1.0;
	// the opening: wide, flat sides, a dip for the nose
	float nose = 0.11 * exp(-pow(p.x / 0.20, 2.0)) * step(0.0, p.y);
	float d = pow(pow(abs(p.x) / 1.045, 5.0) + pow(abs(p.y + nose) / 1.09, 5.0), 0.2);
	float frame = smoothstep(0.955, 1.045, d);
	float sheen = smoothstep(0.90, 0.96, d) * (1.0 - smoothstep(0.96, 1.0, d));

	vec4 on = texture(dirt, clamp(at, 0.001, 0.999));
	float thick = on.a;
	vec3 earth = on.a > 0.004 ? on.rgb / on.a : dust_color;
	float veil = film * (0.05 + 0.16 * smoothstep(0.35, 1.0, d));
	// dust between the eye and the sun lights up
	float near_sun = glare * exp(-3.0 * length((UV - sun) * vec2(aspect, 1.0)));
	float cover = clamp(veil * (1.0 + 2.0 * near_sun) + thick * (mix(0.78, 1.0, smoothstep(0.55, 0.95, thick)) + 0.25 * near_sun), 0.0, 0.99);
	vec3 lit = mix(dust_color, earth, clamp(thick / max(veil + thick, 0.001), 0.0, 1.0)) * (0.82 + 0.9 * near_sun * (1.0 - 0.6 * thick)) * light;
	vec3 rim = (vec3(0.010, 0.010, 0.012) + vec3(0.05, 0.03, 0.012) * sheen) * min(light + 0.1, vec3(1.0));
	float a = max(cover, sheen * 0.16);
	vec3 c = mix(rim, lit, cover / max(a, 0.001));
#ifdef RAIN
	if (rain > 0.01 || water > 0.01) {
		// drops bend what is behind them; the big ones run down now and then
		vec2 bend = vec2(0.0);
		float wet = 0.0;
		for (int i = 0; i < 2; i++) {
			vec2 g = vec2(at.x * aspect, at.y) * (i == 0 ? vec2(9.0, 5.5) : vec2(24.0, 21.0));
			float col = floor(g.x);
			float h = fract(sin(col * 91.7 + float(i) * 13.0) * 4375.5);
			if (i == 0) { g.y -= seconds * (0.10 + 0.25 * h) + h * 7.0 + 0.25 * sin(seconds * (0.4 + h) + h * 20.0); }
			vec2 cell = floor(g);
			float life = i == 0 ? 1.0 : seconds * 0.12;
			vec2 r = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
			float age = i == 0 ? 0.0 : fract(life + r.x);
			vec2 f = fract(g) - 0.5 - (r - 0.5) * 0.5;
			f.x /= i == 0 ? 0.62 : 1.0;
			float size = (i == 0 ? 0.20 : 0.26) * (0.45 + 0.55 * r.y) * (1.0 - age * 0.6) * step(1.0 - rain * (i == 0 ? 0.45 : 0.55), fract(r.x * 7.3 + r.y));
			float in_it = smoothstep(size, size * 0.72, length(f));
			bend -= f / max(size, 0.01) * in_it * (i == 0 ? 0.045 : 0.022);
			wet = max(wet, in_it);
		}
		if (water > 0.01) {
			vec2 q = vec2(at.x * aspect, at.y);
			float need = mix(0.86, 0.30, sqrt(water));
			float t0 = sheet(q);
			float in_it = smoothstep(need, need + 0.16, t0);
			vec2 slope = vec2(sheet(q + vec2(0.012, 0.0)) - t0, sheet(q + vec2(0.0, 0.012)) - t0);
			bend += slope * 0.16 * in_it;
			wet = max(wet, in_it * 0.85);
		}
		if (wet > 0.01) {
			vec3 seen = textureLod(behind, clamp(SCREEN_UV + bend * vec2(1.0, 1.4), 0.0, 1.0), 0.0).rgb;
			seen = seen * (0.92 + 0.25 * bend.y * 20.0) + 0.02 * light;
			c = mix(mix(c, seen, 1.0 - a), mix(seen, c, a * 0.6), wet);
			a = max(a, wet);
		}
	}
#endif
	COLOR = vec4(mix(c, rim, frame), mix(a, 0.985, frame));
}
