#[compute]
#version 450
// The camera behind the picture: see film.gd. Three passes, `job` tells which:
//   0  one single point: how bright is the scene, how much of the sun can be seen
//   1  every point, into a second picture: smears what moved
//   2  every point, back again: adds the flare, opens or closes the eye
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D seen;          // the picture so far
layout(set = 0, binding = 1) uniform sampler2D depths;        // 0 = sky, near things large
layout(set = 0, binding = 2) uniform sampler2D motion;        // to where it was, -1 = nothing written
layout(rgba16f, set = 0, binding = 3) uniform writeonly image2D result;
layout(set = 0, binding = 4, std430) restrict buffer State {
	float light;       // what the eye has opened for, log2
	float usual;       // what it has become used to: that is shown as it is
	float opened;      // times the picture is made brighter
	float sun;         // 0 .. 1, how much of the sun is free
	float begun;
	float spare[3];
} state;

layout(push_constant, std430) uniform Params {
	mat4 before;       // from the camera's space now to the clip space a frame ago
	vec4 lens;         // tan of half the angle x, y; what turns a depth into metres
	vec4 take;         // share of the motion that is smeared; longest smear in points; seconds; job
	vec4 sun;          // where it stands in the picture x, y; strength of the flare; -
	vec4 tint;         // colour of the sun; w = how far the eye may open, 0 = it stays as it is
} p;

float grey(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float far_off(float d) { return p.lens.z / (d + p.lens.w); }

// How far this point has come since the last frame, in shares of the picture.
vec2 moved(vec2 uv) {
	vec2 m = textureLod(motion, uv, 0.0).xy;
	if (m.x > -0.99 || m.y > -0.99) { return m; }
	float z = far_off(textureLod(depths, uv, 0.0).r);
	vec2 q = uv * 2.0 - 1.0;
	vec4 was = p.before * vec4(q.x * p.lens.x * z, -q.y * p.lens.y * z, -z, 1.0);
	if (was.w < 0.01) { return vec2(0.0); }
	vec2 w = was.xy / was.w;
	return vec2(w.x, -w.y) * 0.5 + 0.5 - uv;
}

void measure() {
	float sum = 0.0;
	float weight = 0.0;
	for (int y = 0; y < 14; y++) {
		for (int x = 0; x < 24; x++) {
			vec2 uv = (vec2(x, y) + 0.5) / vec2(24.0, 14.0);
			vec2 off = (uv - vec2(0.5, 0.58)) * vec2(1.3, 1.7);
			float w = exp(-dot(off, off) * 2.6);
			sum += w * clamp(log2(grey(textureLod(seen, uv, 0.0).rgb) + 0.0005), -11.0, 2.0);
			weight += w;
		}
	}
	float now = sum / weight;
	float dt = p.take.z;
	if (state.begun < 0.5) { state.light = now; state.usual = now; state.sun = 0.0; state.begun = 1.0; }
	// quick into the light, slower into the dark
	float rate = now > state.light ? 3.2 : 1.3;
	state.light = mix(state.light, now, 1.0 - exp(-dt * rate));
	state.usual = mix(state.usual, now, 1.0 - exp(-dt / 25.0));
	state.opened = exp2(clamp((state.usual - state.light) * 0.55, -p.tint.w, p.tint.w));
	float open = 0.0;
	if (p.sun.z > 0.0) {
		float aspect = p.lens.x / p.lens.y;
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.4;
			vec2 uv = p.sun.xy + vec2(cos(a), sin(a) * aspect) * 0.006 * sqrt((float(i) + 0.5) / 12.0);
			if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) { open += textureLod(depths, uv, 0.0).r <= 0.0 ? 1.0 / 12.0 : 0.0; }
		}
	}
	state.sun = mix(state.sun, open, 1.0 - exp(-dt * 22.0));
}

float disc(vec2 at, vec2 uv, float r, float soft) { return smoothstep(r, r * (1.0 - soft), length(uv - at)); }

// Light that wanders about between the glasses of a lens.
vec3 flare(vec2 uv) {
	float aspect = p.lens.x / p.lens.y;
	vec2 k = vec2(aspect, 1.0);
	vec2 at = (uv - 0.5) * k;
	vec2 s = (p.sun.xy - 0.5) * k;
	vec2 d = at - s;
	float r = length(d);
	float a = atan(d.y, d.x);
	vec3 c = p.tint.rgb * 0.20 * exp(-r * 4.5);
	float rays = pow(abs(cos(a * 4.0 + 0.4)), 60.0) + 0.5 * pow(abs(cos(a * 4.0 + 1.1)), 90.0);
	c += p.tint.rgb * 1.1 * rays * exp(-r * 11.0);
	c += vec3(0.60, 0.95, 0.55) * 0.075 * disc(-s * 0.35, at, 0.035, 0.35);
	c += vec3(1.00, 0.62, 0.32) * 0.050 * disc(-s * 0.62, at, 0.075, 0.25);
	c += vec3(0.45, 0.65, 1.00) * 0.040 * disc(-s * 1.05, at, 0.13, 0.15);
	c += vec3(0.95, 0.80, 0.60) * 0.080 * disc(s * 0.45, at, 0.018, 0.5);
	return c;
}

void main() {
	if (p.take.w < 0.5) {
		if (gl_GlobalInvocationID.x + gl_GlobalInvocationID.y == 0u) { measure(); }
		return;
	}
	ivec2 size = imageSize(result);
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (at.x >= size.x || at.y >= size.y) { return; }
	vec2 uv = (vec2(at) + 0.5) / vec2(size);
	vec4 c = texelFetch(seen, at, 0);
	if (p.take.w > 1.5) {
		if (p.sun.z > 0.0) { c.rgb += flare(uv) * p.sun.z * state.sun; }
		if (p.tint.w > 0.0) { c.rgb *= state.opened; }
	} else if (p.take.x > 0.0) {
		vec2 m = moved(uv) * p.take.x;
		float far = length(m * vec2(size));
		if (far > 1.0) {
			m *= min(1.0, p.take.y / far);
			// each point begins somewhere else, or the smear falls apart into copies
			float start = fract(52.9829189 * fract(dot(vec2(at), vec2(0.06711056, 0.00583715)))) - 0.5;
			vec3 sum = c.rgb;
			float weight = 1.0;
			for (int i = -3; i <= 3; i++) {
				float t = (float(i) + start) / 7.0;
				vec2 to = uv + m * t;
				if (to.x < 0.0 || to.y < 0.0 || to.x > 1.0 || to.y > 1.0) { continue; }
				// what stands still in the picture, such as the buggy, does not run into the ground
				float w = smoothstep(0.25, 0.7, length(moved(to)) * p.take.x / max(length(m), 0.00001));
				sum += textureLod(seen, to, 0.0).rgb * w;
				weight += w;
			}
			c.rgb = sum / weight;
		}
	}
	imageStore(result, at, c);
}
