shader_type spatial;
// All kinds of ground. The mesh brings colour and patterns per vertex, the road
// comes as a distance to its middle line, so its edges stay sharp at any grid.
//   COLOR   ground colour          UV   x = sand ripples, y = mud cracks
//   UV2.x   sand on the road
//   CUSTOM0 distance to the middle of up to four roads, CUSTOM1 metres to the
//           nearer end of each, CUSTOM2 their kinds (1 dirt, 2 asphalt, 3 asphalt
//           that runs on through a junction of two). No roads: all zero.
// Patterns repeat every 64 m, the size of the finest tile.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec2 ground;
varying vec3 up_n;
varying vec4 lat;
varying vec4 along;
varying vec4 kinds;

void vertex() {
	ground = VERTEX.xz;
	up_n = NORMAL;
	lat = CUSTOM0;
	along = CUSTOM1;
	kinds = CUSTOM2;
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

void lay_road(inout vec3 col, inout float rough, float side, float end, float kind, float metre, float cover, float fine, float big, float dist) {
	if (kind < 0.5 || abs(side) > 9.0 || end < -9.0) { return; }
	// a road's distance changes by a metre a metre; where it jumps from one bend of
	// the road to another between two corners of the mesh there is no road
	float d = end < 0.0 ? length(vec2(side, end)) : side;
	float change = length(vec2(dFdx(side), dFdy(side)));
	if (change > metre * 2.2) { return; }
	float soft = 0.06 + fwidth(side);
	float shown = 1.0 - cover * smoothstep(0.35, 0.6, big + 0.35);
	if (kind < 1.5) {
		float w = band(d + (fine - 0.5) * 0.7, 3.3, 0.35 + soft) * shown;
		float ruts = band(abs(d) - 0.95, 0.32, 0.2 + soft) * smoothstep(0.0, 6.0, end);
		vec3 dirt = mix(vec3(0.42, 0.25, 0.13), vec3(0.30, 0.17, 0.085), ruts * 0.8) * (0.75 + 0.5 * fine);
		col = mix(col, dirt, w * 0.92);
	} else {
		float w = band(d, 4.2, soft) * shown;
		vec3 tar = vec3(0.055, 0.055, 0.06) * (0.75 + 0.55 * fine) * (0.8 + 0.4 * big);
		float open = kind > 2.5 ? 1.0 : smoothstep(11.0, 12.0, end);       // no lines on a junction
		float edge = band(abs(d) - 3.8, 0.07, soft) * open;
		float dash = band(d, 0.075, soft) * step(fract(end / 8.0), 0.45) * open;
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
	if (kinds.x + kinds.y + kinds.z + kinds.w > 0.0) {
		float metre = length(vec2(length(dFdx(ground)), length(dFdy(ground))));
		for (int i = 0; i < 4; i++) {
			lay_road(col, rough, lat[i], along[i], kinds[i], metre, UV2.x, fine, big, dist);
		}
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
