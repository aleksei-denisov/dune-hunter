shader_type spatial;
// All kinds of ground. The mesh brings colour and patterns per vertex, the road
// comes as a distance to its middle line, so its edges stay sharp at any grid.
//   COLOR   ground colour          UV   x = sand ripples, y = mud cracks
//   UV2.x   sand on the road       CUSTOM0  signed distance to the road along x,
//                                  the same along z, their kinds (1 dirt, 2 asphalt)
// Patterns repeat every 64 m, the size of the finest tile.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec2 ground;
varying vec3 up_n;
varying vec4 road;

void vertex() {
	ground = VERTEX.xz;
	up_n = NORMAL;
	road = CUSTOM0;
}

vec2 hash2(vec2 p) {
	p = mod(p, 128.0);      // 64 m in cells of half a metre
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// distance to the border between cells
float cracks(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float a = 8.0;
	float b = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			float d = length(g + hash2(cell + g) - f);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return b - a;
}

// how much of the pixel the band |d| < half covers
float band(float d, float half_width, float soft) {
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(d));
}

void lay_road(inout vec3 col, inout float rough, float d, float other, float along, float kind, float cover, float fine, float big, float dist) {
	if (kind < 0.5 || abs(d) > 9.0) { return; }
	float soft = 0.06 + fwidth(d);
	float shown = 1.0 - cover * smoothstep(0.35, 0.6, big + 0.35);
	if (kind < 1.5) {
		float w = band(d + (fine - 0.5) * 0.7, 3.3, 0.35 + soft) * shown;
		float ruts = band(abs(d) - 0.95, 0.32, 0.2 + soft);
		vec3 dirt = mix(vec3(0.42, 0.25, 0.13), vec3(0.30, 0.17, 0.085), ruts * 0.8) * (0.75 + 0.5 * fine);
		col = mix(col, dirt, w * 0.92);
	} else {
		float w = band(d, 4.2, soft) * shown;
		vec3 tar = vec3(0.055, 0.055, 0.06) * (0.75 + 0.55 * fine) * (0.8 + 0.4 * big);
		float open = smoothstep(7.0, 8.0, abs(other));       // no lines on a crossing
		float edge = band(abs(d) - 3.8, 0.07, soft) * open;
		float dash = band(d, 0.075, soft) * step(fract(along / 8.0), 0.45) * open;
		tar = mix(tar, vec3(0.62), edge * 0.8 * (1.0 - smoothstep(60.0, 220.0, dist)));
		tar = mix(tar, vec3(0.75, 0.55, 0.12), dash * 0.9 * (1.0 - smoothstep(50.0, 160.0, dist)));
		col = mix(col, tar, w);
		rough = mix(rough, 0.8, w);
	}
}

void fragment() {
	float dist = length(VERTEX);
	float big = texture(grain, ground / 64.0).r;
	float fine = texture(grain, ground / 8.0).r;
	float tiny = texture(grain, ground / 2.0).r;
	float near = 1.0 - smoothstep(30.0, 120.0, dist);
	float close = 1.0 - smoothstep(10.0, 45.0, dist);
	float sand = UV.x;
	vec3 col = COLOR.rgb;
	col *= 0.84 + 0.20 * big + 0.16 * mix(0.5, fine, near);
	// stony ground has a coarser grain than sand
	col *= 1.0 + (tiny - 0.5) * 0.55 * close * (1.0 - sand) * (1.0 - 0.7 * UV.y);

	vec3 n = normalize(up_n);
	// wind ripples, 20 cm apart
	vec2 wave = vec2(290.0, 121.0) * 6.2831853 / 64.0;
	float fine_grain = 1.0 - smoothstep(9.0, 30.0, dist);
	float phase = dot(ground, wave) + 7.0 * big + 2.0 * fine;
	n.xz -= normalize(wave) * cos(phase) * 0.20 * fine_grain * sand;
	col *= 1.0 + 0.06 * sin(phase) * fine_grain * sand;

	float rough = 0.95;
	if (UV.y > 0.02 && dist < 90.0) {
		float line = 1.0 - smoothstep(0.03, 0.09 + fwidth(ground.x) * 1.6, cracks(ground * 2.0));
		col *= 1.0 - 0.45 * line * UV.y * (1.0 - smoothstep(25.0, 90.0, dist));
	}
	// dirt first, asphalt over it where they cross
	if (road.z < road.w) {
		lay_road(col, rough, road.x, road.y, ground.x, road.z, UV2.x, fine, big, dist);
		lay_road(col, rough, road.y, road.x, ground.y, road.w, UV2.x, fine, big, dist);
	} else {
		lay_road(col, rough, road.y, road.x, ground.y, road.w, UV2.x, fine, big, dist);
		lay_road(col, rough, road.x, road.y, ground.x, road.z, UV2.x, fine, big, dist);
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
