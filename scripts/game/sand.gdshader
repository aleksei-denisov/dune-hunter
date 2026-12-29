shader_type spatial;
// Sand. COLOR.r is softness: loose sand is redder and darker, so it can be read
// from the driver's seat. Patterns repeat every 64 m, the size of the finest
// tile, so they run on across tile borders.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 firm : source_color = vec3(0.86, 0.70, 0.47);
uniform vec3 loose : source_color = vec3(0.76, 0.47, 0.25);

varying vec2 ground;
varying vec3 up_n;

void vertex() {
	ground = VERTEX.xz;
	up_n = NORMAL;
}

void fragment() {
	float dist = length(VERTEX);
	float big = texture(grain, ground / 64.0).r;
	float fine = texture(grain, ground / 8.0).r;
	vec3 col = mix(firm, loose, smoothstep(0.15, 0.85, COLOR.r));
	col *= 0.86 + 0.18 * big + 0.16 * mix(fine, 0.5, smoothstep(30.0, 120.0, dist));

	// wind ripples, about half a metre apart, close to the camera only
	vec2 wave = vec2(110.0, 46.0) * 6.2831853 / 64.0;
	float phase = dot(ground, wave) + 7.0 * big + 2.0 * fine;
	float near = 1.0 - smoothstep(10.0, 45.0, dist);
	vec3 n = normalize(up_n);
	n.xz -= normalize(wave) * cos(phase) * 0.22 * near;
	col *= 1.0 + 0.05 * sin(phase) * near;

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
