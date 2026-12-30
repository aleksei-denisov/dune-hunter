shader_type canvas_item;
render_mode blend_mul;
// A used paper map: fibres, the light on its folds, brown worn edges.

uniform vec2 size = vec2(1200.0, 650.0);
uniform float open = 1.0;             // 0 folded .. 1 flat

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fold(float d, float n) {
	// one side lies in the light, the other in the shade, the crease itself is rubbed white
	return 1.0 + 0.10 * sign(d) * exp(-abs(d) / 26.0) + 0.16 * (1.0 - smoothstep(0.4, 2.2, abs(d))) * n;
}

void fragment() {
	vec2 p = UV * size;
	float n = 0.55 * noise(p * 0.013) + 0.30 * noise(p * 0.05) + 0.15 * noise(p * 0.4);
	vec3 c = vec3(1.0, 0.965, 0.885) * (0.90 + 0.16 * n);
	float wave = (noise(p * 0.02) - 0.5) * 3.0;
	for (int i = 1; i < 4; i++) { c *= fold((p.x - size.x * float(i) / 4.0 + wave) * (mod(float(i), 2.0) * 2.0 - 1.0), noise(p * 0.3)); }
	c *= fold(p.y - size.y * 0.5 + wave, noise(p * 0.3));
	float edge = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y)) + (noise(p * 0.06) - 0.5) * 26.0;
	c *= mix(vec3(0.52, 0.37, 0.22), vec3(1.0), smoothstep(-6.0, 38.0, edge));
	// while it unfolds every other panel is turned away from the lamp
	float side = mod(floor(UV.x * 4.0), 2.0) * 2.0 - 1.0;
	c *= 1.0 - (1.0 - open) * (0.32 - 0.30 * side) - (1.0 - open) * 0.25 * abs(fract(UV.x * 4.0) - 0.5);
	COLOR = vec4(c, 1.0);
}
