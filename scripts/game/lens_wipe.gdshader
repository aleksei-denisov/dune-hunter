shader_type canvas_item;
render_mode blend_disabled;
// The glove goes over the glass from right to left. Between where it was and where it is now
// it takes a part of the dirt and drags the rest along in the lines of its fingers.
uniform sampler2D was : filter_linear, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float from = -1.0;
uniform float to = -1.0;
uniform float stroke = 0.0;        // every wipe leaves other lines
uniform float keep = 1.0;          // rain washes a little of everything down

void fragment() {
	vec2 at = UV;
	vec4 own = textureLod(was, at, 0.0);
	// four fingers side by side: their tips are not in line
	float tips = 0.020 * cos((at.y - 0.42) * 7.0) + 0.006 * abs(sin(at.y * 12.5));
	if (at.x > to + tips && at.x <= from + tips) {
		vec4 trail = vec4(0.0);
		float sum = 0.0;
		for (int i = 0; i < 10; i++) {
			float d = 0.004 + 0.021 * float(i);
			float w = 1.0 - float(i) / 11.0;
			float dy = 0.05 * d * sin(at.x * 7.0 + stroke * 2.1);
			trail += textureLod(was, vec2(min(at.x + d, 0.999), at.y + dy), 0.0) * w;
			sum += w;
		}
		trail /= sum;
		// lines of the glove, coarse and fine
		float bent = at.y + 0.05 * (at.x - 0.5) * (at.x - 0.5) + stroke * 0.137;
		float coarse = texture(grain, vec2(at.x * 0.05 + stroke * 0.31, bent * 2.6)).r;
		float fine = texture(grain, vec2(at.x * 0.09 + 0.5, bent * 9.0)).r;
		float line = smoothstep(0.36, 0.66, 0.6 * coarse + 0.4 * fine);
		vec4 left = own * mix(0.10, 0.42, line) + trail * mix(0.26, 0.74, line);
		float reached = 1.0 - 0.88 * smoothstep(0.78, 0.97, abs(at.y * 2.0 - 1.0));
		own = mix(own, left, reached);
	}
	COLOR = own * keep;
}
