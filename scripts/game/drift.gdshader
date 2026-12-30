shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
// Banks of dust or fog that blow past. Placed like the drops in falling.gdshader.
uniform sampler2D puff : filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 box = vec3(80.0, 12.0, 80.0);
uniform vec3 eye;
uniform vec3 went;
uniform vec3 color = vec3(0.7);
uniform float strength = 0.25;
uniform vec3 lamp;
uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
uniform float lamp_light = 0.0;
varying float seen;
varying vec3 shine;

void vertex() {
	vec3 at = mod(VERTEX * box + went * (0.75 + 0.5 * COLOR.r) - eye, box) - box * 0.5 + eye;
	at.y = eye.y + (VERTEX.y - 0.42) * box.y;
	float d = length(at - eye);
	float size = 4.0 + 6.0 * COLOR.g;
	seen = strength * smoothstep(3.0, 11.0, d) * (1.0 - smoothstep(0.36, 0.5, d / box.x)) * (0.5 + 0.5 * COLOR.b);
	vec2 c = UV * 2.0 - 1.0;
	float turn = COLOR.b * 6.28;
	c = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * c;
	VERTEX = at + (INV_VIEW_MATRIX[0].xyz * c.x * 1.5 + INV_VIEW_MATRIX[1].xyz * c.y * 0.7) * size;
	vec3 from = at - lamp;
	float away = length(from);
	shine = vec3(1.0, 0.93, 0.80) * lamp_light * smoothstep(0.70, 0.98, dot(from / max(away, 0.1), ahead)) / (1.0 + away * away * 0.02);
	if (seen < 0.004) { VERTEX = vec3(0.0, -1.0e5, 0.0); }
}

void fragment() {
	vec4 t = texture(puff, UV);
	float z = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float room = VERTEX.z - v.z / v.w;            // m to what is behind
	ALBEDO = color * (0.85 + 0.2 * t.r) + shine * 0.35;
	ALPHA = t.a * seen * smoothstep(0.0, 2.5, room);
	FOG = vec4(0.0);
}
