shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Draws the ground patterns once; see bake_textures.gd. r, g = slope, b = height (soil_color: colour).
uniform sampler2D fb : repeat_enable, filter_linear;
uniform sampler2D ce : repeat_enable, filter_linear;
uniform vec2 wind; uniform int what;
float F(vec2 q) { return textureLod(fb, q, 0.0).r - 0.5; }
float prof(float t) { t = fract(t); return t < 0.68 ? smoothstep(0.0, 0.68, t) : 1.0 - smoothstep(0.68, 1.0, t); }
// 8 m of sand: whole numbers of waves and noise tiles, so it repeats without a seam
float sand(vec2 u) {
	vec2 k1 = round(wind * 69.6); vec2 k2 = round(wind * 65.0 + vec2(-wind.y, wind.x) * 5.0);
	float w1 = F(u) * 9.0 + F(u * 3.0 + 0.37) * 3.6; float w2 = F(u + 0.61) * 10.0 + F(u * 3.0 + 0.11) * 4.0;
	return mix(prof(dot(u, k1) + w1), prof(dot(u, k2) + w2), smoothstep(-0.07, 0.07, F(u * 2.0 + 0.23)));
}
vec2 h2(vec2 q) { return fract(sin(vec2(dot(q, vec2(127.1, 311.7)), dot(q, vec2(269.5, 183.3)))) * 43758.5453); }
vec2 stones(vec2 u, float n, float fill) {
	vec2 q = u * n; vec2 c = floor(q); vec2 fr = q - c; vec2 best = vec2(0.0, 0.5);
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 cell = mod(c + g, n); vec2 r = h2(cell); vec2 r2 = h2(cell + 57.0);
		if (r2.x > fill) { continue; }
		vec2 d = g + r - fr; float a = r2.y * 6.28; d = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * d; d.y *= 1.0 + r.x * 0.8;
		float s = 0.16 + 0.32 * r2.y * r.y; float h = sqrt(max(1.0 - dot(d, d) / (s * s), 0.0)) * s;
		if (h > best.x) { best = vec2(h, r.x); }
	}
	return best;
}
float soil(vec2 u) { return stones(u, 25.0, 0.42).x * 0.128 + stones(u, 77.0, 0.55).x * 0.036 + F(u * 3.0) * 0.066; }       // m
float rock(vec2 u) { return 0.55 * textureLod(ce, u, 0.0).r + 0.30 * textureLod(ce, u * 3.0 + 0.3, 0.0).r + 0.35 * textureLod(fb, u * 8.0, 0.0).r + 0.45 * textureLod(fb, u, 0.0).r + 0.22; }
// dried mud: 8 m, plates of half a metre with a second, finer net in them
vec2 border(vec2 u, float n) {
	vec2 q = u * n; vec2 c = floor(q); vec2 f = q - c; float a = 8.0; float b = 8.0; float id = 0.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 r = h2(mod(c + g, n)); float d = length(g + r - f);
		if (d < a) { b = a; a = d; id = r.x; } else if (d < b) { b = d; }
	}
	return vec2(b - a, id);
}
float mud(vec2 u) {
	vec2 w = u + vec2(F(u * 2.0), F(u * 2.0 + 0.4)) * 0.03; vec2 a = border(w, 16.0); vec2 b = border(w, 40.0);
	return smoothstep(0.0, 0.10, a.x) * 0.75 + smoothstep(0.0, 0.10, b.x) * 0.12 + a.y * 0.08 + F(u * 8.0) * 0.10;
}
void fragment() {
	vec2 u = UV; vec2 e = vec2(1.0 / 1024.0, 0.0); vec3 o;
	if (what == 0) { float h = sand(u); o = vec3(vec2(sand(u + e.xy) - h, sand(u + e.yx) - h) / (e.x * 8.0) * 0.0125 * 0.5 + 0.5, h); }
	else if (what == 1) { float h = soil(u); o = vec3(vec2(soil(u + e.xy) - h, soil(u + e.yx) - h) / (e.x * 4.0) * 0.4 + 0.5, h * 6.0 + 0.3); }
	else if (what == 2) {
		vec2 a = stones(u, 25.0, 0.42); vec2 b = stones(u, 77.0, 0.55);
		vec3 c = mix(vec3(0.27, 0.180, 0.110), vec3(0.36, 0.25, 0.155), smoothstep(-0.25, 0.25, F(u) + F(u * 3.0))) * (1.0 + 0.35 * F(u * 23.0));
		c = mix(c, mix(vec3(0.15, 0.12, 0.10), vec3(0.40, 0.31, 0.24), b.y), step(0.001, b.x) * 0.9); c = mix(c, mix(vec3(0.17, 0.14, 0.12), vec3(0.42, 0.34, 0.27), a.y), step(0.001, a.x));
		o = sqrt(c);
	} else if (what == 4) { float h = mud(u); o = vec3(vec2(mud(u + e.xy) - h, mud(u + e.yx) - h) / (e.x * 8.0) * 0.02 * 0.5 + 0.5, h); }
	else { float h = rock(u); vec2 d = e * 6.0; o = vec3(vec2(rock(u + d.xy) - h, rock(u + d.yx) - h) / (d.x * 9.0) * 0.15 + 0.5, h * 0.6); }
	COLOR = vec4(o, 1.0);
}
