shader_type spatial;
// An engine's plume in vacuum (group "gfx_plume", plume_look.gd): a white-hot throat, bright
// shock diamonds along the core, and a wide blue sheath that flickers and thins away.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 hot : source_color = vec3(0.85, 0.94, 1.0);
uniform vec3 cool : source_color = vec3(0.22, 0.45, 1.0);
uniform float energy = 1.6;
// The cone's length (m, unscaled), and 1 where its nozzle is the mesh's lower end.
uniform float length = 4.0;
uniform float nozzle_low = 0.0;

varying float along;    // 0 at the nozzle .. 1 at the tip
varying float round_at;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float up = clamp(VERTEX.y / length + 0.5, 0.0, 1.0);
	along = mix(1.0 - up, up, nozzle_low);
	round_at = atan(VERTEX.x, VERTEX.z);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float t = TIME;
	float streaks = noise(vec2(sin(round_at) * 3.0 + 7.0, along * 5.0 - t * 14.0)) * 0.6
			+ noise(vec2(cos(round_at) * 6.0, along * 11.0 - t * 26.0)) * 0.4;
	float fall = pow(1.0 - along, 1.7);
	float core = pow(facing, 3.0);
	float shocks = pow(0.5 + 0.5 * cos(along * 34.0), 5.0) * exp(-along * 3.2) * core;
	float flicker = 0.92 + 0.08 * sin(t * 53.0) * sin(t * 31.0);
	vec3 c = cool * (0.35 + 0.65 * streaks) * fall * smoothstep(0.0, 0.6, facing);
	c += hot * core * exp(-along * 5.5) * 1.5;
	c += mix(hot, cool, 0.3) * shocks * 1.3;
	ALBEDO = c * energy * flicker;
}
