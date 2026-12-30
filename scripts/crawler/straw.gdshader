shader_type spatial;
render_mode cull_disabled;
// Dead grass. Pressed into the mud where a track went over it.
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D t_rut : filter_linear, repeat_enable;
global uniform float wetness;
varying float up;
varying float gone;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 w = textureLod(t_rut, foot.xz / 102.4, 0.0).rg;
	gone = smoothstep(0.03, 0.25, w.g + abs(w.r) * 3.0);
	up = VERTEX.y;
	float t = TIME * 1.6 + foot.x * 0.5 + foot.z * 0.3;
	VERTEX.x += sin(t) * 0.05 * up * up;
	VERTEX.y *= 1.0 - 0.93 * gone;
	VERTEX.xz *= 1.0 + 0.4 * gone;
	VERTEX.y -= gone * 0.06;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 c = texture(card, UV);
	float a = clamp((c.a - 0.4) / max(fwidth(c.a), 0.1) + 0.5, 0.0, 1.0);
	float dist = length(VERTEX);
	if (a < 0.4 || dist > 46.0 || gone > 0.8) { discard; }
	ALBEDO = c.rgb * 1.7 * (0.35 + 0.65 * up) * (1.0 - 0.35 * wetness);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = c.rgb * 0.25;
	AO = 0.4 + 0.6 * up;
}
