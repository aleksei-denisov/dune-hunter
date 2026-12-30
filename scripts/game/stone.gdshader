shader_type spatial;
render_mode cull_disabled;
// Boulders: rock seen from three sides, sand lying on top and blown against the foot.

uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap;
global uniform float wetness;

varying vec3 place;
varying vec3 up_n;
varying float low;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
	up_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	low = VERTEX.y;
}

void fragment() {
	vec3 n = normalize(up_n);
	vec3 b = pow(abs(n), vec3(4.0));
	b /= b.x + b.y + b.z;
	vec3 q = place * 0.4;
	vec3 x = texture(t_rock, q.zy).rgb;
	vec3 y = texture(t_rock, q.xz).rgb;
	vec3 z = texture(t_rock, q.xy).rgb;
	float h = (x.b * b.x + y.b * b.y + z.b * b.z) / 0.6;
	vec3 g = vec3(0.0, x.g - 0.5, x.r - 0.5) * b.x + vec3(y.r - 0.5, 0.0, y.g - 0.5) * b.y + vec3(z.r - 0.5, z.g - 0.5, 0.0) * b.z;
	n = normalize(n - g * 2.2);
	vec3 col = COLOR.rgb * mix(vec3(0.45), vec3(1.25), smoothstep(0.75, 1.35, h));
	vec3 dust = vec3(0.42, 0.30, 0.18);
	col = mix(col, dust, smoothstep(0.70, 1.0, n.y + 0.35 * (h - 1.0)) * 0.45 + smoothstep(0.18, -0.05, low) * 0.6);
	ALBEDO = col * (1.0 - 0.45 * wetness);
	ROUGHNESS = mix(0.9, 0.38, wetness * smoothstep(-0.2, 0.6, n.y));
	SPECULAR = 0.3;
	AO = clamp(h * 0.85, 0.4, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
