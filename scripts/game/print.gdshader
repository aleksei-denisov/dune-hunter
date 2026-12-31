shader_type canvas_item;
render_mode blend_mix, unshaded;
// What a tyre does to the ground, seen from above, see prints.gd.
//   UV      x across, 1 = edge of the tyre; y metres along
//   COLOR   r depth, g sharpness of the tread (0 = fades out), b rubber, a sliding
// Output: r height (0.5 = untouched), g pressed, b rubber.

uniform sampler2D grain : repeat_enable, filter_linear;
uniform float lugs = 1.0;

varying vec4 mark;

void vertex() { mark = COLOR; }

float edge(float x, float a, float b) { return smoothstep(a, a + 0.12, x) * (1.0 - smoothstep(b - 0.12, b, x)); }

void fragment() {
	if (UV.x > 5.0) {                    // only wiping
		COLOR = vec4(0.5, 0.0, 0.0, 1.0);
	} else {
		float u = UV.x;
		float a = abs(u);
		float v = UV.y;
		float rough = texture(grain, vec2(u * 0.13 + 0.31, v * 0.47)).r - 0.5;
		float crumbs = texture(grain, vec2(u * 0.55, v * 1.90)).r - 0.5;
		float depth = mark.r;
		// the wall is not a straight line, the soil breaks off here and there
		float wall = 1.0 + 0.22 * rough + 0.10 * crumbs;
		float bed = 1.0 - smoothstep(wall - 0.16, wall + 0.06, a);
		float ridge = smoothstep(wall - 0.04, wall + 0.14, a) * (1.0 - smoothstep(wall + 0.16, 1.58, a));
		ridge *= clamp(0.75 + 2.2 * rough + 1.6 * crumbs, 0.0, 1.6) * (1.0 + 0.6 * mark.a);
		// blocks of the tread in two staggered rows, bars on the shoulders
		float v2 = v + (u > 0.0 ? 0.06 : 0.0);
		float row = fract((v2 + a * 0.045) / 0.12);
		float bar = fract((v2 + 0.055) / 0.12);
		float block = edge(row, 0.08, 0.68) * smoothstep(0.05, 0.12, a) * (1.0 - smoothstep(0.52, 0.60, a));
		block = max(block, edge(bar, 0.10, 0.62) * smoothstep(0.62, 0.70, a) * (1.0 - smoothstep(0.96, 1.04, a)));
		// a spinning or sliding tyre wipes them out and leaves streaks
		float clear_ = (1.0 - smoothstep(0.15, 0.6, mark.a)) * mark.g * lugs;
		float streaks = (texture(grain, vec2(u * 0.9, v * 0.06)).r - 0.5) * smoothstep(0.1, 0.6, mark.a) * lugs;
		float h = -depth * bed * (0.80 + 0.35 * rough) + 0.50 * depth * ridge;
		float tread = min(0.24, 0.10 + depth * 0.7) * smoothstep(0.0, 0.10, depth);
		h += bed * tread * ((0.40 - block) * clear_ + streaks * 0.9 + 0.16 * crumbs * lugs);
		float rubber = mark.b * bed * mix(1.0, 0.45 + 0.75 * block, clear_) * (0.75 + 0.6 * rough);
		float solid = smoothstep(0.0, 0.05, depth);
		float shown = max(bed, min(ridge, 1.0) * 0.9) * max(solid, mark.b) * smoothstep(0.0, 0.42, mark.g);
		COLOR = vec4(0.5 + 0.5 * clamp(h, -1.0, 1.0) * solid, bed * solid * (0.75 + 0.25 * block * clear_), rubber, shown);
	}
}
