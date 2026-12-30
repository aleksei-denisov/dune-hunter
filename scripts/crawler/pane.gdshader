shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Window glass with what sticks to it.
uniform sampler2D dirt : source_color, filter_linear, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float film = 0.0;
uniform float drops = 0.0;           // rain and water running down
uniform bool plain = false;          // side windows: no picture, only film
uniform vec3 mud_color = vec3(0.058, 0.041, 0.028);

void fragment() {
	vec4 on = plain ? vec4(0.0) : texture(dirt, UV);
	float n = texture(grain, UV * vec2(2.6, 1.1)).r;
	float edge = smoothstep(0.36, 0.5, max(abs(fract(UV.x * (plain ? 1.0 : 2.0)) - 0.5), abs(UV.y - 0.5)));
	float side = plain ? smoothstep(0.75, 0.35, n + 0.6 - film * 1.2) : 0.0;
	float thick = max(on.a, side * 0.95);
	vec3 earth = on.a > 0.01 ? on.rgb / on.a * 0.22 : mud_color * (0.8 + 0.6 * n);
	float veil = clamp(film * (0.10 + 0.35 * edge) * (0.5 + n), 0.0, 0.8);
	float a = 0.05 + 0.04 * edge;
	vec3 c = vec3(0.02, 0.025, 0.025);
	a = max(a, veil);
	c = mix(c, mud_color * 2.4, veil / max(a, 0.001));
	float wet = 0.0;
	if (drops > 0.01) {
		vec2 q = UV * vec2(plain ? 34.0 : 60.0, 24.0);
		q.y -= TIME * (0.6 + fract(sin(floor(q.x) * 91.7) * 437.0) * 1.6);
		vec2 r = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5);
		wet = smoothstep(0.30, 0.18, length((fract(q) - 0.5 - (r - 0.5) * 0.4) * vec2(1.0, 0.7)) / (0.5 + 0.5 * r.y)) * step(1.0 - drops * 0.7, r.x);
		a = max(a, wet * 0.22);
		c = mix(c, vec3(0.45, 0.50, 0.55), wet * 0.6);
	}
	ALBEDO = mix(c, earth, thick);
	ALPHA = mix(a, 1.0, thick * 0.97);
	ROUGHNESS = mix(0.05, 0.75, max(thick, veil));
	SPECULAR = 0.5;
	NORMAL = normalize(NORMAL + vec3(wet * 0.3, 0.0, 0.0));
}
