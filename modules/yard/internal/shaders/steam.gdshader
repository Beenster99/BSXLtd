shader_type spatial;
// Steam and hanging dust (lived_in.gd): a soft puff facing the camera, broken up by drifting
// noise, taking the room's light rather than glowing by itself, and thinning out where it meets
// a surface or the eye.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(0.82, 0.86, 0.9);
uniform float wispy : hint_range(0.0, 1.0) = 0.7;
uniform float soft = 0.12;

varying float turn;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	turn = fract(float(INSTANCE_ID) * 0.618) * 6.2832;
	vec3 at = MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, vec4(at, 1.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = clamp(1.0 - r, 0.0, 1.0);
	a *= a;
	vec2 w = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q * 2.2 + turn * 7.0;
	w.y += TIME * 0.35;
	float n = noise(w) * 0.6 + noise(w * 2.3 + 4.0) * 0.4;
	a *= mix(1.0, smoothstep(0.25, 0.8, n) * 1.6, wispy);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	a *= clamp(gap / soft, 0.0, 1.0) * smoothstep(0.15, 0.6, -VERTEX.z);
	ALBEDO = tint * COLOR.rgb;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
