shader_type canvas_item;
// What the driver sees of the goggles: the soft edge of the frame, a faint reflection
// along it, and the dust that settles on the lens until the glove wipes it off.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float dust = 0.0;
uniform float wiped = -1.0;          // the glove has cleaned the lens up to here, left to right
uniform vec3 dust_color = vec3(0.6, 0.45, 0.3);
uniform vec2 sun = vec2(0.5, 0.2);   // on the screen
uniform float glare = 0.0;           // 1 = looking into the sun
uniform float aspect = 1.78;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// the opening: wide, flat sides, a dip for the nose
	float nose = 0.11 * exp(-pow(p.x / 0.20, 2.0)) * step(0.0, p.y);
	float d = pow(pow(abs(p.x) / 1.045, 5.0) + pow(abs(p.y + nose) / 1.09, 5.0), 0.2);
	float frame = smoothstep(0.955, 1.045, d);
	float sheen = smoothstep(0.90, 0.96, d) * (1.0 - smoothstep(0.96, 1.0, d));

	vec2 q = vec2(UV.x * aspect, UV.y);
	float n0 = texture(grain, q * 0.55).r;
	float n1 = texture(grain, q * 2.3 + 0.37).r;
	float edge = smoothstep(0.35, 1.0, d);
	float film = dust * (0.10 + 0.32 * edge) * (0.35 + 0.8 * n0 + 0.5 * n1);
	// grains of different size, soft because they sit right in front of the eye
	float specks = 0.0;
	for (int i = 0; i < 3; i++) {
		float size = float[](16.0, 34.0, 70.0)[i];
		float turn = 0.5 + float(i) * 0.7;
		vec2 g = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q * size;
		vec2 cell = floor(g);
		vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9))) + float(i)) * 43758.5453);
		float there = step(1.0 - dust * float[](0.16, 0.26, 0.40)[i] * (0.4 + 1.2 * n1), h.z);
		float r = 0.05 + 0.20 * pow(fract(h.z * 91.7), 2.0);
		specks = max(specks, there * smoothstep(r, r * 0.25, length(fract(g) - 0.22 - 0.56 * h.xy)) * float[](0.55, 0.75, 0.9)[i]);
	}
	float smear = 0.0;
	if (wiped >= 0.0) {
		float done = smoothstep(wiped + 0.04, wiped - 0.04, UV.x + 0.10 * (UV.y - 0.5));
		smear = done * dust * 0.06 * smoothstep(0.4, 0.7, texture(grain, vec2(q.x * 0.3 + q.y * 0.2, q.y * 7.0)).r);
		film *= 1.0 - done * 0.9;
		specks *= 1.0 - done * 0.95;
	}
	// dust between the eye and the sun lights up
	float near_sun = glare * exp(-3.0 * length((UV - sun) * vec2(aspect, 1.0)));
	float cover = clamp(film * (1.0 + 1.3 * near_sun) + specks * 0.42 + smear, 0.0, 0.80);
	vec3 lit = dust_color * (0.80 + 1.1 * near_sun);
	vec3 rim = vec3(0.010, 0.010, 0.012) + vec3(0.05, 0.03, 0.012) * sheen;
	float a = max(cover, sheen * 0.16);
	vec3 c = mix(rim, lit, cover / max(a, 0.001));
	COLOR = vec4(mix(c, rim, frame), mix(a, 0.985, frame));
}
