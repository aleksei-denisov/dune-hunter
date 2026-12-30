// The map on the graphics card, the same numbers that BogMap.height() gives.
uniform sampler2D t_high : filter_nearest, repeat_disable;        // m, every half metre
const float NODES = 1537.0;
const float NODE = 0.5;

float untouched(vec2 p) {
	vec2 q = clamp(p / NODE, vec2(0.0), vec2(NODES - 1.001));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	float a = texelFetch(t_high, i, 0).r;
	float b = texelFetch(t_high, i + ivec2(1, 0), 0).r;
	float c = texelFetch(t_high, i + ivec2(0, 1), 0).r;
	float d = texelFetch(t_high, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec2 on_map(vec2 p) { return (p / NODE + 0.5) / NODES; }
