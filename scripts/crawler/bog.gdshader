shader_type spatial;
// Forest floor, road, mud, rock of the off-road map. See BogGround.
#include "bog_common.gdshaderinc"
#include "bog_worked.gdshaderinc"

uniform sampler2D t_slope_x : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_slope_z : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_deep : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_pool : filter_linear, repeat_disable;
uniform sampler2D t_wet : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_stone : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_road : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_soil : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D c_soil : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_mud : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap;
global uniform float wetness;

instance uniform float gap = 0.1;
instance uniform vec2 middle;
instance uniform vec3 hole;

varying vec3 place;
varying float level_y;

float surface(vec2 p, out float pool) {
	vec2 w = worked(p);
	float y = untouched(p) - w.r;
	// old mud has been churned before, rain has rounded it
	float wet = textureLod(t_wet, on_map(p), 0.0).r;
	float old = smoothstep(0.08, 0.30, textureLod(t_deep, on_map(p), 0.0).r) * smoothstep(0.35, 0.55, wet) * max(textureLod(t_road, on_map(p), 0.0).r, smoothstep(0.54, 0.64, wet));
	y += max(roughness_of(w), 0.055 * old * (1.0 - smoothstep(0.05, 0.2, w.r))) * lumps(p * mix(0.45, 1.0, clamp(w.g * 3.0, 0.0, 1.0)));
	pool = textureLod(t_pool, on_map(p), 0.0).r;
	return y;
}

void vertex() {
	vec2 g = VERTEX.xz;
	// towards the edge every other point slides onto its neighbour, so the next grid fits
	vec2 out_ = abs(g) / 64.0;
	float blend = clamp((max(out_.x, out_.y) - 0.78) / 0.18, 0.0, 1.0);
	g -= fract(g * 0.5) * 2.0 * blend;
	vec2 p = clamp(middle + g * gap, vec2(0.0), vec2(768.0));
	float pool;
	float y = surface(p, pool);
	level_y = y;
	VERTEX = vec3(p.x, max(y, pool), p.y);
	// below the finer grid, out of sight: nothing has to be cut away pixel by pixel
	vec2 in_hole = abs(p - hole.xy);
	VERTEX.y -= step(max(in_hole.x, in_hole.y), hole.z - gap * 0.9) * (0.15 + gap);
	place = VERTEX;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void rocky(vec3 q, vec3 dx, vec3 dy, vec3 b, inout vec3 g, inout float h) {
	if (b.x > 0.05) { vec3 t = textureGrad(t_rock, q.zy, dx.zy, dy.zy).rgb; g += vec3(0.0, t.g - 0.5, t.r - 0.5) * b.x; h += t.b * b.x; }
	if (b.y > 0.05) { vec3 t = textureGrad(t_rock, q.xz, dx.xz, dy.xz).rgb; g += vec3(t.r - 0.5, 0.0, t.g - 0.5) * b.y; h += t.b * b.y; }
	if (b.z > 0.05) { vec3 t = textureGrad(t_rock, q.xy, dx.xy, dy.xy).rgb; g += vec3(t.r - 0.5, t.g - 0.5, 0.0) * b.z; h += t.b * b.z; }
}

void fragment() {
	vec2 p = place.xz;
	vec3 dx = dFdx(place);
	vec3 dy = dFdy(place);
	float pixel = max(length(dx.xz), length(dy.xz));
	float dist = length(VERTEX);
	vec2 uv = on_map(p);
	float big = texture(grain, p / 47.0).r;
	float mid = texture(grain, p / 9.3).r;
	float fine = texture(grain, p / 2.1).r;
	float tiny = texture(grain, p / 0.55).r;

	vec2 slope = vec2(texture(t_slope_x, uv).r, texture(t_slope_z, uv).r);
	float deep = texture(t_deep, uv).r;
	float wet = texture(t_wet, uv).r;
	float stone = texture(t_stone, uv).r;
	float road = texture(t_road, uv).r;
	vec2 w = worked(p);
	// slope of what the tracks have made
	float e = clamp(pixel, 0.07, 0.8);
	vec2 cut = vec2(worked(p + vec2(e, 0.0)).r - worked(p - vec2(e, 0.0)).r, worked(p + vec2(0.0, e)).r - worked(p - vec2(0.0, e)).r) / (2.0 * e);
	float kneaded = clamp(w.g, 0.0, 1.0);
	slope -= cut;
	float sharp = 1.0 - smoothstep(0.01, 0.06, pixel);
	float old_mud = smoothstep(0.08, 0.30, deep) * smoothstep(0.35, 0.55, wet) * max(road, smoothstep(0.54, 0.64, wet)) * (1.0 - clamp(w.g * 3.0, 0.0, 1.0)) * (1.0 - smoothstep(0.05, 0.2, w.r));
	float crease = 0.0;
	if (old_mud > 0.02 && dist < 60.0) {
		float q = 0.06;
		float l0 = lumps(p * 0.45);
		crease = smoothstep(0.10, -0.55, l0) * old_mud;
		slope += vec2(lumps((p + vec2(q, 0.0)) * 0.45) - l0, lumps((p + vec2(0.0, q)) * 0.45) - l0) / q * 0.055 * old_mud * (1.0 - smoothstep(30.0, 60.0, dist));
	}
	if (kneaded > 0.01 && dist < 45.0) {
		float q = 0.03;
		float l0 = lumps(p);
		slope += vec2(lumps(p + vec2(q, 0.0)) - l0, lumps(p + vec2(0.0, q)) - l0) / q * roughness_of(w) * 0.8 * smoothstep(0.02, 0.45, abs(normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz).y)) * (1.0 - smoothstep(20.0, 45.0, dist));
	}
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));

	// earth
	vec3 s = texture(t_soil, p / 3.1).rgb;
	vec3 c = texture(c_soil, p / 3.1).rgb;
	c *= c;
	vec3 grit = c / vec3(0.315, 0.215, 0.135);
	vec2 g = (s.rg - 0.5) * 1.2;

	// forest floor: rotten leaves, needles, moss, dead grass
	float leaf = smoothstep(0.36, 0.70, tiny * 0.55 + fine * 0.45);
	vec3 litter = mix(vec3(0.050, 0.034, 0.020), vec3(0.150, 0.088, 0.040), leaf);
	litter = mix(litter, vec3(0.200, 0.145, 0.070), smoothstep(0.60, 0.72, texture(grain, p / 0.31 + 0.4).r) * 0.75);
	vec3 moss = mix(vec3(0.040, 0.052, 0.014), vec3(0.055, 0.095, 0.026), tiny);
	vec3 straw = mix(vec3(0.120, 0.092, 0.045), vec3(0.230, 0.180, 0.090), fine * 0.6 + tiny * 0.5);
	vec3 floor_ = mix(litter, moss, smoothstep(0.42, 0.78, mid * 0.6 + big * 0.35 + (tiny - 0.5) * 0.35 + 0.02));
	floor_ = mix(floor_, straw, smoothstep(0.44, 0.80, big * 0.65 + fine * 0.25 + tiny * 0.18) * 0.75);
	g += (vec2(texture(grain, p / 0.55 + vec2(0.02, 0.0)).r, texture(grain, p / 0.55 + vec2(0.0, 0.02)).r) - tiny) * 1.6 * sharp;

	// mud: grey brown, darker and shinier the wetter it is
	float paste = smoothstep(0.05, 0.16, deep * (0.7 + 0.6 * mid)) * smoothstep(0.18, 0.45, wet);
	paste *= max(road, smoothstep(0.52, 0.64, wet + 0.22 * (mid - 0.5) + 0.10 * (fine - 0.5)));      // elsewhere moss and grass cover it
	paste = max(paste, kneaded);
	float bare = max(max(road, paste), smoothstep(0.02, 0.12, abs(w.r)));
	vec3 m = texture(t_mud, p / 5.0).rgb;
	vec3 dirt = mix(vec3(0.128, 0.094, 0.063), vec3(0.092, 0.067, 0.045), wet) * mix(vec3(1.0), grit, 0.55) * (0.8 + 0.4 * mid);
	// clay: the crust is grey brown, what the tracks have torn up is lighter and fresher
	vec3 slime = mix(vec3(0.082, 0.061, 0.043), vec3(0.128, 0.093, 0.064), kneaded * (0.55 + 0.45 * smoothstep(0.02, -0.12, w.r))) * (0.72 + 0.56 * fine);
	float around = 0.25 * (worked(p + vec2(0.34, 0.0)).r + worked(p - vec2(0.34, 0.0)).r + worked(p + vec2(0.0, 0.34)).r + worked(p - vec2(0.0, 0.34)).r);
	float down = smoothstep(0.02, 0.38, w.r - around + 0.25 * max(w.r, 0.0));          // down in a rut
	slime *= (1.0 - 0.45 * down) * (1.0 - 0.45 * crease);
	vec3 col = mix(floor_, dirt, bare);
	col = mix(col, slime, paste);
	// leaves lie on the road too, until it is kneaded
	float fallen = smoothstep(0.72, 0.75, texture(grain, p / 0.83 + 0.13).r) * (1.0 - kneaded) * smoothstep(0.45, 0.7, mid) * (1.0 - 0.7 * paste) * sharp;
	col = mix(col, vec3(0.21, 0.125, 0.045) * (0.6 + 0.8 * tiny), fallen * bare * 0.85);
	g = mix(g, (m.rg - 0.5) * 0.5 + (s.rg - 0.5) * 0.25, paste);
	if (kneaded > 0.01) {        // torn open: crumbs, roots, cracks
		vec2 q = p + vec2(w.r * 0.6, w.r * 0.35);        // or it would be drawn out along the walls
		vec3 crumb = texture(t_soil, q / 0.85).rgb;
		vec3 torn = texture(t_mud, q / 1.4).rgb;
		float dry = kneaded * (1.0 - 0.75 * down);
		g += ((crumb.rg - 0.5) * 1.5 + (torn.rg - 0.5) * 1.3) * dry;
		vec3 dirt_ = texture(c_soil, q / 0.85).rgb;
		col *= mix(1.0, clamp(0.30 + 1.45 * dirt_.g, 0.45, 1.35), dry * 0.9);
	}
	float rough = mix(0.96, 0.62, bare * 0.5 + paste * 0.35);
	rough = mix(rough, mix(0.38, mix(0.58, 0.34, down), kneaded), paste * smoothstep(0.15, 0.95, 0.35 * fine + 0.65 * mid + 0.25 * kneaded));
	float gloss = mix(0.18, 0.34, paste);
	float ao = (1.0 - 0.6 * down) * (1.0 - 0.35 * kneaded * smoothstep(0.15, -0.35, lumps(p)) * sharp);

	// rain
	float damp = wetness * (0.65 + 0.4 * big);
	col *= 1.0 - 0.38 * damp * (1.0 - paste);
	rough = mix(rough, 0.45, damp * 0.6);

	vec3 bumpy = normalize(n - vec3(g.x, 0.0, g.y) * 0.8);

	// under the river: pebbles and silt
	float below = smoothstep(0.12, -0.25, place.y);
	col = mix(col, mix(vec3(0.075, 0.062, 0.042), grit * vec3(0.13, 0.105, 0.075), 0.7), below);

	// rock with moss on top
	if (stone > 0.02) {
		vec3 b = pow(abs(n), vec3(4.0));
		b /= b.x + b.y + b.z;
		vec3 ds = vec3(0.0);
		float h = 0.0;
		rocky(place / 4.0, dx / 4.0, dy / 4.0, b, ds, h);
		h /= 0.6;
		ds /= 0.15;
		float k = smoothstep(0.30, 0.62, stone + 0.45 * (h - 1.0) + 0.25 * (mid - 0.5)) * smoothstep(0.02, 0.15, stone);
		vec3 rock = mix(vec3(0.070, 0.068, 0.064), vec3(0.235, 0.228, 0.215), smoothstep(0.70, 1.35, h)) * (0.75 + 0.5 * big);
		float green = smoothstep(0.55, 0.72, mid * 0.6 + fine * 0.4 + 0.12 * n.y) * smoothstep(0.55, 0.9, n.y) * (1.0 - road);
		rock = mix(rock, moss * 0.9, green * 0.85);
		rock = mix(rock, slime * 1.3, kneaded * 0.6 + 0.25 * road);
		col = mix(col, rock, k);
		bumpy = normalize(mix(bumpy, n - (ds - n * dot(ds, n)) * 0.55, k));
		rough = mix(rough, mix(0.85, 0.5, damp), k);
		ao = mix(ao, clamp(h * 0.75, 0.4, 1.0), k);
		gloss = mix(gloss, 0.3, k);
	}

	// brown water in ruts and hollows
	float full = place.y - level_y;
	if (full > 0.0005) {
		// water stands level; where the swamp runs down to a bank there is only wet mud
		float tilt = abs(texture(t_pool, on_map(p + vec2(0.7, 0.0))).r - texture(t_pool, on_map(p - vec2(0.7, 0.0))).r) + abs(texture(t_pool, on_map(p + vec2(0.0, 0.7))).r - texture(t_pool, on_map(p - vec2(0.0, 0.7))).r);
		float cover = smoothstep(0.0, 0.05, full) * (1.0 - smoothstep(0.05, 0.16, tilt));
		vec2 t = p * 0.35 + TIME * vec2(0.013, 0.009);
		vec2 rip = vec2(texture(grain, t).r - texture(grain, t + vec2(0.012, 0.0)).r, texture(grain, t).r - texture(grain, t + vec2(0.0, 0.012)).r);
		vec3 broth = mix(vec3(0.125, 0.091, 0.061), vec3(0.074, 0.054, 0.036), smoothstep(0.03, 0.40, full));
		col = mix(col, broth, cover * 0.92);
		bumpy = normalize(mix(bumpy, vec3(rip.x * 0.10, 1.0, rip.y * 0.10), cover));
		rough = mix(rough, mix(0.06, 0.24, paste), cover * cover * cover);
		gloss = mix(gloss, mix(0.36, 0.20, paste), cover);        // slurry mirrors less than water
		ao = mix(ao, 1.0, cover);
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(bumpy, 0.0)).xyz);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = gloss;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
