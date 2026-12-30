shader_type canvas_item;
render_mode blend_disabled;
// The glove goes over the glass from right to left. Between where it was and where it is now
// it takes a part of the dirt and drags the rest along in the lines of its fingers.
uniform sampler2D was : filter_linear, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float from = -1.0;
uniform float to = -1.0;
uniform float stroke = 0.0;        // every wipe leaves other lines
uniform float wet = 0.0;           // 1 = water on the glass: the dirt turns to slurry and smears far
uniform float keep = 1.0;          // rain washes a little of everything down

void fragment() {
	vec2 at = UV;
	vec4 own = textureLod(was, at, 0.0);
	// four fingers side by side: their tips are not in line
	float tips = 0.020 * cos((at.y - 0.42) * 7.0) + 0.006 * abs(sin(at.y * 12.5));
	if (at.x > to + tips && at.x <= from + tips) {
		vec4 trail = vec4(0.0);
		float sum = 0.0;
		vec4 thick = vec4(0.0);           // the dirtiest place the glove has just come over
		// ragged, so that no blot keeps its outline
		vec2 rough = wet * vec2(0.030, 0.018) * vec2(texture(grain, at * 2.3 + stroke * 0.17).r, texture(grain, at.yx * 2.9).r - 0.5);
		int many = wet > 0.05 ? 28 : 10;       // close together, or a blot would be printed again and again
		for (int i = 0; i < many; i++) {
			float d = 0.004 + mix(0.021, 0.016, wet) * float(i) + rough.x;
			float w = 1.0 - float(i) / float(many + 1);
			float dy = 0.05 * d * sin(at.x * 7.0 + stroke * 2.1) + wet * 0.012 * sin(float(i) * 0.7 + stroke) + rough.y;
			vec4 there = textureLod(was, vec2(min(at.x + d, 0.999), at.y + dy), 0.0);
			trail += there * w;
			there *= 1.0 - float(i) / float(many + 3);
			thick = there.a > thick.a ? there : thick;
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
		// slurry: hardly any of it leaves the glass, it is spread into broad cloudy streaks
		float broad = smoothstep(0.25, 0.75, coarse);
		vec4 slurry = own * mix(0.10, 0.30, broad) + mix(trail, thick, 0.65) * mix(0.35, 0.86, broad);
		slurry *= min(1.0, 0.85 / max(slurry.a, 0.001));
		left = mix(left, slurry, wet);
		own = mix(own, left, reached);
	}
	// the picture has only 256 steps: without a little noise the washing would round red down
	// and leave green, and brown mud would turn into moss
	if (keep < 1.0 && own.a > 0.01) {
		own += (fract(sin(dot(at, vec2(127.1, 311.7)) + fract(TIME) * 61.0) * 43758.5453) - 0.5) / 255.0;
	}
	COLOR = own * mix(keep, 1.0, 0.95 * smoothstep(0.45, 0.85, own.a));     // caked mud stays, only the thin dirt runs off
}
