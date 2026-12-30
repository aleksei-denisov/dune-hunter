shader_type spatial;
render_mode cull_disabled;
// Steel cable: UV.x round it, UV.y metres along it. Strands wound round each other, bare where
// it runs over the drum, rust and clay between the strands.
global uniform float wetness;

void fragment() {
	float strand = UV.x * 6.0 + UV.y * 14.0;
	float seen = 1.0 - smoothstep(0.25, 0.9, fwidth(strand));
	float h = mix(0.6, abs(sin(strand * 3.14159)), seen);
	float worn = 0.5 + 0.5 * sin(UV.y * 1.7 + 2.0 * sin(UV.y * 0.43));
	vec3 steel = mix(vec3(0.34, 0.33, 0.31), vec3(0.27, 0.20, 0.14), worn * 0.6);
	ALBEDO = steel * mix(0.35, 1.25, h) * (1.0 - 0.2 * wetness);
	METALLIC = 0.35;
	ROUGHNESS = mix(0.42, 0.30, wetness);
	SPECULAR = 0.6;
}
