// What the tracks have done to the ground, the same for the ground and for the clods on it.
uniform sampler2D t_rut : filter_linear, repeat_enable;           // pressed, kneaded: 102 m around
uniform sampler2D t_far : filter_linear, repeat_disable;          // the whole map, 0.8 m
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 near;
const float SPAN = 102.4;

vec2 worked(vec2 p) {
	vec2 w = max(abs(p - near) - 40.0, 0.0);
	float close = 1.0 - clamp(max(w.x, w.y) / 4.0, 0.0, 1.0);
	vec2 far = texture(t_far, p / 768.0).rg;
	return mix(far, textureLod(t_rut, p / SPAN, 0.0).rg, close);
}

// torn clay: round clods with creases between them
float lumps(vec2 p) {
	float a = textureLod(grain, p * 0.27, 0.0).r;
	float b = textureLod(grain, p * 0.70 + 0.3, 0.0).r;
	return 0.55 - 2.3 * abs(a - 0.5) - 1.3 * abs(b - 0.5);
}

// m, how rough: heaps are all clods, the floor of a rut is pressed smooth
float roughness_of(vec2 w) {
	return w.g * (0.035 + 0.075 * smoothstep(0.0, 0.16, -w.r)) * (1.0 - 0.6 * smoothstep(0.12, 0.35, w.r));
}
