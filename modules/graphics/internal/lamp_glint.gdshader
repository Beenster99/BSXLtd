shader_type spatial;
// A bright lamp's glint in the lens (lamp_glint.gd): a halo, a six-pointed star and a wide
// streak on a card that faces the camera at the lamp. Additive, and hidden by whatever stands
// in front of the lamp: the fragment shader looks at the depth at five points round the
// lamp's middle, so it dims as an edge slides over the lamp instead of being cut by it.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(1.0);
uniform float strength = 0.5;
// Half the card's width beside the lamp, metres.
uniform float half_size = 1.0;
// 1: seen only from in front of the lamp (it shines down its -Z). 0: from all round.
uniform float directional = 1.0;
// The card's least half height, as a share of the screen's: far lamps still twinkle.
uniform float least = 0.018;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec3 middle;     // the lamp, clip space over w
varying flat float away;      // its distance along the view, metres
varying flat float facing;

void vertex() {
	vec4 at = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	away = -at.z;
	vec3 out_way = -normalize((VIEW_MATRIX * vec4(MODEL_MATRIX[2].xyz, 0.0)).xyz);
	float ahead = dot(out_way, normalize(-at.xyz));
	facing = mix(1.0, smoothstep(0.05, 0.95, ahead), directional);
	float half_h = max(half_size, least * away / abs(PROJECTION_MATRIX[1][1]));
	// A lamp a hand's breadth away would fill the screen.
	half_h = min(half_h, away * 0.35);
	vec4 mid = PROJECTION_MATRIX * at;
	middle = mid.xyz / max(mid.w, 0.0001);
	vec4 corner = at + vec4(VERTEX.x * half_h * 2.2, VERTEX.y * half_h, 0.0, 0.0);
	POSITION = facing <= 0.001 || away < 0.15 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * corner;
}

float clear_at(vec2 uv, mat4 unproject) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 1.0;
	}
	float d = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	vec4 p = unproject * vec4(uv * 2.0 - 1.0, d, 1.0);
	// The lamp's own lens and housing stand a little in front of it.
	return step(away - 0.9, -p.z / p.w);
}

void fragment() {
	vec2 mid = middle.xy * 0.5 + 0.5;
	vec2 r = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * 0.004;
	float seen = (clear_at(mid, INV_PROJECTION_MATRIX) * 2.0 + clear_at(mid + r, INV_PROJECTION_MATRIX) + clear_at(mid - r, INV_PROJECTION_MATRIX)
			+ clear_at(mid + vec2(r.x, -r.y), INV_PROJECTION_MATRIX) + clear_at(mid + vec2(-r.x, r.y), INV_PROJECTION_MATRIX)) / 6.0;
	if (seen <= 0.0) {
		discard;
	}
	vec2 p = (UV * 2.0 - 1.0) * vec2(2.2, 1.0);
	float d = length(p);
	float a = atan(p.y, p.x);
	float halo = exp(-d * 7.0) * 0.9 + exp(-d * 2.6) * 0.12;
	float star = pow(abs(cos(a * 3.0)), 60.0) * exp(-d * 4.5) * 0.7;
	float streak = exp(-abs(p.y) * 70.0) * exp(-abs(p.x) * 2.4) * 0.55;
	vec2 rim = 1.0 - abs(UV * 2.0 - 1.0);
	float edge = smoothstep(0.0, 0.25, rim.x) * smoothstep(0.0, 0.25, rim.y);
	vec3 c = colour * (halo + star) + mix(colour, vec3(0.45, 0.65, 1.0), 0.55) * streak;
	ALBEDO = c * strength * facing * seen * edge;
}
