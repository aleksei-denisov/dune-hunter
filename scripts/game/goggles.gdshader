shader_type canvas_item;
// What the driver sees of the goggles: the soft edge of the frame, a faint reflection
// along it, and the dust that settles on the lens until the glove wipes it off.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float dust = 0.0;
uniform float clods = 0.0;           // dirt thrown at the lens in lumps
uniform float corners = 0.0;         // left in the corners after wiping
uniform float smear = 0.0;           // streaks of the glove, they fade
uniform vec2 slip = vec2(0.0);       // the goggles move on the face
uniform float wiped = 2.0;           // the glove has cleaned the lens from the right edge to here
uniform vec3 dust_color = vec3(0.6, 0.45, 0.3);
uniform vec2 sun = vec2(0.5, 0.2);   // on the screen
uniform float glare = 0.0;           // 1 = looking into the sun
uniform float aspect = 1.78;

void fragment() {
	vec2 at = UV - slip * 0.5;            // everything on the lens moves with it
	vec2 p = at * 2.0 - 1.0;
	// the opening: wide, flat sides, a dip for the nose
	float nose = 0.11 * exp(-pow(p.x / 0.20, 2.0)) * step(0.0, p.y);
	float d = pow(pow(abs(p.x) / 1.045, 5.0) + pow(abs(p.y + nose) / 1.09, 5.0), 0.2);
	float frame = smoothstep(0.955, 1.045, d);
	float sheen = smoothstep(0.90, 0.96, d) * (1.0 - smoothstep(0.96, 1.0, d));

	vec2 q = vec2(at.x * aspect, at.y);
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
	// lumps: torn edges, thick in the middle, a few drops beside them
	float lumps = 0.0;
	vec2 torn = vec2(n1, texture(grain, q * 2.1 + 0.71).r) - 0.5;
	for (int i = 0; i < 3; i++) {
		float size = float[](3.1, 5.7, 12.0)[i];
		float turn = 0.9 + float(i) * 1.1;
		vec2 g = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q * size + 3.7;
		vec2 cell = floor(g);
		vec3 h = fract(sin(vec3(dot(cell, vec2(157.3, 113.5)), dot(cell, vec2(71.9, 247.1)), dot(cell, vec2(311.3, 191.7))) + float(i) * 1.7) * 43758.5453);
		float there = smoothstep(1.0 - clods * float[](0.42, 0.50, 0.55)[i], 1.04 - clods * float[](0.42, 0.50, 0.55)[i], h.z);
		float r = 0.10 + 0.14 * fract(h.x * 57.3);
		float away = length(fract(g) - 0.30 - 0.40 * h.xy + torn * 0.42);
		lumps = max(lumps, there * smoothstep(r, r * 0.45, away) * (0.55 + 0.45 * n0) * float[](0.62, 0.75, 0.85)[i]);
	}
	float streaks = smoothstep(0.42, 0.75, texture(grain, vec2(q.x * 0.22 + 0.1 * q.y, q.y * 5.0 - q.x * 0.9 + 0.5 * q.x * q.x)).r);
	float left_over = smear;
	if (wiped < 1.5) {
		// four fingers side by side: their tips are not in line, between them a little stays
		float tips = 0.020 * cos((UV.y - 0.42) * 7.0) + 0.006 * abs(sin(UV.y * 12.5)) + 0.012 * (n1 - 0.5);
		float done = smoothstep(wiped + tips - 0.008, wiped + tips + 0.012, UV.x);
		float reached = 1.0 - 0.85 * smoothstep(0.80, 0.98, abs(p.y));
		left_over = mix(smear, max(dust, clods), done);
		film *= 1.0 - done * 0.9 * reached;
		specks *= 1.0 - done * 0.95 * reached;
		lumps *= 1.0 - done * 0.95 * reached;
	}
	film += corners * smoothstep(0.62, 1.0, d) * (0.25 + 0.55 * n1);
	film += left_over * streaks * 0.10;
	specks = max(specks, lumps * 1.75);
	// dust between the eye and the sun lights up
	float near_sun = glare * exp(-3.0 * length((UV - sun) * vec2(aspect, 1.0)));
	float cover = clamp(film * (1.0 + 1.3 * near_sun) + specks * 0.42, 0.0, 0.88);
	vec3 lit = dust_color * (0.80 + 1.1 * near_sun) * (1.0 - 0.35 * lumps);
	vec3 rim = vec3(0.010, 0.010, 0.012) + vec3(0.05, 0.03, 0.012) * sheen;
	float a = max(cover, sheen * 0.16);
	vec3 c = mix(rim, lit, cover / max(a, 0.001));
	COLOR = vec4(mix(c, rim, frame), mix(a, 0.985, frame));
}
