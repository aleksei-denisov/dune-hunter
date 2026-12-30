shader_type spatial;
// A flying lump of mud: wet, and never as big as a boulder right before the eye.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 own;

void vertex() {
	own = VERTEX;
	float luck = fract(float(INSTANCE_ID) * 0.6180339);
	VERTEX *= mix(0.30, 1.0, luck * luck * luck) * smoothstep(0.4, 3.0, length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
	VERTEX.y *= 1.5;
}

void fragment() {
	float n = texture(grain, own.xz * 0.35 + own.y * 0.21).r;
	ALBEDO = COLOR.rgb * (0.6 + 0.9 * n);
	ROUGHNESS = 0.42;
	SPECULAR = 0.45;
}
