shader_type spatial;
// A lamp's beam as a soft cone of lit dust (G3), for spot lights. Additive and unshaded:
// brightest along its axis near the lamp, fading toward its rim, its far end, where it
// meets a surface and when the camera is inside it. The real volumetric fog draws beams
// too on the better presets, so the bus turns this down there (strength).
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 colour : source_color = vec3(1.0);
// Overall brightness: the light's energy times the bus's beam factor.
uniform float strength = 0.2;
// The cone's length, metres (its tip is at the lamp).
uniform float length = 10.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying float along;   // 0 at the lamp .. 1 at the far end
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
	along = clamp(0.5 - VERTEX.y / length, 0.0, 1.0);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Toward the rim the cone is seen edge on: fade it there, so it reads as a volume.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(facing, 1.6);
	float fall = (1.0 - along) * (1.0 - along) * smoothstep(0.0, 0.06, along);
	// Soft where it passes into a wall or the floor.
	float scene = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	scene = scene * 2.0 - 1.0;
#endif
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float behind = -world.z / world.w - (-VERTEX.z);
	float soft = smoothstep(0.0, 0.8, behind);
	// Gone when the camera stands in it (it would wash the view out).
	float near = smoothstep(0.6, 3.0, -VERTEX.z);
	// The dust hangs unevenly and drifts slowly through the light.
	float dust = noise(at * 0.45 + vec3(TIME * 0.05, TIME * 0.02, 0.0)) * 0.65 + noise(at * 1.7 - vec3(0.0, TIME * 0.06, TIME * 0.03)) * 0.35;
	ALBEDO = colour * strength * rim * fall * soft * near * (0.55 + 0.9 * dust);
}
