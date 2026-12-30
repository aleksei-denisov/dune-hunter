shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Trunks and the flat pictures of twigs. COLOR.r: 1 = picture, 0 = bark; g = shade; b = sways.
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 bark = vec3(0.10, 0.075, 0.055);
uniform float white = 0.0;          // birch
uniform float soft = 0.5;           // how round the light falls on the pictures
uniform float wind = 1.0;
global uniform float wetness;
varying vec3 obj;
varying float kind;
varying vec3 own;

void vertex() {
	kind = COLOR.r;
	obj = VERTEX;
	own = COLOR.rgb;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.1 + MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.09;
	float sway = (sin(t) * 0.6 + sin(t * 2.3 + w.y) * 0.4) * 0.0045 * wind * COLOR.b;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.7;
}

void fragment() {
	if (kind > 0.5) {
		vec4 c = texture(card, UV);
		float a = clamp((c.a - 0.36) / max(fwidth(c.a), 0.08) + 0.5, 0.0, 1.0);
		if (a < 0.35) { discard; }
		ALBEDO = c.rgb * (0.55 + 0.45 * own.g) * (1.0 - 0.3 * wetness);
		ROUGHNESS = 0.8;
		SPECULAR = 0.2;
		NORMAL = normalize(mix(NORMAL * (FRONT_FACING ? 1.0 : -1.0), normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), soft));
		BACKLIGHT = c.rgb * 0.35;
		AO = 0.45 + 0.55 * own.g;
	} else {
		float a = atan(obj.z, obj.x) / 6.2832;
		vec2 q = vec2(a * 2.0, UV.y);
		float g = texture(grain, q * vec2(3.0, 0.9)).r;
		vec3 col = bark * (0.55 + 0.95 * g);
		float moss = smoothstep(0.55, 0.75, texture(grain, q * 0.7).r + 0.25 - UV.y * 0.12);
		if (white > 0.5) {
			float dash = smoothstep(0.63, 0.69, texture(grain, vec2(q.x * 0.35, q.y * 0.9)).r);
			float old = smoothstep(1.6, 0.2, UV.y + 1.1 * (g - 0.5));
			col = mix(vec3(0.44, 0.41, 0.36) * (0.8 + 0.4 * g), vec3(0.035, 0.028, 0.024), max(dash, old * 0.85));
			col = mix(col, vec3(0.09, 0.065, 0.05), smoothstep(0.55, 0.9, own.g));
		}
		col = mix(col, vec3(0.045, 0.055, 0.018), moss * 0.55);
		ALBEDO = col * (1.0 - 0.35 * wetness);
		ROUGHNESS = 0.9;
		SPECULAR = 0.25;
	}
}
