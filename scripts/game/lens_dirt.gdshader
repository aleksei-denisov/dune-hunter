shader_type canvas_item;
// One piece of dirt on the glass. The whole part of UV says which: x = its number, y = its
// kind (0 grain, 1 lump, 2 splash, 3 scratch, 4 spray). COLOR.a = how thick.
// Soft edges: it sits right in front of the eye.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 cell = floor(UV);
	vec2 at = fract(UV);
	vec2 p = at * 2.0 - 1.0;
	float r = length(p);
	vec2 own = vec2(h1(cell + 0.3), h1(cell + 7.7));
	float n0 = texture(grain, at * 0.30 + own).r - 0.5;
	float n1 = texture(grain, at * 0.95 + own.yx).r - 0.5;
	float a = 0.0;
	float shade = 1.0;
	if (cell.y < 0.5) {
		a = smoothstep(0.95, 0.25, r + n0 * 0.7);
	} else if (cell.y < 1.5) {             // torn, thick in the middle
		float d = r + n0 * 1.5 + n1 * 0.5;
		a = smoothstep(0.74, 0.50, d) * smoothstep(1.0, 0.85, r);
		shade = 0.62 + 0.45 * smoothstep(0.1, 0.7, d) + 0.7 * n1;
	} else if (cell.y < 2.5) {             // a core, fingers and drops flung outwards
		float turn = atan(p.y, p.x);
		float fingers = texture(grain, vec2(turn * 0.32 + own.x, own.y)).r - 0.45;
		float core = smoothstep(0.42, 0.26, r + n0 * 0.6 - max(fingers, 0.0) * 1.5);
		vec2 g = vec2(turn * 3.2, r * 4.5);
		vec2 gc = floor(g);
		vec2 h = vec2(h1(gc + cell * 3.1), h1(gc + 5.0 + cell));
		float drop = step(0.62, h.x) * smoothstep(0.42, 0.18, length((fract(g) - 0.5) * vec2(1.0, 0.8)) + 0.15 * h.y) * step(0.35, r) * smoothstep(1.0, 0.8, r);
		a = max(core, drop * 0.9);
		shade = 0.72 + 0.35 * smoothstep(0.0, 0.4, r) + 0.6 * n1;
	} else if (cell.y < 3.5) {
		a = smoothstep(1.0, 0.1, abs(p.y) + n1 * 0.8) * smoothstep(1.0, 0.5, abs(p.x));
	} else if (cell.y > 4.5) {             // a slap of mud: thick, ragged, with a relief
		float d = r + n0 * 1.1 + n1 * 0.45;
		a = smoothstep(0.80, 0.62, d) * smoothstep(1.0, 0.88, r);
		float n2 = texture(grain, at * 0.95 + own.yx + vec2(0.0, 0.035)).r - 0.5;
		shade = 1.45 + 0.7 * n1 + 2.2 * (n2 - n1) + 0.25 * smoothstep(0.75, 0.35, d);
		shade = mix(shade, 1.45, 0.62 * smoothstep(0.35, 0.55, COLOR.g));      // snow is soft
	} else {                               // a cloud of fine grains
		vec2 g = p * 6.5;
		vec2 gc = floor(g);
		vec2 h = vec2(h1(gc + cell * 1.7), h1(gc + 11.0 + cell));
		float size = 0.10 + 0.22 * h.x * h.y;
		a = step(0.45 + 0.5 * r, h1(gc + 23.0 + cell)) * smoothstep(size, size * 0.3, length(fract(g) - 0.3 - 0.4 * h));
		a = max(a, 0.10 * smoothstep(1.0, 0.2, r + n0));
	}
	COLOR = vec4(COLOR.rgb * shade, clamp(a, 0.0, 1.0) * COLOR.a);
}
