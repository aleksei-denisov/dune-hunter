shader_type sky;
render_mode use_quarter_res_pass;
// Real air: Rayleigh and Mie scattering, thin high clouds and a few heaps.
// Drawn at a quarter of the resolution, only the sun, the moon and the stars are sharp.
uniform vec3 sun;            // towards the sun
uniform vec3 moon = vec3(0.0, -1.0, 0.0);
uniform vec3 lit = vec3(1.15, 0.828, 0.529);     // light on the clouds
uniform float level = 1.0;   // 0 night .. 1 day
uniform float night = 0.0;   // 1 = all the stars
uniform float dusk = 0.0;    // 1 = the sun is just setting: the eye opens, the sky glows
uniform float cover = 0.0;   // more clouds
uniform float veil = 0.0;    // rain, fog, dust: 1 = nothing of the sky is left
uniform vec3 tone = vec3(0.5);   // colour of that
const float RE = 6360e3; const float RA = 6420e3;
const vec3 BR = vec3(5.8e-6, 13.5e-6, 33.1e-6); const float BM = 9e-6;
float hit(vec3 o, vec3 d, float r) { float b = dot(o, d); float c = dot(o, o) - r * r; return -b + sqrt(max(b * b - c, 0.0)); }
vec3 air(vec3 d) {
	vec3 o = vec3(0.0, RE + 400.0, 0.0); float L = hit(o, d, RA) / 20.0; float mu = dot(d, sun);
	float pr = 0.0597 * (1.0 + mu * mu); float g = 0.78; float pm = 0.1194 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
	vec3 sr = vec3(0.0); vec3 sm = vec3(0.0); float tr = 0.0; float tm = 0.0;
	for (int i = 0; i < 20; i++) {
		vec3 q = o + d * (float(i) + 0.5) * L; float h = length(q) - RE; float hr = exp(-h / 8000.0) * L; float hm = exp(-h / 1400.0) * L; tr += hr; tm += hm;
		float l = hit(q, sun, RA) / 8.0; float a = 0.0; float b = 0.0;
		for (int j = 0; j < 8; j++) { float hh = max(length(q + sun * (float(j) + 0.5) * l) - RE, 0.0); a += exp(-hh / 8000.0) * l; b += exp(-hh / 1400.0) * l; }
		vec3 t = exp(-(BR * (tr + a) + BM * 1.1 * (tm + b))); sr += t * hr; sm += t * hm;
	}
	return 17.0 * (sr * BR * pr + sm * BM * pm);
}
float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 7; i++) { s += a * vn(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 3.1; a *= 0.5; } return s; }
// Stars sit in the cells of a grid, each cell has at most one.
vec3 stars(vec3 d) {
	vec3 p = d * 190.0; vec3 c = floor(p);
	float h = fract(sin(dot(c, vec3(127.1, 311.7, 74.7))) * 43758.5453);
	if (h < 0.9905) { return vec3(0.0); }
	vec3 r = fract(sin(vec3(h * 917.3, h * 531.9, h * 277.1)) * 4375.5453);
	float away = length(cross(d, normalize(c + 0.3 + 0.4 * r)));
	float bright = pow(r.x, 6.0) * 4.0 + 0.22;
	return mix(vec3(1.0, 0.82, 0.65), vec3(0.72, 0.84, 1.0), r.y) * bright * smoothstep(0.00125, 0.0002, away);
}
vec3 moon_face(vec3 d) {
	float mm = dot(d, moon);
	if (mm < 0.9998) { return vec3(0.0); }
	vec3 x = normalize(cross(moon, vec3(0.0, 1.0, 0.1))); vec3 y = cross(x, moon);
	vec2 q = vec2(dot(d, x), dot(d, y)) / 0.0085; float r = length(q);
	float seas = smoothstep(0.42, 0.68, fbm(q * 1.7 + 3.0)) * 0.45 + 0.2 * (fbm(q * 6.0) - 0.5);
	return vec3(1.0, 0.96, 0.88) * 2.6 * (0.95 - seas) * smoothstep(1.0, 0.94, r);
}
void sky() {
	if (!AT_QUARTER_RES_PASS && !AT_CUBEMAP_PASS) {
		vec3 d = normalize(EYEDIR); float mm = dot(d, sun); float clear = QUARTER_RES_COLOR.a;
		COLOR = QUARTER_RES_COLOR.rgb + vec3(60.0, 42.0, 24.0) * smoothstep(0.99996, 0.999985, mm) * (1.0 - veil) * (1.0 - veil) * smoothstep(-0.03, 0.10, sun.y);
		if (night > 0.0) { COLOR += (stars(d) * night * smoothstep(0.0, 0.25, d.y) + moon_face(d) * night) * clear; }
	} else {
	vec3 d = normalize(vec3(EYEDIR.x, max(EYEDIR.y, 0.002), EYEDIR.z));
	vec3 c = vec3(0.0); float mu = dot(d, sun);
	bool hidden = veil > 0.9;       // behind rain or fog a tenth of it shows, a rough guess will do
	if (hidden) { c = mix(vec3(0.55, 0.62, 0.72), vec3(0.22, 0.36, 0.62), smoothstep(0.0, 0.5, d.y)) * level; }
	else if (sun.y > -0.22) { c = air(d); }
	if (dusk > 0.01) {
		vec2 way = normalize(sun.xz + 0.0001);
		float toward = 0.5 + 0.5 * dot(normalize(d.xz + 0.0001), way);
		vec3 low = mix(vec3(0.20, 0.17, 0.25), vec3(0.95, 0.42, 0.17), toward * toward);
		vec3 high = mix(vec3(0.045, 0.075, 0.17), vec3(0.13, 0.15, 0.24), toward);
		vec3 glow = mix(high, low, exp(-d.y * mix(7.0, 5.0, toward)));
		c = mix(c, max(c, glow), dusk);
	}
	if (night > 0.0) {
		float mo = max(dot(d, moon), 0.0);
		vec3 dark = mix(vec3(0.020, 0.027, 0.043), vec3(0.007, 0.011, 0.024), smoothstep(0.0, 0.6, d.y));
		dark += vec3(0.040, 0.052, 0.075) * (pow(mo, 6.0) * 0.5 + pow(mo, 90.0) * 1.4) * smoothstep(-0.05, 0.15, moon.y);
		float band = dot(d, normalize(vec3(0.62, 0.35, -0.70)));       // the Milky Way
		dark += vec3(0.050, 0.048, 0.056) * exp(-band * band * 22.0) * smoothstep(0.30, 0.75, fbm(d.xz * 5.0 + d.y * 3.0)) * smoothstep(0.05, 0.4, d.y);
		c += dark * night;
	}
	// high thin clouds drawn out by the wind, and a few heaps lower down
	vec2 q = d.xz / (d.y + 0.06);
	float warp = fbm(q * 0.6); vec2 ci = vec2(q.x * 0.35 + q.y * 0.9, q.x * 1.3 - q.y * 0.35) * vec2(0.35, 1.5) + warp * 1.4;
	float cir = smoothstep(0.48, 0.95, fbm(ci)) * smoothstep(0.03, 0.18, d.y) * 0.55;
	c = mix(c, lit * (0.42 + 1.3 * pow(max(mu, 0.0), 5.0)) + c * 0.45, cir);
	vec2 k = d.xz / (d.y + 0.11) * 0.95 + 4.7; float den = fbm(k + 0.35 * fbm(k * 2.3)); float cov = smoothstep(0.50 - 0.16 * cover, 0.68 - 0.12 * cover, den) * smoothstep(0.015, 0.07, d.y) * smoothstep(0.55 + cover, 0.25 + cover * 0.5, d.y);
	vec3 from = sun.y > -0.05 ? sun : moon;
	vec2 to = normalize(from.xz) * 0.10; float sh = hidden ? 0.1 : 0.0; for (int i = 1; i <= (hidden ? 0 : 4); i++) { sh += max(fbm(k + to * float(i) + 0.35 * fbm((k + to * float(i)) * 2.3)) - 0.52, 0.0); }
	float light = exp(-sh * 7.0); vec3 cc = mix(c * 0.70 + vec3(0.13, 0.12, 0.14) * level, lit * 1.05, light) + lit * pow(max(mu, 0.0), 12.0) * (1.0 - cov) * 1.5;
	c = mix(c, cc, cov * 0.88);
	// a veil is lighter low down and around the sun
	vec3 grey = tone * (0.80 + 0.30 * exp(-d.y * 4.0) + 0.12 * (fbm(d.xz / (d.y + 0.25) * 1.3) - 0.5));
	grey += tone * (0.55 * pow(max(mu, 0.0), 10.0) + 0.5 * pow(max(mu, 0.0), 80.0)) * smoothstep(-0.05, 0.1, sun.y);
	c = mix(c, grey, veil);
	COLOR = c;
	if (AT_QUARTER_RES_PASS) { ALPHA = (1.0 - cov * 0.92) * (1.0 - cir * 0.6) * (1.0 - veil); }
	}
}
