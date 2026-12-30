shader_type spatial;
// The face of an instrument with its needle. The needle is worked out for every pixel, so its
// edge stays clean however small the dial is on the screen.
uniform sampler2D faces : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0);   // of the picture
uniform float turn = 0.0;                       // rad, clockwise from the top
uniform bool needle = true;
uniform float light = 0.3;

float along(vec2 p, vec2 d, float from, float to, float wide, float narrow) {
	float t = clamp(dot(p, d), from, to);
	return length(p - d * t) - mix(wide, narrow, (t - from) / (to - from));
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	// a little sharper than the usual choice of the finer picture
	vec3 c = texture(faces, part.xy + UV * part.zw, -0.6).rgb;
	float shine = light;
	if (needle) {
		float px = max(length(fwidth(p)) * 0.7, 0.002);
		vec2 d = vec2(sin(turn), cos(turn));
		float shade = along(p + vec2(-0.03, 0.05), d, -0.2, 0.80, 0.045, 0.02);
		c *= 1.0 - 0.55 * smoothstep(0.05, -0.03, shade);
		float n = smoothstep(px, -px, along(p, d, -0.2, 0.80, 0.050, 0.018));
		c = mix(c, vec3(1.0, 0.16, 0.03), n);
		shine = mix(shine, 0.75, n);
		float cap = smoothstep(px, -px, length(p) - 0.13);
		c = mix(c, vec3(0.03) + 0.10 * smoothstep(0.13, 0.0, length(p - vec2(-0.03, 0.04))), cap);
	}
	ALBEDO = c;
	ROUGHNESS = 0.5;
	EMISSION = c * shine;
}
