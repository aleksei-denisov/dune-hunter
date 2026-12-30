shader_type spatial;
// A lump of earth. COLOR = the ground it came from.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 own;

void vertex() { own = VERTEX; }

void fragment() {
	float n = texture(grain, own.xz * 0.35 + own.y * 0.21).r;
	float f = texture(grain, own.xy * 1.7 + own.z).r;
	ALBEDO = COLOR.rgb * (0.45 + 0.55 * n + 0.45 * f);
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
}
