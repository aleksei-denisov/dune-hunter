shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled;
// One drop, drawn out along its flight, or one puff of mist. See water_bits.gdshader.

uniform sampler2D shape : source_color, filter_linear_mipmap;
uniform bool mist = false;
uniform vec3 light = vec3(1.0);
uniform sampler2D depth : hint_depth_texture, filter_nearest;
varying vec4 bit;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 way = normalize(MODEL_MATRIX[1].xyz);
	vec3 look = normalize(CAMERA_POSITION_WORLD - at);
	float size = INSTANCE_CUSTOM.x;
	bit = INSTANCE_CUSTOM;
	vec3 side;
	if (mist) {
		float t = INSTANCE_CUSTOM.z * TAU + INSTANCE_CUSTOM.y * 0.6;
		side = INV_VIEW_MATRIX[0].xyz * cos(t) + INV_VIEW_MATRIX[1].xyz * sin(t);
		way = INV_VIEW_MATRIX[1].xyz * cos(t) - INV_VIEW_MATRIX[0].xyz * sin(t);
		size *= 0.35 + 1.9 * sqrt(INSTANCE_CUSTOM.y);
		at += (side * VERTEX.x + way * VERTEX.y) * size;
	} else {
		side = normalize(cross(way, look));
		at += side * VERTEX.x * size + way * VERTEX.y * size * (3.0 + 5.0 * fract(INSTANCE_CUSTOM.z * 7.0));
	}
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	COLOR = COLOR;
}

void fragment() {
	vec4 s = texture(shape, UV);
	float a = s.a * COLOR.a;
	if (mist) {
		float d = texture(depth, SCREEN_UV).r;
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		a *= clamp((VERTEX.z - behind.z / behind.w) / 0.25, 0.0, 1.0);
		a *= smoothstep(0.0, 0.08, bit.y) * (1.0 - bit.y) * (1.0 - bit.y);
	} else {
		a *= 1.0 - smoothstep(0.7, 1.0, bit.y);
	}
	ALBEDO = COLOR.rgb * light * s.rgb;
	ALPHA = a;
}
