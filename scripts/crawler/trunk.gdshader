shader_type spatial;
// A felled trunk: wet bark, year rings on the cut, mud where it lies in it.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float birch = 0.0;
global uniform float wetness;
varying vec3 obj;
varying vec3 face;
varying vec3 world;

void vertex() {
	obj = VERTEX;
	face = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = atan(obj.z, obj.x) / 6.2832;
	float g = texture(grain, vec2(a * 3.0, obj.y * 0.55)).r;
	float f = texture(grain, vec2(a * 9.0, obj.y * 0.35)).r;
	vec3 col = vec3(0.085, 0.062, 0.045) * (0.45 + 1.1 * f);
	if (birch > 0.5) {
		float dash = smoothstep(0.62, 0.68, texture(grain, vec2(a * 0.55, obj.y * 1.3)).r);
		col = mix(vec3(0.36, 0.33, 0.28) * (0.7 + 0.5 * g), vec3(0.03, 0.024, 0.02), dash);
	}
	float cut = smoothstep(0.8, 0.95, abs(face.y));
	float r = length(obj.xz);
	vec3 wood = mix(vec3(0.32, 0.20, 0.10), vec3(0.20, 0.115, 0.055), 0.5 + 0.5 * sin(r * 420.0 + 6.0 * g));
	col = mix(col, wood * (0.7 + 0.5 * g), cut);
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float moss = smoothstep(0.50, 0.70, g * 0.6 + f * 0.25 + 0.22 * up.y) * (1.0 - cut);
	col = mix(col, vec3(0.042, 0.055, 0.016), moss * 0.7);
	float mud = smoothstep(0.62, 0.30, g * 0.55 + 0.35 + 0.35 * up.y);
	col = mix(col, vec3(0.055, 0.040, 0.027), mud);
	ALBEDO = col * (1.0 - 0.35 * wetness);
	ROUGHNESS = mix(0.88, 0.5, max(mud * 0.7, wetness * 0.6));
	SPECULAR = 0.35;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(face * (f - 0.5), 0.0)).xyz * 0.7);
}
