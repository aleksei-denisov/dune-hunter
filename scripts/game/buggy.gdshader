shader_type spatial;
render_mode cull_disabled;
// Everything on the buggy. COLOR = colour, UV = roughness and metal, UV2.x = how well
// dust sticks here (-1 .. 1), UV2.y = lamp. COLOR.a = 0.9 leather, 0.8 cloth, 0.7 knit, 0.96 the
// case of an instrument: mud lies thin on it. The dust lies on top of all of it.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D hide : repeat_enable, filter_linear_mipmap;     // pores of leather
uniform mat4 to_car;                 // world to the buggy's own frame, y = 0 at its belly
uniform float dust = 0.0;            // 0 washed .. 1 a long day in the dunes
uniform vec3 dust_color = vec3(0.5, 0.35, 0.2);
uniform vec4 jet = vec4(0.0);         // the washer (see Washer.mask): row, half its height, how far along, which way; half 0 = off
uniform float soaked = 0.0;          // 1 = dripping after the wash
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 lit = vec3(0.0);        // light of the lamps of this part

uniform vec3 ground_sun = vec3(0.0);  // light that comes back from the ground around, where the sun shines on it
uniform vec3 ground_sky = vec3(0.0);  // and where only the sky does

uniform float crust = 0.0;           // 0 .. 1, mud or snow packed on, centimetres thick
uniform vec3 crust_color = vec3(0.2, 0.12, 0.07);
uniform float crust_wet = 1.0;       // fresh mud shines a little, snow and dry mud do not

// damage: what lies around a dent is pushed in, and a tyre without air lies flat on the ground
uniform vec4 dent_at[8];             // place on the buggy, how wide
uniform vec4 dent_push[8];           // m, how hard 0 .. 1
uniform int dents = 0;
instance uniform float bends = 0.0;  // 1 = frame and skins
instance uniform vec4 squash = vec4(0.0);     // ground below the wheel: its normal in the world, m from the hub; 0 = round

varying float hurt;
varying vec3 own;
varying vec3 car;
varying vec3 own_n;
varying vec4 straight;                // sleeves and trouser legs: the place on the cloth, w = 1
varying vec3 up_n;
varying vec3 ex;
varying vec3 ey;
varying vec3 ez;

// where the driver sits it stays thinner
float cabin(vec3 at) {
	return (1.0 - smoothstep(0.30, 0.40, abs(at.x))) * smoothstep(-1.05, -0.85, at.z) * (1.0 - smoothstep(0.65, 0.85, at.z)) * smoothstep(0.10, 0.20, at.y);
}

// 1 where the jet has been: all rows above, and this row behind it
float rinsed(vec3 at, float rag) {
	if (jet.y <= 0.0) {
		return 0.0;
	}
	float above = smoothstep(-0.03, 0.05, at.y - jet.x - jet.y + rag * 0.5);
	float row = smoothstep(-0.03, 0.05, at.y - jet.x + jet.y + rag * 0.5);
	return max(above, row * smoothstep(-0.05, 0.07, (jet.z - at.z) * jet.w + rag));
}

float packs(vec3 at, float up) {
	return 0.95 + 0.45 * (1.0 - smoothstep(0.0, 1.1, at.y)) + 0.15 * smoothstep(-1.6, 1.7, at.z) + 0.22 * max(up, 0.0) - 0.55 * cabin(at);
}

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	straight = CUSTOM0;
	car = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hurt = 0.0;
	if (bends > 0.5 && dents > 0) {
		vec3 by = vec3(0.0);
		for (int i = 0; i < dents; i++) {
			float w = 1.0 - smoothstep(0.10, 1.0, distance(car, dent_at[i].xyz) / dent_at[i].w);
			by += dent_push[i].xyz * w;
			hurt = max(hurt, w * dent_push[i].w);
		}
		// bent metal is not smooth
		vec3 p = car * 11.0;
		by += vec3(sin(p.y + 1.3 * sin(p.z)), sin(p.z + 1.7 * sin(p.x)), sin(p.x + 1.1 * sin(p.y))) * 0.009 * hurt;
		VERTEX += by;
	}
	if (squash.w > 0.0) {
		vec3 n = transpose(mat3(MODEL_MATRIX)) * squash.xyz;
		float down = -dot(VERTEX, n);
		float over = max(down - squash.w, 0.0);
		VERTEX += n * over;
		VERTEX.x += sign(VERTEX.x) * (0.45 * over + 0.030 * smoothstep(squash.w - 0.13, squash.w - 0.01, down));
	}
	up_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (crust > 0.01) {
		// lumpy, and the same on both sides of an edge
		vec3 p = VERTEX;
		float lump = 0.5 + 0.5 * sin(p.x * 31.0 + 1.7 * sin(p.z * 19.0)) * sin(p.y * 37.0 + 1.3 * sin(p.x * 23.0)) * sin(p.z * 28.0 + 1.9 * sin(p.y * 17.0));
		float thick = smoothstep(0.25, 1.0, crust * packs(car, up_n.y)) * (0.004 + 0.021 * lump);
		thick *= (1.0 - smoothstep(1.45, 1.6, car.y));       // the whip stays thin
		// gloves and sleeves would swell, a case would grow through its own screen
		thick *= COLOR.a < 0.98 || CUSTOM0.w > 1.5 ? 0.0 : 1.0 - 0.75 * cabin(car);
		thick *= 1.0 - rinsed(car, 0.0);
		VERTEX += NORMAL * thick;
	}
	ex = MODELVIEW_NORMAL_MATRIX[0];
	ey = MODELVIEW_NORMAL_MATRIX[1];
	ez = MODELVIEW_NORMAL_MATRIX[2];
	if (IN_SHADOW_PASS && COLOR.a < 0.95) {
		VERTEX -= NORMAL * 0.010;        // cloth and leather must not shade themselves in dots
	}
}

void fragment() {
	vec3 a = abs(own_n);
	vec3 own_at = own;
	if (straight.w > 1.5) {              // a hand: painted before its fingers move
		own_at = straight.xyz;
		a = vec3(straight.w < 2.5, straight.w > 2.5 && straight.w < 3.5, straight.w > 3.5);
	}
	vec2 q = a.x > a.y && a.x > a.z ? own_at.zy : (a.y > a.z ? own_at.xz : own_at.xy);
	if (straight.w > 0.5 && straight.w < 1.5) {
		q = vec2(atan(straight.x, straight.z) * 0.06, straight.y);
	}
	float coarse = texture(grain, q * 0.9).r;
	float fine = texture(grain, q * 5.0).r;
	vec3 col = COLOR.rgb;
	float rough = UV.x;
	float metal = UV.y;
	// used, not new: fine wear in the finish
	rough = clamp(rough + (fine - 0.5) * 0.22 + (coarse - 0.5) * 0.15, 0.08, 1.0);
	col *= 0.93 + 0.14 * coarse;

	// cloth and leather: soft creases, and from close by the weave, the ribs and the pores
	float cloth = smoothstep(0.54, 0.58, UV.x) * (1.0 - step(0.05, UV.y));
	float leather = step(0.86, COLOR.a) * step(COLOR.a, 0.94);
	float knit = step(0.66, COLOR.a) * step(COLOR.a, 0.74);
	float woven = step(0.76, COLOR.a) * step(COLOR.a, 0.84);
	float away = length(VERTEX);
	float near = cloth * (1.0 - smoothstep(1.5, 5.0, away));
	if (near > 0.01) {
		float e = 0.004;
		vec2 g = vec2(texture(grain, (q + vec2(e, 0.0)) * vec2(2.6, 1.5)).r - texture(grain, (q - vec2(e, 0.0)) * vec2(2.6, 1.5)).r,
				texture(grain, (q + vec2(0.0, e)) * vec2(2.6, 1.5)).r - texture(grain, (q - vec2(0.0, e)) * vec2(2.6, 1.5)).r) * mix(1.7, 0.8, leather + knit + woven);
		// no finer than the picture can show
		float dot_size = max(length(fwidth(q)), 0.00001);
		if (woven > 0.5) {               // twill: slanting lines, threads of slightly different colour
			float seen = 1.0 - smoothstep(0.25, 0.55, dot_size / 0.0021);
			float line = (q.x + q.y) * TAU / 0.0021;
			g += vec2(cos(line)) * 0.13 * seen;
			col *= 1.0 + 0.10 * sin(line) * seen + 0.20 * (texture(grain, q * vec2(31.0, 9.0)).r - 0.5) + 0.22 * (texture(grain, q * 3.1 + 0.3).r - 0.5);
		} else if (knit > 0.5) {         // ribs along the arm
			float seen = 1.0 - smoothstep(0.25, 0.55, dot_size / 0.0032);
			float line = q.x * TAU / 0.0032;
			g.x += cos(line) * 0.34 * seen;
			col *= 1.0 + 0.40 * sin(line) * seen;
		} else if (leather > 0.5) {
			float seen = 1.0 - smoothstep(0.0010, 0.0035, dot_size);
			vec2 h = q * 11.0;
			float w = 0.012;
			float pore = texture(hide, h).r;
			g += vec2(texture(hide, h + vec2(w, 0.0)).r - texture(hide, h - vec2(w, 0.0)).r, texture(hide, h + vec2(0.0, w)).r - texture(hide, h - vec2(0.0, w)).r) * 0.75 * seen;
			col *= mix(1.0, 0.72 + 0.50 * pore, seen);
			// used: rubbed pale and smooth here, dark with sweat there
			float worn = texture(grain, q * 3.7 + 0.55).r;
			col = mix(col, col * 1.45 + 0.012, smoothstep(0.50, 0.80, worn) * 0.28);
			col *= 1.0 - 0.16 * smoothstep(0.50, 0.25, worn);
			rough = clamp(rough - 0.16 * smoothstep(0.50, 0.75, worn) + 0.10 * (1.0 - pore), 0.3, 1.0);
		}
		vec3 push = a.x > a.y && a.x > a.z ? ez * g.x + ey * g.y : (a.y > a.z ? ex * g.x + ez * g.y : ex * g.x + ey * g.y);
		// a crease on the side away from the sun must not catch its light: the shadow map
		// is too coarse there and lets it through in dots
		vec3 sun = normalize((VIEW_MATRIX * vec4(to_sun, 0.0)).xyz);
		float plain = dot(NORMAL, sun);
		vec3 creased = normalize(NORMAL - push * near * 0.8);
		float turned = dot(creased, sun);
		float most = mix(min(plain, 0.0), turned, smoothstep(0.12, 0.50, plain));
		NORMAL = normalize(creased - sun * max(turned - most, 0.0));
		// fibres stand up and catch the light along the outline
		col += (woven + knit) * (col * 0.8 + 0.010) * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	}

	if (hurt > 0.02) {                   // scraped along the ground: bare metal in the paint, creases
		float line = texture(grain, q * vec2(0.9, 13.0) + 0.21).r;
		float bare = smoothstep(0.66 - 0.17 * hurt, 0.72 - 0.17 * hurt, 0.6 * line + 0.4 * coarse);
		vec2 g = vec2(texture(grain, q * 1.9 + vec2(0.015, 0.0)).r - texture(grain, q * 1.9).r, texture(grain, q * 1.9 + vec2(0.0, 0.015)).r - texture(grain, q * 1.9).r) * 3.6 * hurt;
		NORMAL = normalize(NORMAL - (a.x > a.y && a.x > a.z ? ez * g.x + ey * g.y : (a.y > a.z ? ex * g.x + ez * g.y : ex * g.x + ey * g.y)));
		col = mix(col, vec3(0.30, 0.29, 0.28) * (0.6 + 0.7 * fine), bare);
		metal = mix(metal, 0.75, bare);
		rough = mix(rough, 0.48, bare);
	}

	float up = normalize(up_n).y * (FRONT_FACING ? 1.0 : -1.0);
	float low = 1.0 - smoothstep(-0.05, 0.75, car.y);
	float back = smoothstep(-1.6, 1.7, car.z);
	float reach = 0.30 + 0.45 * low + 0.25 * back + 0.35 * max(up, 0.0) + 0.55 * UV2.x;
	float gone = 0.0;
	float runs = 0.0;                    // water on its way down over what is still dirty
	if (jet.y > 0.0) {
		gone = rinsed(car, 0.55 * (texture(grain, vec2(car.x + car.z, car.y) * 1.3).r - 0.5) + 0.25 * (fine - 0.5));
		float been = max(step(0.5, jet.x < 1.2 ? 1.0 : 0.0), smoothstep(-0.1, 0.25, (jet.z - car.z) * jet.w));
		float line = texture(grain, vec2((car.x + car.z) * 2.3, car.y * 0.22 + TIME * 0.22)).r * 0.6 + texture(grain, vec2((car.x + car.z) * 6.1, car.y * 0.5 + TIME * 0.5)).r * 0.4;
		runs = (1.0 - gone) * been * (0.35 + 0.65 * smoothstep(0.42, 0.56, line)) * smoothstep(1.1, 0.1, jet.x - jet.y - car.y);
	}
	float film = clamp(dust * reach * 1.15, 0.0, 1.0) * (1.0 - gone) * (1.0 - 0.35 * runs);
	// a thin film first, then patches that cover
	float cover = film * 0.55 + smoothstep(0.35, 0.85, film * 1.25 + (coarse - 0.5) * 0.9 + (fine - 0.5) * 0.5) * 0.42;
	// cloth and leather take it evenly, as a bloom
	cover = clamp(mix(cover, film * (0.62 + 0.35 * fine + 0.25 * coarse), cloth), 0.0, 0.94);
	// hands at work rub it off again: the leather keeps its colour, its seams and its shape
	cover *= 1.0 - 0.50 * (leather + knit) - 0.20 * woven;
	col = mix(col, dust_color * (0.85 + 0.3 * fine), cover);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.95, clamp(cover * 1.5, 0.0, 1.0));
	METALLIC = metal * (1.0 - cover);
	SPECULAR = mix(0.5, 0.2, cover);
	EMISSION = lit * UV2.y * (1.0 - 0.6 * cover);

	if (crust > 0.01) {
		float close = 1.0 - smoothstep(7.0, 16.0, away);
		vec2 b0 = q * 1.7 + 0.13;
		vec2 b1 = q * 5.5 + 0.41;
		float n0 = texture(grain, b0).r;
		float n1 = texture(grain, b1).r;
		float n2 = texture(grain, q * 15.0).r;
		float h = 0.45 * n0 + 0.35 * n1 + 0.20 * n2;
		// it begins in patches low down and grows together
		float m = crust * packs(car, up) * 1.45 + (h - 0.5) * 2.0 * (1.0 - 0.55 * crust) - 0.62;
		m -= 0.62 * max(leather + knit, step(1.5, straight.w)) + 0.30 * woven + 3.0 * gone + 0.10 * runs;
		float on = smoothstep(0.0, mix(0.34, 0.09, smoothstep(0.25, 0.8, crust)), m) * (1.0 - 0.25 * (leather + knit));
		if (on > 0.0) {
			float e0 = 0.020;
			float e1 = 0.022;
			vec2 g = vec2(texture(grain, b0 + vec2(e0, 0.0)).r - n0, texture(grain, b0 + vec2(0.0, e0)).r - n0) * 1.7
					+ vec2(texture(grain, b1 + vec2(e1, 0.0)).r - n1, texture(grain, b1 + vec2(0.0, e1)).r - n1) * 2.6 * close;
			// smooth where it was thrown on wet and thick, crumbly elsewhere
			g *= (1.0 - 0.55 * smoothstep(0.45, 0.70, crust_color.g)) * mix(0.7, 2.1, smoothstep(0.38, 0.62, texture(grain, q * 0.7 + 0.77).r));
			vec3 push = a.x > a.y && a.x > a.z ? ez * g.x + ey * g.y : (a.y > a.z ? ex * g.x + ez * g.y : ex * g.x + ey * g.y);
			NORMAL = normalize(NORMAL - push * on);
			float deep = smoothstep(0.30, 0.68, h);          // hollows are darker
			float snowy = smoothstep(0.45, 0.70, crust_color.g);         // soft, and light even in its hollows
			vec3 mud = crust_color * mix(mix(0.55, 0.86, snowy), mix(1.15, 1.04, snowy), deep) * (0.85 + 0.25 * n2 + 0.30 * smoothstep(0.35, 0.65, texture(grain, q * 0.55 + 0.31).r)) * (1.0 + 0.22 * max(up, 0.0));
			mud = mix(mud, dust_color * (0.80 + 0.25 * n2), 0.45 * (1.0 - crust_wet) * (1.0 - snowy));      // dry mud is pale
			ALBEDO = mix(ALBEDO, mud, on);
			ROUGHNESS = mix(ROUGHNESS, mix(0.93, 0.52 + 0.35 * n1, crust_wet), on);
			METALLIC *= 1.0 - on;
			SPECULAR = mix(SPECULAR, mix(0.15, 0.40, crust_wet), on);
			AO = mix(1.0, mix(0.62, 0.88, snowy) + mix(0.38, 0.12, snowy) * deep, on);
			EMISSION *= 1.0 - 0.8 * on;
		}
	}
	float drip = max(max(gone, soaked), runs * 0.9);
	if (drip > 0.01) {
		// a skin of water: darker, shining, with rivulets that wander down
		float s0 = texture(grain, vec2((car.x + car.z) * 3.1, car.y * 0.35 + TIME * 0.10 * drip)).r;
		float s1 = texture(grain, vec2((car.x + car.z) * 3.1 + 0.03, car.y * 0.35 + TIME * 0.10 * drip)).r;
		float skin = drip * (1.0 - 0.6 * cloth);
		NORMAL = normalize(NORMAL + ex * (s0 - s1) * 1.6 * skin * (1.0 - smoothstep(6.0, 14.0, away)));
		ROUGHNESS = mix(ROUGHNESS, mix(0.05, 0.22, smoothstep(0.40, 0.60, s0)) + 0.25 * (1.0 - gone) * step(0.001, jet.y), skin * 0.92);
		SPECULAR = mix(SPECULAR, 0.6, skin);
		ALBEDO *= 1.0 - mix(0.12, 0.42, cloth) * drip;
		ALBEDO *= 1.0 - 0.13 * skin * smoothstep(0.42, 0.64, s0);
		float bead = smoothstep(0.60, 0.68, texture(grain, q * 13.0).r) * skin * (1.0 - runs) * (1.0 - smoothstep(5.0, 11.0, away));
		ALBEDO = mix(ALBEDO, ALBEDO * 1.5 + 0.05, bead * 0.6);
		// soaked mud is much darker than the dry crust, and does not mirror the sky
		float sludge = runs * (1.0 - gone);
		ALBEDO = mix(ALBEDO, min(ALBEDO, crust_color) * (0.35 + 0.35 * fine), clamp(sludge * 1.3, 0.0, 0.9));
		ROUGHNESS = mix(ROUGHNESS, 0.38, sludge);
		SPECULAR = mix(SPECULAR, 0.35, sludge);
	}

	// The ground lights what looks down at it, in its own colour. Below the middle of the buggy
	// it lies in the buggy's own shade, and the higher up, the more sunlit ground is in sight.
	vec3 n_world = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float inward = (1.0 - smoothstep(0.25, 0.95, abs(car.x))) * (1.0 - smoothstep(1.2, 2.1, abs(car.z)));
	float shaded = inward * (1.0 - 0.55 * smoothstep(0.0, 1.0, car.y));
	vec3 below = ground_sky * (1.0 - 0.45 * shaded) + ground_sun * (1.0 - 0.85 * shaded);
	IRRADIANCE = vec4(below, 0.5 - 0.5 * n_world.y);
	// and polished things show it instead of a sky that goes on below the horizon
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float soft = 0.06 + 0.8 * ROUGHNESS;
	RADIANCE = vec4(below, 0.75 - 0.75 * smoothstep(-soft, soft, mirrored.y));
}
