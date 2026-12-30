shader_type canvas_item;
render_mode blend_disabled;
// Two wiper blades, one on each half of the windscreen, swinging about a point below the
// glass. Between two angles they take a part of the mud and smear the rest.
uniform sampler2D was : filter_linear, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float from = 0.0;
uniform float to = 0.0;             // rad from the upright, clockwise
uniform float keep = 1.0;
uniform float wet = 0.0;
const vec2 SIZE = vec2(1280.0, 400.0);
const float LOW = 412.0;            // px, height of the pivot

void fragment() {
	vec4 own = textureLod(was, UV, 0.0);
	vec2 p = UV * SIZE;
	vec2 pivot = vec2(p.x < 640.0 ? 320.0 : 960.0, LOW);
	vec2 d = p - pivot;
	float r = length(d);
	float a = atan(d.x, -d.y);
	float lo = min(from, to);
	float hi = max(from, to);
	if (r > 70.0 && r < 352.0 && a >= lo && a <= hi && abs(from - to) > 0.0001) {
		float way = sign(to - from);
		vec4 trail = vec4(0.0);
		for (int i = 1; i <= 7; i++) {
			float b = a - way * 0.028 * float(i);
			trail += textureLod(was, (pivot + vec2(sin(b), -cos(b)) * r) / SIZE, 0.0) / 7.0;
		}
		// old rubber: some rings stay dirty
		float line = texture(grain, vec2(r * 0.011, 0.3)).r * 0.6 + texture(grain, vec2(r * 0.045, a * 0.05)).r * 0.4;
		line = smoothstep(0.40, 0.70, line);
		vec4 left = own * mix(0.30, 0.62, line) + trail * mix(0.10, 0.30, line);
		left *= mix(0.96, 0.62, wet);
		own = mix(own, left, smoothstep(70.0, 84.0, r) * smoothstep(352.0, 344.0, r));
	}
	if (keep < 1.0 && own.a > 0.01) {
		own += (fract(sin(dot(UV, vec2(127.1, 311.7)) + fract(TIME) * 61.0) * 43758.5453) - 0.5) / 255.0;
	}
	COLOR = max(own * mix(keep, 1.0, 0.8 * smoothstep(0.5, 0.95, own.a)), vec4(0.0));
}
