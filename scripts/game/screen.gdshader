shader_type spatial;
// The screen of the navigator. Its picture is finer than the few pixels it gets in the cabin,
// so every pixel takes the mean of what it covers: letters and roads stay whole.
uniform float bright = 1.15;
uniform sampler2D pic : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 a = dFdx(UV) / 4.0;
	vec2 b = dFdy(UV) / 4.0;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		for (int j = 0; j < 4; j++) {
			c += texture(pic, UV + a * (float(i) - 1.5) + b * (float(j) - 1.5)).rgb;
		}
	}
	ALBEDO = vec3(0.02);
	ROUGHNESS = 0.18;
	EMISSION = c / 16.0 * bright;
}
