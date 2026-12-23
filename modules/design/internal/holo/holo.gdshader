shader_type spatial;
// The design room's hologram look: see-through, glowing at its edges, faint scan lines,
// nothing above the cutting plane. Light-blue on purpose so it never reads as a real ship.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.45, 0.85, 1.0, 0.2);
uniform float rim = 1.0;
// World height above which nothing is drawn (the cutting plane).
uniform float cut_y = 100.0;
// A section line thrown from a wall drawing (plan 3.3): a vertical cutting plane, world space,
// xyz its normal and w its offset; everything on its +normal side is cut away. w = 1e6: none.
uniform vec4 section_plane = vec4(0.0, 0.0, 1.0, 1000000.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (world_pos.y > cut_y) {
		discard;
	}
	float to_section = section_plane.w - dot(section_plane.xyz, world_pos);
	if (to_section < 0.0) {
		discard;
	}
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = (pow(1.0 - facing, 2.0) + pow(1.0 - facing, 6.0) * 0.8) * rim;
	// Scan lines, faded out where they are finer than the pixels (they shimmered from afar).
	float line = world_pos.y * 220.0;
	float scan = 0.85 + 0.15 * sin(line - TIME * 3.0) * (1.0 - smoothstep(1.0, 2.8, fwidth(line)));
	// A slow refresh sweeping up through the projection, and the faintest unsteadiness.
	float sweep = fract(world_pos.y * 0.35 - TIME * 0.16);
	scan += 0.5 * smoothstep(0.94, 1.0, sweep) * (1.0 - smoothstep(0.995, 1.0, sweep));
	scan *= 0.975 + 0.025 * sin(TIME * 37.0) * sin(TIME * 11.3);
	float near_cut = smoothstep(0.03, 0.0, cut_y - world_pos.y) * step(cut_y, 99.0);
	float near_section = smoothstep(0.03, 0.0, to_section) * step(to_section, 999999.0);
	vec3 c = tint.rgb * (tint.a + edge * 0.6) * scan + vec3(1.0, 0.7, 0.4) * near_cut
			+ vec3(1.0, 0.45, 0.85) * near_section;
	ALBEDO = c;
	ALPHA = clamp(tint.a + edge * 0.5 + near_cut + near_section, 0.0, 1.0);
}
