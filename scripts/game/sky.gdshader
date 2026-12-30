shader_type sky;
render_mode use_quarter_res_pass;
// Real air: Rayleigh and Mie scattering, thin high clouds and a few heaps.
// Drawn at a quarter of the resolution, only the disc of the sun is sharp.
uniform vec3 sun;        // towards the sun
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
void sky() {
	if (!AT_QUARTER_RES_PASS && !AT_CUBEMAP_PASS) { float mm = dot(normalize(EYEDIR), sun); COLOR = QUARTER_RES_COLOR.rgb + vec3(60.0, 42.0, 24.0) * smoothstep(0.99996, 0.999985, mm); } else {
	vec3 d = normalize(vec3(EYEDIR.x, max(EYEDIR.y, 0.002), EYEDIR.z));
	vec3 c = air(d); float mu = dot(d, sun);
	vec3 lit = vec3(1.0, 0.72, 0.46) * 1.15;
	// high thin clouds drawn out by the wind, and a few heaps lower down
	vec2 q = d.xz / (d.y + 0.06);
	float warp = fbm(q * 0.6); vec2 ci = vec2(q.x * 0.35 + q.y * 0.9, q.x * 1.3 - q.y * 0.35) * vec2(0.35, 1.5) + warp * 1.4;
	float cir = smoothstep(0.48, 0.95, fbm(ci)) * smoothstep(0.03, 0.18, d.y) * 0.55;
	c = mix(c, lit * (0.42 + 1.3 * pow(max(mu, 0.0), 5.0)) + c * 0.45, cir);
	vec2 k = d.xz / (d.y + 0.11) * 0.95 + 4.7; float den = fbm(k + 0.35 * fbm(k * 2.3)); float cov = smoothstep(0.50, 0.68, den) * smoothstep(0.015, 0.07, d.y) * smoothstep(0.55, 0.25, d.y);
	vec2 to = normalize(sun.xz) * 0.10; float sh = 0.0; for (int i = 1; i <= 4; i++) { sh += max(fbm(k + to * float(i) + 0.35 * fbm((k + to * float(i)) * 2.3)) - 0.52, 0.0); }
	float light = exp(-sh * 7.0); vec3 cc = mix(c * 0.70 + vec3(0.13, 0.12, 0.14), lit * 1.05, light) + lit * pow(max(mu, 0.0), 12.0) * (1.0 - cov) * 1.5;
	c = mix(c, cc, cov * 0.88);
	COLOR = c;
	}
}
