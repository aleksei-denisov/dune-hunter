shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
// Rain, or sand on the wind. The drops fill a box around the camera and are repeated without
// end; where each of them is follows from the time alone, so nothing has to be simulated.
//   VERTEX  place in the box, 0 .. 1      UV  corner      COLOR  dice
uniform vec3 box = vec3(22.0, 13.0, 22.0);
uniform vec3 eye;                // the camera
uniform vec3 went;               // m, how far the drops have moved, less what the world was moved
uniform vec3 speed;              // m/s, as seen from the camera
uniform float share = 1.0;       // how many of them
uniform vec3 color = vec3(0.7);
uniform float thick = 0.0022;    // m
uniform float strength = 0.30;
uniform vec3 lamp;               // where the headlights are, which way they shine, how bright
uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
uniform float lamp_light = 0.0;
varying float seen;
varying vec3 shine;

void vertex() {
	vec3 at = mod(VERTEX * box + went * (0.9 + 0.2 * COLOR.r) - eye, box) - box * 0.5 + eye;
	vec3 to_eye = eye - at;
	float d = length(to_eye);
	vec3 streak = speed * (0.009 + 0.006 * COLOR.g);
	vec3 side = normalize(cross(streak + vec3(0.0001, 0.0, 0.0002), to_eye));
	float wide = max(thick, d * 0.0010);
	seen = strength * thick / wide * smoothstep(0.35, 1.6, d) * (1.0 - smoothstep(0.35, 0.5, d / box.x)) * step(COLOR.b, share);
	VERTEX = at + streak * (UV.y - 0.5) + side * wide * (UV.x * 2.0 - 1.0);
	vec3 from = at - lamp;
	float away = length(from);
	shine = vec3(1.0, 0.93, 0.80) * lamp_light * smoothstep(0.86, 0.985, dot(from / max(away, 0.1), ahead)) / (1.0 + away * away * 0.03);
	if (seen < 0.002) { VERTEX = vec3(0.0, -1.0e5, 0.0); }
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = color + shine;
	ALPHA = clamp(seen * (1.0 + 2.0 * length(shine)), 0.0, 1.0) * across * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
	FOG = vec4(0.0);
}
