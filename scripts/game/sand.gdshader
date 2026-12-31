shader_type spatial;
// All kinds of ground. The mesh brings colour and patterns per vertex, the road
// comes as a distance to its middle line, so its edges stay sharp at any grid.
//   COLOR   ground colour          UV   x = sand ripples, y = mud cracks
//   UV2     x = sand on the road, y = bare rock      COLOR.a  snow
//   CUSTOM0 distance to the middle of up to four roads, CUSTOM1 metres to the
//           nearer end of each, CUSTOM2 their kinds (1 dirt, 2 asphalt, 3 asphalt
//           that runs on through a junction of two). No roads: all zero.
// Patterns repeat every 64 m, the size of the finest tile, or a whole part of it.
// The textures come from tools/bake_textures.gd: r, g = slope, b = height.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_sand : repeat_enable, filter_linear_mipmap_anisotropic;       // 8 m of wind ripples
uniform sampler2D t_soil : repeat_enable, filter_linear_mipmap_anisotropic;       // 4 m of pebbles
uniform sampler2D c_soil : repeat_enable, filter_linear_mipmap_anisotropic;       // their colour
uniform sampler2D t_mud : repeat_enable, filter_linear_mipmap_anisotropic;        // 8 m of dried mud
uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap;
// tracks, see prints.gd: r = height (0.5 = untouched, 0 and 1 = 6 cm), g = pressed, b = rubber
uniform sampler2D prints_near : repeat_enable, filter_linear;      // 32 m
uniform sampler2D prints_far : repeat_enable, filter_linear;       // 128 m
uniform vec2 prints_origin;
uniform vec2 prints_middle = vec2(1e7);
global uniform float wetness;      // 1 = it has rained

varying vec3 place;
varying vec2 spot;                 // in the world
varying float snow_v;
varying vec3 up_n;
varying vec4 lat;
varying vec4 along;
varying vec4 kinds;

void vertex() {
	place = VERTEX;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	snow_v = COLOR.a;
	up_n = NORMAL;
	lat = CUSTOM0;
	along = CUSTOM1;
	kinds = CUSTOM2;
}

// rock seen from the three sides, only those that show
void rocky(vec3 q, vec3 dx, vec3 dy, vec3 b, float w, inout vec3 g, inout float h) {
	if (b.x > 0.05) { vec3 t = textureGrad(t_rock, q.zy, dx.zy, dy.zy).rgb; g += vec3(0.0, t.g - 0.5, t.r - 0.5) * b.x * w; h += t.b * b.x * w; }
	if (b.y > 0.05) { vec3 t = textureGrad(t_rock, q.xz, dx.xz, dy.xz).rgb; g += vec3(t.r - 0.5, 0.0, t.g - 0.5) * b.y * w; h += t.b * b.y * w; }
	if (b.z > 0.05) { vec3 t = textureGrad(t_rock, q.xy, dx.xy, dy.xy).rgb; g += vec3(t.r - 0.5, t.g - 0.5, 0.0) * b.z * w; h += t.b * b.z * w; }
}

// how much of the pixel the band |d| < half covers
float band(float d, float half_width, float soft) {
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(d));
}

void lay_road(inout vec3 col, inout float rough, inout float bare, float side, float end, float kind, float metre, float cover, float fine, float big, float dist) {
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
		bare *= 1.0 - 0.6 * w;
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
		bare *= 1.0 - w;
	}
}

// height in m, pressed, rubber
vec3 print_at(vec2 at, float fine) {
	vec3 t = fine > 0.99 ? textureLod(prints_near, at / 32.0, 0.0).rgb : textureLod(prints_far, at / 128.0, 0.0).rgb;
	if (fine > 0.01 && fine <= 0.99) { t = mix(t, textureLod(prints_near, at / 32.0, 0.0).rgb, fine); }
	return vec3((t.r - 0.502) * 0.12, t.gb);
}

void fragment() {
	float dist = length(VERTEX);
	// how the tyres have changed the ground here
	vec3 track = vec3(0.0);
	vec2 track_slope = vec2(0.0);
	float track_shade = 0.0;
	vec2 off = abs(spot - prints_middle);
	float reach = max(off.x, off.y);
	if (reach < 62.0) {
		vec2 at = spot + prints_origin;
		float px = max(length(dFdx(spot)), length(dFdy(spot)));
		float fine = (1.0 - smoothstep(13.0, 15.0, reach)) * (1.0 - smoothstep(0.02, 0.05, px));
		track = print_at(at, fine);
		if (fine > 0.3 && abs(track.x) > 0.002) {      // one sees down into it: the far wall more than the near one
			vec3 look = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
			at += clamp(look.xz / max(look.y, 0.25), -2.0, 2.0) * track.x;
			track = print_at(at, fine);
		}
		float e = mix(0.075, 0.018, fine);
		float right = print_at(at + vec2(e, 0.0), fine).x;
		float left = print_at(at - vec2(e, 0.0), fine).x;
		float down = print_at(at + vec2(0.0, e), fine).x;
		float up = print_at(at - vec2(0.0, e), fine).x;
		float edge = 1.0 - smoothstep(56.0, 62.0, reach);
		float calm = edge * (1.0 - 0.8 * smoothstep(0.05, 0.25, px));
		track_slope = vec2(right - left, down - up) / (2.0 * e) * calm;
		track_shade = clamp((0.25 * (right + left + up + down) - track.x) * 60.0, -0.25, 0.6) * calm;
		track *= edge;
	}
	vec2 ground = place.xz;
	vec3 dx = dFdx(place);
	vec3 dy = dFdy(place);
	float pixel = max(length(dx.xz), length(dy.xz));
	float big = texture(grain, ground / 64.0).r;
	float mid = texture(grain, ground * 7.0 / 64.0).r;
	float fine = texture(grain, ground / 8.0).r;
	vec3 n = normalize(up_n);
	float steep = 1.0 - n.y;
	float sand = clamp(UV.x, 0.0, 1.0);
	float mud = clamp(UV.y, 0.0, 1.0);
	float soil = clamp(1.0 - sand - mud, 0.0, 1.0);

	// the colours of the map are paints; real ground is darker and greyer
	vec3 paint = COLOR.rgb;
	float snow = clamp(snow_v, 0.0, 1.0);
	if (snow > 0.01) {        // take the snow out again, it gets a sharp edge below
		paint = mix(max(paint - snow * vec3(0.90, 0.92, 0.955), vec3(0.02)) / max(1.0 - snow, 0.05), vec3(0.17, 0.15, 0.135), smoothstep(0.55, 0.9, snow));
	}
	paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, 0.86) * 0.74;
	paint *= 0.86 + 0.16 * big + 0.12 * mid;

	vec3 col = vec3(0.0);
	vec2 g = vec2(0.0);
	float ao = 1.0;
	float sharp = 1.0 - smoothstep(0.018, 0.06, pixel);
	if (sand > 0.01) {
		// no ripples on slip faces, and calm patches here and there
		float amp = (1.0 - smoothstep(0.10, 0.17, steep)) * smoothstep(0.22, 0.52, mid * 0.5 + big * 0.5);
		vec3 r = textureGrad(t_sand, ground / 8.0, dx.xz / 8.0, dy.xz / 8.0).rgb;
		vec3 other = textureGrad(t_sand, ground / 8.0 + vec2(0.37, 0.71), dx.xz / 8.0, dy.xz / 8.0).rgb;
		r = mix(r, other, smoothstep(0.42, 0.58, 0.6 * big + 0.4 * mid));
		vec3 wide = textureGrad(t_sand, ground / 64.0, dx.xz / 64.0, dy.xz / 64.0).rgb;
		vec3 c = paint;
		if (dist < 25.0) { c *= 1.0 + 0.30 * (texture(grain, ground * 6.0).r - 0.5) * (1.0 - smoothstep(0.004, 0.02, pixel)); }
		c *= 1.0 - (1.0 - r.b) * amp * sharp * 0.18;
		col += c * sand;
		g += ((r.rg - 0.5) * 2.0 + (wide.rg - 0.5) * 0.45) * amp * 0.75 * sand;
		ao -= 0.35 * (1.0 - r.b) * amp * sharp * sand;
	}
	if (soil > 0.01) {
		vec3 s = textureGrad(t_soil, ground / 4.0, dx.xz / 4.0, dy.xz / 4.0).rgb;
		vec3 c = textureGrad(c_soil, ground / 4.0, dx.xz / 4.0, dy.xz / 4.0).rgb;
		c *= c;
		c = mix(c, vec3(0.250, 0.172, 0.108) * (0.85 + 0.3 * fine), clamp(track.y * 1.5, 0.0, 0.96));      // stones are pressed under
		// bare earth of its own colour shows between what the map paints
		vec3 tint = mix(paint, vec3(0.34, 0.235, 0.150), 0.22 + 0.35 * smoothstep(0.42, 0.62, 0.5 * mid + 0.5 * fine));
		col += tint * mix(vec3(1.0), c / vec3(0.315, 0.215, 0.135), 0.75) * soil;
		g += (s.rg - 0.5) * 1.3 * soil;
	}
	if (mud > 0.01) {
		vec3 m = textureGrad(t_mud, ground / 8.0, dx.xz / 8.0, dy.xz / 8.0).rgb;
		col += paint * (0.50 + 0.56 * m.b) * mud;
		g += (m.rg - 0.5) * 1.6 * mud;
		ao -= 0.35 * (1.0 - m.b) * sharp * mud;
	}
	g *= 1.0 - min(track.y * 1.4, 0.93);
	vec3 bumpy = normalize(n - vec3(g.x, 0.0, g.y));
	float rough = 0.95;

	float stone = clamp(UV2.y, 0.0, 1.0);
	if (stone > 0.02 || snow > 0.02) {
		vec3 b = pow(abs(n), vec3(4.0));
		b /= b.x + b.y + b.z;
		vec3 slope = vec3(0.0);
		float h = 0.0;
		float far = smoothstep(120.0, 420.0, dist);
		if (far < 0.99) { rocky(place / 8.0, dx / 8.0, dy / 8.0, b, 1.0 - far, slope, h); }
		if (far > 0.01) { rocky(place / 32.0, dx / 32.0, dy / 32.0, b, far, slope, h); }
		h /= 0.6;
		slope /= 0.15;
		// rock comes through where it stands highest
		float w = smoothstep(0.30, 0.70, stone + 0.55 * (h - 1.05) + 0.25 * (mid - 0.5)) * smoothstep(0.02, 0.15, stone);
		float layer = 0.5 + 0.5 * sin(place.y * 0.33 + 9.0 * big + 4.0 * mid);
		vec3 rock = paint * mix(vec3(0.55), vec3(1.40), smoothstep(0.72, 1.35, h));
		rock = mix(rock, rock * vec3(1.18, 0.95, 0.80), layer * 0.6);
		vec3 rocks = normalize(n - (slope - n * dot(slope, n)) * mix(0.32, 1.0, far));
		col = mix(col, rock, w);
		bumpy = normalize(mix(bumpy, rocks, w));
		ao = mix(ao, clamp(h * 0.75, 0.45, 1.0), w);
		rough = mix(rough, 0.82, w);
		// snow stays in the hollows
		float white = smoothstep(0.35, 0.62, snow + 0.45 * (1.0 - h) + 0.35 * (mid - 0.5)) * smoothstep(0.02, 0.2, snow);
		col = mix(col, vec3(0.78, 0.81, 0.86), white);
		bumpy = normalize(mix(bumpy, n - vec3(g.x, 0.0, g.y) * 0.15, white * 0.8));
		ao = mix(ao, 1.0, white * 0.8);
	}
	if (kinds.x + kinds.y + kinds.z + kinds.w > 0.0) {
		float metre = length(vec2(length(dx.xz), length(dy.xz)));
		float bare = 1.0;
		for (int i = 0; i < 4; i++) {
			lay_road(col, rough, bare, lat[i], along[i], kinds[i], metre, UV2.x, fine, big, dist);
		}
		bumpy = normalize(mix(n, bumpy, bare));
		ao = mix(1.0, ao, bare);
	}

	if (reach < 62.0) {
		// fresh soil from below is darker, what was thrown up at the sides dries lighter
		float deep = clamp(-track.x / 0.06, 0.0, 1.0);
		float high = clamp(track.x / 0.03, 0.0, 1.0);
		float white = smoothstep(0.55, 0.75, col.b);
		col *= 1.0 - mix(0.16, 0.05, white) * track.y - mix(0.30, 0.14, white) * deep + 0.07 * high;
		col *= 1.0 - 0.45 * track_shade;
		col = mix(col, vec3(0.022), 0.72 * clamp(track.z, 0.0, 1.0));
		bumpy = normalize(bumpy - vec3(track_slope.x, 0.0, track_slope.y) * 1.25);
		ao *= 1.0 - 0.5 * max(track_shade, 0.0);
	}

	float gloss = 0.2;
	if (wetness > 0.0) {
		// wet ground is darker and shines a little, water stands in the flat hollows of hard ground
		float damp = wetness * (0.70 + 0.45 * big) * (1.0 - 0.9 * smoothstep(0.5, 0.75, col.b));
		col *= mix(vec3(1.0), vec3(0.50, 0.47, 0.45), clamp(damp, 0.0, 1.0));
		rough = mix(rough, 0.58, clamp(damp, 0.0, 1.0));
		float hard = clamp(1.0 - sand * 1.2 + step(0.5, kinds.x) * band(lat.x, 4.2, 0.2), 0.0, 1.0);
		float pool = smoothstep(0.60, 0.66, 0.55 * mid + 0.45 * big + 0.10 * (fine - 0.5)) * smoothstep(0.03, 0.008, steep) * hard * wetness;
		col *= 1.0 - 0.45 * pool;
		rough = mix(rough, 0.06, pool);
		bumpy = normalize(mix(bumpy, n, pool * 0.97));
		gloss = mix(0.32, 0.5, pool);
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(bumpy, 0.0)).xyz);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = gloss;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
}
