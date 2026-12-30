shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The flat fan out of the nozzle. UV.x = across the fan, UV.y = m from the nozzle.
// Smooth as glass at first, then it tears into threads and at last into drops.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 light = vec3(1.0);
uniform float power = 1.0;

void fragment() {
	float along = UV.y;
	float edge = abs(UV.x * 2.0 - 1.0);
	float lay = COLOR.r;
	float fast = TIME * 13.0;
	float threads = texture(grain, vec2(UV.x * 2.6 + lay, along * 0.07 - fast * 0.10)).r;
	float fine = texture(grain, vec2(UV.x * 6.5 + 0.3 - lay, along * 0.30 - fast * 0.40)).r;
	float drops = texture(grain, vec2(UV.x * 5.0 + lay * 3.1, along * 1.9 - fast * 2.1)).r;
	float torn = smoothstep(0.10, 1.1, along);
	float a = mix(0.9, smoothstep(0.44, 0.70, threads * 0.55 + fine * 0.45), torn);
	a *= mix(1.0, smoothstep(0.38, 0.66, drops), smoothstep(0.7, 2.4, along) * 0.9);
	a += 0.035 * torn;                       // the fine spray between
	// thin out towards a ragged rim
	a *= 1.0 - smoothstep(0.62, 1.0, edge + (fine - 0.5) * 0.5 * torn);
	a *= mix(1.0, 0.34, smoothstep(0.05, 2.0, along)) * (1.0 - smoothstep(3.2, 4.8, along));
	ALBEDO = light * (0.78 + 0.40 * fine);
	ALPHA = clamp(a * power, 0.0, 1.0);
}
