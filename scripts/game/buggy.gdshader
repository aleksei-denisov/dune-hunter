shader_type spatial;
render_mode cull_disabled;
// Everything on the buggy. COLOR = colour, UV = roughness and metal, UV2.x = how well
// dust sticks here (-1 .. 1), UV2.y = lamp. The dust lies on top of all of it.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform mat4 to_car;                 // world to the buggy's own frame, y = 0 at its belly
uniform float dust = 0.0;            // 0 washed .. 1 a long day in the dunes
uniform vec3 dust_color = vec3(0.5, 0.35, 0.2);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 lit = vec3(0.0);        // light of the lamps of this part

varying vec3 own;
varying vec3 car;
varying vec3 own_n;
varying vec4 straight;                // sleeves and trouser legs: the place on the cloth, w = 1
varying vec3 up_n;
varying vec3 ex;
varying vec3 ey;
varying vec3 ez;

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	straight = CUSTOM0;
	car = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	ex = MODELVIEW_NORMAL_MATRIX[0];
	ey = MODELVIEW_NORMAL_MATRIX[1];
	ez = MODELVIEW_NORMAL_MATRIX[2];
}

void fragment() {
	vec3 a = abs(own_n);
	vec2 q = a.x > a.y && a.x > a.z ? own.zy : (a.y > a.z ? own.xz : own.xy);
	if (straight.w > 0.5) {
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

	// cloth and leather: soft creases, and the weave from close by
	float cloth = smoothstep(0.58, 0.62, UV.x) * (1.0 - step(0.05, UV.y));
	float near = cloth * (1.0 - smoothstep(1.5, 5.0, length(VERTEX)));
	if (near > 0.01) {
		float e = 0.004;
		float weave = UV.x > 0.87 ? 1.0 : 0.0;
		vec2 g = vec2(texture(grain, (q + vec2(e, 0.0)) * vec2(2.6, 1.5)).r - texture(grain, (q - vec2(e, 0.0)) * vec2(2.6, 1.5)).r,
				texture(grain, (q + vec2(0.0, e)) * vec2(2.6, 1.5)).r - texture(grain, (q - vec2(0.0, e)) * vec2(2.6, 1.5)).r) * 1.7;
		float close = 1.0 - smoothstep(0.12, 0.45, length(VERTEX));
		g += vec2(cos(q.x * 4200.0), cos(q.y * 4200.0)) * 0.09 * close * weave;
		col *= 1.0 - 0.10 * weave * close * (0.5 + 0.5 * sin(q.x * 4200.0) * sin(q.y * 4200.0));
		vec3 push = a.x > a.y && a.x > a.z ? ez * g.x + ey * g.y : (a.y > a.z ? ex * g.x + ez * g.y : ex * g.x + ey * g.y);
		// a crease on the side away from the sun must not catch its light: the shadow map
		// is too coarse there and lets it through in dots
		vec3 sun = normalize((VIEW_MATRIX * vec4(to_sun, 0.0)).xyz);
		float plain = dot(NORMAL, sun);
		vec3 creased = normalize(NORMAL - push * near * 0.8);
		float turned = dot(creased, sun);
		float most = mix(min(plain, 0.0), turned, smoothstep(0.12, 0.50, plain));
		NORMAL = normalize(creased - sun * max(turned - most, 0.0));
	}

	float up = normalize(up_n).y * (FRONT_FACING ? 1.0 : -1.0);
	float low = 1.0 - smoothstep(-0.05, 0.75, car.y);
	float back = smoothstep(-1.6, 1.7, car.z);
	float reach = 0.30 + 0.45 * low + 0.25 * back + 0.35 * max(up, 0.0) + 0.55 * UV2.x;
	float film = clamp(dust * reach * 1.15, 0.0, 1.0);
	// a thin film first, then patches that cover
	float cover = film * 0.55 + smoothstep(0.35, 0.85, film * 1.25 + (coarse - 0.5) * 0.9 + (fine - 0.5) * 0.5) * 0.42;
	// cloth and leather take it evenly, as a bloom
	cover = clamp(mix(cover, film * (0.62 + 0.35 * fine + 0.25 * coarse), cloth), 0.0, 0.94);
	col = mix(col, dust_color * (0.85 + 0.3 * fine), cover);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.95, clamp(cover * 1.5, 0.0, 1.0));
	METALLIC = metal * (1.0 - cover);
	SPECULAR = mix(0.5, 0.2, cover);
	EMISSION = lit * UV2.y * (1.0 - 0.6 * cover);
}
