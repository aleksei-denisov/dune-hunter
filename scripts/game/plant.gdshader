shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Grass and bushes. They sway in the wind, lie down where wheels have been and
// give way under the buggy.
//   COLOR   r = shade, g = height 0 .. 1, b = 0 grass, 0.5 leaf, 1 twig
//   UV      half the blade's width as a vector, UV2 = foot of the blade in the clump
//   INSTANCE_CUSTOM   x, z = chance, y = green

uniform sampler2D trample : repeat_enable, filter_linear;
uniform vec2 origin;              // world position of the local origin, in the 64 m the picture spans
uniform mat4 to_car;              // world to the buggy, y = 0 at its belly
uniform vec2 heading;             // the way it moves
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying vec4 chance;
varying float tall;
varying float pressed;

void vertex() {
	chance = INSTANCE_CUSTOM;
	tall = COLOR.g;
	vec3 foot = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	float h = max(VERTEX.y - foot.y, 0.0);
	float dist = distance(foot, CAMERA_POSITION_WORLD);
	// never thinner than a pixel, or the blades break up into dots
	if (!IN_SHADOW_PASS && COLOR.b < 0.25) {
		float need = dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) * 1.2;
		float has = length(UV);
		if (has > 0.0001) { VERTEX.xz += (MODEL_MATRIX * vec4(UV.x, 0.0, UV.y, 0.0)).xz / has * max(need - has, 0.0) * (1.0 - tall * 0.6); }
	}
	vec2 lie = vec2(0.0);
	if (dist < 34.0) {
		lie = (textureLod(trample, (foot.xz + origin) / 64.0, 0.0).rg - 0.5) * 2.02;
		lie *= 1.0 - smoothstep(26.0, 33.0, dist);
		vec3 c = (to_car * vec4(foot, 1.0)).xyz;
		float under = (1.0 - smoothstep(0.42, 0.62, abs(c.x))) * smoothstep(-2.25, -1.9, c.z) * (1.0 - smoothstep(1.7, 2.0, c.z)) * (1.0 - smoothstep(0.1, 0.6, c.y));
		float deep = clamp(1.0 - (-c.y) / max(h + 0.05, 0.05) , 0.0, 1.0);
		if (under * deep > length(lie)) { lie = heading * under * deep; }
	}
	float much = clamp(length(lie), 0.0, 1.0);
	pressed = much;
	// every blade falls a little its own way
	float own = fract(sin(dot(UV2, vec2(127.1, 311.7)) + chance.x * 40.0) * 43758.5);
	if (much > 0.03) {
		vec2 dir = lie / length(lie);
		float turn = (own - 0.5) * 1.3;
		dir = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * dir;
		float a = much * mix(1.25, 1.52, own);
		VERTEX.y = foot.y + h * cos(a) + (0.05 + 0.05 * own) * much;
		VERTEX.xz = mix(VERTEX.xz, foot.xz + (VERTEX.xz - foot.xz) * 0.6 + dir * h * sin(a), smoothstep(0.03, 0.2, much));
	}
	float gust = sin(TIME * 1.3 + (foot.x + foot.z * 0.6) * 0.22) * 0.5 + 0.5;
	float sway = sin(TIME * (2.6 + own) + foot.x * 1.7 + own * 6.0) * 0.35 + gust;
	VERTEX.xz += vec2(0.92, 0.38) * sway * h * h * 0.16 * (1.0 - much) * (COLOR.b > 0.25 ? 0.25 : 1.0);
}

void fragment() {
	vec3 dry = mix(vec3(0.36, 0.265, 0.12), vec3(0.52, 0.40, 0.20), COLOR.r);
	vec3 green = mix(vec3(0.13, 0.135, 0.045), vec3(0.24, 0.225, 0.08), COLOR.r);
	vec3 c = mix(dry, green, clamp(pow(chance.x, 1.4) * (0.2 + 0.8 * chance.y) + (1.0 - tall) * 0.25, 0.0, 1.0));
	c *= mix(0.45, 1.08, smoothstep(0.0, 0.7, tall));
	if (COLOR.b > 0.25) {
		c = mix(vec3(0.12, 0.115, 0.055), vec3(0.25, 0.225, 0.115), COLOR.r) * mix(0.55, 1.1, tall);
		if (COLOR.b > 0.75) { c = vec3(0.14, 0.10, 0.07); }
	}
	// pressed into the dust
	c = mix(c, vec3(0.34, 0.25, 0.155) * mix(0.8, 1.1, COLOR.r), pressed * 0.45);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.7 * (1.0 - 0.6 * pressed);
	AO = mix(0.5, 1.0, max(tall, pressed * 0.8));
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
