shader_type spatial;
// The station's glazing: nearly clear looking straight through, and more of a mirror the
// flatter you look along it (Fresnel), so a window carries the room's lamps and the stars
// across it. A trace of smear in the shine keeps it from reading as empty air.
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.5, 0.68, 0.78);
// Cover seen face on, and seen edge on.
uniform float clear_alpha : hint_range(0.0, 1.0) = 0.045;
uniform float edge_alpha : hint_range(0.0, 1.0) = 0.62;
uniform float smear : hint_range(0.0, 1.0) = 0.35;

varying vec3 at;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = 0.03 + 0.97 * pow(1.0 - facing, 4.0);
	float n = noise(at * vec3(1.3, 0.5, 1.3)) * 0.6 + noise(at * vec3(5.0, 1.6, 5.0)) * 0.4;
	float smudge = smoothstep(0.5, 0.85, n) * smear;
	ALBEDO = tint * (0.12 + 0.2 * smudge);
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ROUGHNESS = 0.02 + 0.16 * smudge;
	ALPHA = clamp(mix(clear_alpha, edge_alpha, fresnel) + smudge * 0.02, 0.0, 1.0);
}
