shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// One piece of a wheel track: pressed in the middle, soil pushed up along both sides, the
// print of the tread across. Shadows of the ground still fall on it.
//   COLOR   colour, a = how deep (rubber on hard ground is black and flat)

global uniform float wetness;
varying vec3 side;
varying vec3 fore;
varying vec3 up_n;
varying float metres;
varying vec2 spot;
uniform vec2 middle = vec2(1e7);     // around the buggy the ground shows the tracks itself, see prints.gd

void vertex() {
	side = normalize(MODEL_MATRIX[0].xyz);
	up_n = normalize(MODEL_MATRIX[1].xyz);
	fore = normalize(MODEL_MATRIX[2].xyz);
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	metres = length(MODEL_MATRIX[2].xyz);
}

float bump(float x, float at, float wide) { float d = (x - at) / wide; return max(1.0 - d * d, 0.0); }

void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float a = abs(u);
	float rubber = 1.0 - step(0.05, COLOR.r + COLOR.g);
	float bed = 1.0 - smoothstep(0.55, 0.72, a);
	float along = UV.y * floor(metres / 0.11 + 0.5);           // whole lugs per piece
	float lug = abs(fract(along + a * 0.6) - 0.5) * 2.0;
	float far = smoothstep(6.0, 22.0, length(VERTEX));
	float tilt = (-0.75 * bump(a, 0.66, 0.16) + 0.45 * bump(a, 0.90, 0.12)) * sign(u);
	float step_ = (smoothstep(0.35, 0.5, lug) - smoothstep(0.6, 0.75, lug)) * bed * (1.0 - far);
	vec3 n = normalize(up_n + side * tilt + fore * step_ * 0.35 * sign(fract(along + a * 0.6) - 0.5));
	ALBEDO = COLOR.rgb * (rubber > 0.5 ? 1.0 : mix(1.25, 0.78 + 0.22 * lug, bed));
	ALBEDO *= 1.0 - 0.5 * wetness;
	ALPHA = COLOR.a * mix(1.0 - smoothstep(0.80, 1.0, a), 1.0 - smoothstep(0.6, 0.75, a), rubber);
	vec2 off = abs(spot - middle);
	ALPHA *= smoothstep(56.0, 62.0, max(off.x, off.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
