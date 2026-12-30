shader_type spatial;
render_mode depth_draw_never, cull_back;
// River and lake: tea-coloured bog water. The crawler leaves a wake in it.
#include "bog_common.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 boat;             // x, z, heading of the crawler, its speed in the water
uniform vec4 marks[24];        // rings on the water: x, z, age, strength
uniform float rain = 0.0;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float waves(vec2 p) {
	return texture(grain, p * 0.055 + TIME * vec2(0.011, 0.004)).r * 0.6 + texture(grain, p * 0.17 - TIME * vec2(0.008, 0.014)).r * 0.3 + texture(grain, p * 0.6 + TIME * vec2(0.02, 0.01)).r * 0.08;
}

float rings(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < 24; i++) {
		if (marks[i].w < 0.001) { continue; }
		float d = distance(p, marks[i].xy);
		float r = marks[i].z * 1.5;
		float k = exp(-pow((d - r) * 1.7, 2.0)) * marks[i].w * exp(-marks[i].z * 0.55);
		h += k * cos((d - r) * 6.0);
	}
	return h;
}

void fragment() {
	float ground = untouched(at.xz);
	float deep = at.y - ground;
	if (deep < 0.0 || at.x < 0.0 || at.x > 768.0) { discard; }
	float e = 0.12;
	float calm = mix(0.13, 0.05, smoothstep(6.0, 60.0, length(VERTEX)));
	float h = waves(at.xz) * 0.5 + rings(at.xz) * 0.12;
	float hx = waves(at.xz + vec2(e, 0.0)) * 0.5 + rings(at.xz + vec2(e, 0.0)) * 0.12;
	float hz = waves(at.xz + vec2(0.0, e)) * 0.5 + rings(at.xz + vec2(0.0, e)) * 0.12;
	vec3 n = normalize(vec3(-(hx - h) / e, 1.0, -(hz - h) / e) * vec3(calm, 1.0, calm));
	if (rain > 0.0) {
		vec2 c = floor(at.xz * 5.0);
		float r = fract(sin(dot(c, vec2(12.99, 78.23))) * 43758.5);
		float t = fract(TIME * 1.3 + r);
		float d = distance(fract(at.xz * 5.0), vec2(0.3 + 0.4 * r, 0.5)) - t * 0.4;
		n.xz += rain * 0.35 * cos(d * 40.0) * exp(-abs(d) * 14.0) * (1.0 - t);
		n = normalize(n);
	}
	float foam = smoothstep(0.45, 1.5, rings(at.xz) + 0.6 * (texture(grain, at.xz * 0.9).r - 0.4) + 0.3 * (texture(grain, at.xz * 2.7).r - 0.4)) * 0.45;
	foam = max(foam, smoothstep(0.10, 0.0, deep) * 0.15);
	vec3 tea = mix(vec3(0.060, 0.045, 0.022), vec3(0.012, 0.013, 0.010), smoothstep(0.1, 1.6, deep));
	ALBEDO = mix(tea, vec3(0.42, 0.38, 0.30), foam);
	ALPHA = clamp(mix(smoothstep(0.0, 0.05, deep) * 0.45, 0.965, 1.0 - exp(-deep * 2.3)) + foam, 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.05, 0.16, smoothstep(5.0, 60.0, length(VERTEX))), 0.6, foam);
	SPECULAR = 0.32;
}
