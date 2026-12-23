shader_type canvas_item;
// The camera's lens (lens_pass.gd), over the finished 3D view.
render_mode unshaded, blend_disabled;

uniform sampler2D view : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 1.0;
uniform float vignette = 0.3;
uniform float fringe = 0.0016;
uniform float grain = 0.022;
uniform vec2 sun_at = vec2(0.5);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_seen = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// A ghost: a soft disc with a brighter rim, `t` along the line from the sun through the middle.
vec3 ghost(vec2 uv, vec2 way, float t, float size, float aspect, vec3 tint) {
	vec2 at = vec2(0.5) + way * t;
	float d = length((uv - at) * vec2(aspect, 1.0)) / size;
	float disc = smoothstep(1.0, 0.82, d) * (0.35 + 0.65 * smoothstep(0.3, 1.0, d));
	return tint * disc;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from = uv - 0.5;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r2 = dot(from, from) * 2.0;    // 0 in the middle, 1 in the corners
	vec2 push = from * r2 * fringe * amount;
	vec3 c;
	c.r = textureLod(view, uv + push, 0.0).r;
	c.g = textureLod(view, uv, 0.0).g;
	c.b = textureLod(view, uv - push, 0.0).b;
	c *= 1.0 - vignette * min(amount, 1.5) * smoothstep(0.25, 1.15, r2);
	if (sun_seen > 0.0) {
		vec2 way = vec2(0.5) - sun_at;           // from the sun through the middle
		// Strongest with the sun in frame, away from the very middle.
		float edge = 1.0 - smoothstep(0.45, 0.65, max(abs(sun_at.x - 0.5), abs(sun_at.y - 0.5)));
		float k = sun_seen * edge * amount;
		vec2 off = (uv - sun_at) * vec2(aspect, 1.0);
		vec3 f = vec3(0.0);
		f += ghost(uv, way, 0.35, 0.035, aspect, vec3(0.25, 0.55, 1.0)) * 0.05;
		f += ghost(uv, way, 0.62, 0.075, aspect, vec3(0.35, 1.0, 0.7)) * 0.022;
		f += ghost(uv, way, 1.0, 0.05, aspect, vec3(1.0, 0.6, 0.25)) * 0.045;
		f += ghost(uv, way, 1.45, 0.14, aspect, vec3(0.5, 0.45, 1.0)) * 0.022;
		f += vec3(0.4, 0.6, 1.0) * exp(-abs(off.y) * 190.0) * exp(-abs(off.x) * 2.2) * 0.3;
		f += sun_colour * exp(-length(off) * 3.2) * 0.13;
		c = 1.0 - (1.0 - clamp(c, 0.0, 1.0)) * (1.0 - clamp(f * k, 0.0, 1.0));
	}
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float n = hash(FRAGCOORD.xy + fract(TIME * 7.13) * 611.0) - 0.5;
	c += n * grain * amount * (1.0 - smoothstep(0.0, 0.75, lum)) * (0.35 + lum * 2.0);
	COLOR = vec4(c, 1.0);
}
