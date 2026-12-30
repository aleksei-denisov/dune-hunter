shader_type spatial;
render_mode cull_disabled;
// Everything on the carrier. COLOR = paint, COLOR.a = 0.8 canvas; UV = roughness, metal;
// UV2.x = how well mud sticks (-1 = inside the cab, never .. 1), UV2.y = lamp.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform mat4 to_car;                 // world to the carrier, y = 0 where the tracks stand
uniform float crust = 0.0;           // 0 .. 1 mud on the hull
uniform float caked = 0.0;           // 0 .. 1 mud on this part whatever its height (tracks, wheels)
uniform float mired = -1.0;          // m, mud stood this high
uniform float wash = -1.0;           // m, water stood this high a moment ago
uniform vec3 mud_color = vec3(0.112, 0.080, 0.054);
uniform float mud_wet = 1.0;
uniform vec3 lit = vec3(0.0);
global uniform float wetness;
varying vec3 own;
varying vec3 own_n;
varying vec3 car;
varying vec3 up_n;
varying vec3 ex;
varying vec3 ey;
varying vec3 ez;

float packs(vec3 at, vec3 n) {
	float low = 1.0 - smoothstep(0.35, 1.75, at.y);
	float line = mired + 0.07 * sin(at.z * 5.3) * sin(at.z * 1.9 + at.x);
	return 0.75 * smoothstep(line + 0.10, line - 0.04, at.y) + caked + crust * (0.45 + 1.0 * low + 0.18 * smoothstep(-2.0, 2.4, at.z)) + 0.10 * crust * max(n.y, 0.0);
}

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	car = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (UV2.x > -0.9) {
		vec3 p = VERTEX;
		float lump = 0.5 + 0.5 * sin(p.x * 31.0 + 1.7 * sin(p.z * 19.0)) * sin(p.y * 37.0 + 1.3 * sin(p.x * 23.0)) * sin(p.z * 28.0 + 1.9 * sin(p.y * 17.0));
		VERTEX += NORMAL * smoothstep(0.5, 1.3, packs(car, up_n)) * (0.002 + 0.016 * lump) * (0.6 + 0.4 * UV2.x);
	}
	ex = MODELVIEW_NORMAL_MATRIX[0];
	ey = MODELVIEW_NORMAL_MATRIX[1];
	ez = MODELVIEW_NORMAL_MATRIX[2];
}

void fragment() {
	vec3 a = abs(own_n);
	bool sx = a.x > a.y && a.x > a.z;
	vec2 q = sx ? own.zy : (a.y > a.z ? own.xz : own.xy);
	float coarse = texture(grain, q * 0.55).r;
	float mid = texture(grain, q * 1.9 + 0.2).r;
	float fine = texture(grain, q * 7.0).r;
	float away = length(VERTEX);
	vec3 col = COLOR.rgb;
	float rough = clamp(UV.x + (fine - 0.5) * 0.20 + (coarse - 0.5) * 0.18, 0.12, 1.0);
	float metal = UV.y;
	bool inside = UV2.x < -0.9 || !FRONT_FACING;
	float canvas = step(0.76, COLOR.a) * step(COLOR.a, 0.84);
	vec2 g = vec2(0.0);
	col *= 0.82 + 0.36 * coarse;
	if (canvas > 0.5) {
		float e = 0.012;
		vec2 c = q * vec2(0.9, 0.55);
		g += vec2(texture(grain, c + vec2(e, 0.0)).r - texture(grain, c - vec2(e, 0.0)).r, texture(grain, c + vec2(0.0, e)).r - texture(grain, c - vec2(0.0, e)).r) * 0.55;
		float seen = 1.0 - smoothstep(1.5, 4.0, away);
		col *= 1.0 + 0.10 * seen * sin(q.x * 1800.0) * sin(q.y * 1800.0) + 0.35 * (mid - 0.5);
	} else if (metal < 0.3) {
		// old paint: faded, chipped down to primer and rust, pressed plates are never flat
		col = mix(col, col * vec3(1.22, 1.20, 1.10) + 0.006, smoothstep(0.45, 0.75, mid) * 0.35);
		float chip = smoothstep(0.735, 0.755, 0.62 * fine + 0.38 * mid + 0.10 * coarse) * smoothstep(0.03, 0.08, COLOR.g) * (inside ? 0.35 : 1.0);
		vec3 bare = mix(vec3(0.10, 0.040, 0.018), vec3(0.16, 0.15, 0.13), smoothstep(0.5, 0.7, mid));
		col = mix(col, bare, chip * 0.7);
		rough = mix(rough, 0.8, chip);
		float e = 0.02;
		vec2 c = q * 0.42;
		g += vec2(texture(grain, c + vec2(e, 0.0)).r - coarse * 0.0 - texture(grain, c - vec2(e, 0.0)).r, texture(grain, c + vec2(0.0, e)).r - texture(grain, c - vec2(0.0, e)).r) * 0.10;
	} else {
		// worn iron, brown in the hollows
		col = mix(col, vec3(0.085, 0.042, 0.022), smoothstep(0.40, 0.68, mid) * 0.65);
		metal *= 1.0 - 0.7 * smoothstep(0.40, 0.68, mid);
	}
	vec3 world_up = normalize(up_n) * (FRONT_FACING ? 1.0 : -1.0);
	float spec = 0.45;
	if (!inside) {
		// thin dirt everywhere, streaks where rain ran down
		float streak = sx || a.z > a.y ? texture(grain, vec2((sx ? own.z : own.x) * 2.6, own.y * 0.16)).r : mid;
		float film = clamp((0.25 + 0.9 * crust) * (0.35 + 0.75 * smoothstep(0.35, 0.7, streak)) * (1.1 - 0.45 * smoothstep(0.6, 1.8, car.y)), 0.0, 0.85);
		col = mix(col, mud_color * 2.1, film * 0.75);
		rough = mix(rough, 0.92, film * 0.8);
		metal *= 1.0 - film;
		float damp = max(wetness * 0.8, smoothstep(0.06, -0.04, car.y - wash));
		col *= 1.0 - 0.38 * damp;
		rough = mix(rough, 0.22, damp * 0.8);
		// mud, centimetres of it
		float n0 = texture(grain, q * 1.1 + 0.13).r;
		float n1 = texture(grain, q * 3.7 + 0.41).r;
		float h = 0.45 * n0 + 0.35 * n1 + 0.20 * fine;
		float amount = packs(car, world_up) * (1.0 + 0.35 * UV2.x);
		float m = amount * 1.45 + (h - 0.5) * 1.5 * (1.0 - 0.35 * min(amount, 1.0)) - 0.66;
		float on = smoothstep(0.0, 0.10, m);
		if (on > 0.0) {
			float close = 1.0 - smoothstep(8.0, 20.0, away);
			float e = 0.02;
			// seen along the surface bumps would only glitter
			float flat_ = smoothstep(0.05, 0.65, abs(dot(normalize(VERTEX), NORMAL)));
			g = mix(g, vec2(texture(grain, q * 1.1 + 0.13 + vec2(e, 0.0)).r - n0, texture(grain, q * 1.1 + 0.13 + vec2(0.0, e)).r - n0) * 1.7 * flat_
					+ vec2(texture(grain, q * 3.7 + 0.41 + vec2(e, 0.0)).r - n1, texture(grain, q * 3.7 + 0.41 + vec2(0.0, e)).r - n1) * 1.5 * close * flat_, on);
			float deep = smoothstep(0.30, 0.68, h);
			vec3 mud = mud_color * mix(0.75, 1.30, deep) * (0.92 + 0.16 * fine);
			mud = mix(mud * 1.9, mud, mud_wet);
			col = mix(col, mud, on);
			rough = mix(rough, mix(0.95, 0.46 + 0.30 * n1 + 0.25 * (1.0 - flat_), mud_wet), on);
			metal *= 1.0 - on;
			spec = mix(spec, 0.30, on);
			AO = mix(1.0, 0.62 + 0.38 * deep, on);
		}
	}
	vec3 push = sx ? ez * g.x + ey * g.y : (a.y > a.z ? ex * g.x + ez * g.y : ex * g.x + ey * g.y);
	NORMAL = normalize(NORMAL - push * (FRONT_FACING ? 1.0 : -1.0));
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = lit * UV2.y;
}
