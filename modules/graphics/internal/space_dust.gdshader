shader_type spatial;
// Motes in empty space (space_dust.gd): each card's place is a point in a unit cube, wrapped
// round the camera, so the same few hundred fill the space wherever it goes.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float field = 36.0;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0);
uniform float strength = 0.55;
uniform int rooms = 0;
uniform vec3 room_lo[16];
uniform vec3 room_hi[16];

varying float bright;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	// Very slow drift, each its own way.
	vec3 drift = (vec3(UV2.x, UV2.y, fract(UV2.x * 7.3 + UV2.y)) - 0.5) * 0.06 * TIME;
	vec3 at = cam + (fract(VERTEX + (drift - cam) / field) - 0.5) * field;
	bool inside = false;
	for (int i = 0; i < rooms; i++) {
		if (all(greaterThan(at, room_lo[i])) && all(lessThan(at, room_hi[i]))) {
			inside = true;
		}
	}
	vec3 v = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float away = length(at - cam);
	float size = mix(0.002, 0.008, UV2.x * UV2.x);
	// Never thinner than a pixel or so: smaller ones dim instead of flickering.
	float least = away * 0.8 / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float drawn = max(size, least);
	float share = size / drawn;
	bright = share * share * smoothstep(field * 0.5, field * 0.3, away) * smoothstep(0.25, 0.9, away);
	// Brighter looking towards the sun (they scatter light forward), and each glitters as it turns.
	bright *= 0.4 + 1.8 * pow(max(dot(normalize(at - cam), sun_way), 0.0), 6.0);
	bright *= 0.65 + 0.35 * sin(TIME * (0.5 + UV2.y * 2.0) + UV2.x * 40.0);
	v.xy += UV * drawn;
	VERTEX = v;
	NORMAL = vec3(0.0, 0.0, 1.0);
	POSITION = inside || bright <= 0.0 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(v, 1.0);
}

void fragment() {
	float d = length(UV);
	ALBEDO = sun_colour * bright * strength * smoothstep(1.0, 0.2, d) * 4.0;
}
