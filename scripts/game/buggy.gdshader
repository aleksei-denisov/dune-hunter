shader_type spatial;
render_mode cull_disabled;
// Everything on the buggy. COLOR = colour, UV = roughness and metal, UV2.x = how well
// dust sticks here (-1 .. 1), UV2.y = lamp. The dust lies on top of all of it.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform mat4 to_car;                 // world to the buggy's own frame, y = 0 at its belly
uniform float dust = 0.0;            // 0 washed .. 1 a long day in the dunes
uniform vec3 dust_color = vec3(0.5, 0.35, 0.2);
uniform vec3 lit = vec3(0.0);        // light of the lamps of this part

varying vec3 own;
varying vec3 car;
varying vec3 own_n;
varying vec3 up_n;

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	car = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 a = abs(own_n);
	vec2 q = a.x > a.y && a.x > a.z ? own.zy : (a.y > a.z ? own.xz : own.xy);
	float coarse = texture(grain, q * 0.9).r;
	float fine = texture(grain, q * 5.0).r;
	vec3 col = COLOR.rgb;
	float rough = UV.x;
	float metal = UV.y;
	// used, not new: fine wear in the finish
	rough = clamp(rough + (fine - 0.5) * 0.22 + (coarse - 0.5) * 0.15, 0.08, 1.0);
	col *= 0.93 + 0.14 * coarse;

	float up = normalize(up_n).y * (FRONT_FACING ? 1.0 : -1.0);
	float low = 1.0 - smoothstep(-0.05, 0.75, car.y);
	float back = smoothstep(-1.6, 1.7, car.z);
	float reach = 0.30 + 0.45 * low + 0.25 * back + 0.35 * max(up, 0.0) + 0.55 * UV2.x;
	float film = clamp(dust * reach * 1.15, 0.0, 1.0);
	// a thin film first, then patches that cover
	float cover = film * 0.55 + smoothstep(0.35, 0.85, film * 1.25 + (coarse - 0.5) * 0.9 + (fine - 0.5) * 0.5) * 0.42;
	cover = clamp(cover, 0.0, 0.94);
	col = mix(col, dust_color * (0.85 + 0.3 * fine), cover);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.95, clamp(cover * 1.5, 0.0, 1.0));
	METALLIC = metal * (1.0 - cover);
	SPECULAR = mix(0.5, 0.2, cover);
	EMISSION = lit * UV2.y * (1.0 - 0.6 * cover);
}
