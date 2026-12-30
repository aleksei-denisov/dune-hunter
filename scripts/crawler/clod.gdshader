shader_type spatial;
render_mode world_vertex_coords;
// Clods of clay beside the ruts. They lie on the ground as it is now, and are gone where a
// track has pressed them in.
#include "bog_common.gdshaderinc"
#include "bog_worked.gdshaderinc"
varying vec3 own;
varying float luck;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 w = worked(o.xz);
	float ground = untouched(o.xz) - w.r + roughness_of(w) * lumps(o.xz);
	own = VERTEX - o;
	luck = fract(float(INSTANCE_ID) * 0.6180339);
	float there = 1.0 - smoothstep(0.05, 0.14, w.r);
	VERTEX = vec3(o.x, ground, o.z) + own * there;
}

void fragment() {
	float n = texture(grain, own.xz * 2.1 + own.y * 1.3 + luck).r;
	ALBEDO = mix(vec3(0.100, 0.073, 0.050), vec3(0.150, 0.110, 0.077), luck) * (0.55 + 0.9 * n);
	ROUGHNESS = mix(0.66, 0.85, luck);
	SPECULAR = 0.18;
}
