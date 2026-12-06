shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Facade detail without geometry.
//
// Every building in a district shares one MultiMesh and one material, so the window grid cannot
// come from a per-instance texture or a per-instance UV: both would break the batching that keeps
// a street inside the mobile draw-call budget (research/R02_ENGINE.md section 5).
//
// It is derived from WORLD position instead. Buildings are axis-aligned boxes on a real metre
// grid, so a 3.2 m floor and a 2.6 m window bay land in the same place on every wall, and the
// pattern is continuous where two buildings meet. Window rows read correctly because they are
// referenced to world height, not to the height of each box.

uniform vec4 wall_color : source_color = vec4(0.42, 0.22, 0.16, 1.0);
uniform vec4 wall_color_b : source_color = vec4(0.34, 0.30, 0.27, 1.0);
uniform vec4 glass_color : source_color = vec4(0.06, 0.08, 0.10, 1.0);
uniform vec4 frame_color : source_color = vec4(0.62, 0.60, 0.56, 1.0);
uniform float floor_height = 3.2;
uniform float bay_width = 2.6;
uniform float window_w = 0.42;   // fraction of the bay that is glass
uniform float window_h = 0.52;   // fraction of the floor that is glass
uniform float grain = 0.12;
uniform float wetness = 0.0;
uniform float lit_ratio = 0.0;   // share of windows that glow
uniform vec4 lit_color : source_color = vec4(1.0, 0.72, 0.38, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Roofs and floors: plain surface, slightly different tone so silhouettes read.
	if (abs(n.y) > 0.55) {
		float g = hash21(floor(wp.xz * 0.7));
		ALBEDO = wall_color.rgb * (0.62 + g * 0.12);
		ROUGHNESS = 0.94;
		METALLIC = 0.0;
	} else {
		// Horizontal coordinate that runs along this wall.
		float u = abs(n.x) > abs(n.z) ? wp.z : wp.x;
		float vert = wp.y;

		// One cell per window, with a solid band between floors.
		vec2 cell = vec2(u / bay_width, vert / floor_height);
		vec2 f = fract(cell);
		vec2 id = floor(cell);

		// Building identity for tone variation: the fixed axis, quantised. Constant across one
		// facade so a wall does not come out patchy.
		float across = abs(n.x) > abs(n.z) ? floor(wp.x * 0.05) : floor(wp.z * 0.05);

		// Window opening.
		float wx = step(0.5 - window_w * 0.5, f.x) * step(f.x, 0.5 + window_w * 0.5);
		float wy = step(0.5 - window_h * 0.5, f.y) * step(f.y, 0.5 + window_h * 0.5);
		float win = wx * wy;

		// Frame: a thin border just outside the opening.
		float fx = step(0.5 - window_w * 0.5 - 0.03, f.x) * step(f.x, 0.5 + window_w * 0.5 + 0.03);
		float fy = step(0.5 - window_h * 0.5 - 0.03, f.y) * step(f.y, 0.5 + window_h * 0.5 + 0.03);
		float frame = max(fx * fy - win, 0.0);

		// Streak and speckle grain so a flat wall does not read as plastic.
		float g = hash21(vec2(across, floor(vert * 0.11)));
		float streak = hash21(vec2(floor(u * 0.6), 0.0)) * 0.5 + 0.5;

		vec3 wall = mix(wall_color.rgb, wall_color_b.rgb, g * 0.5 + streak * 0.3);
		wall *= 1.0 - grain * 0.5 + g * grain;

		vec3 col = mix(wall, frame_color.rgb, frame * 0.55);
		col = mix(col, glass_color.rgb, win);

		// Lit windows: keyed on the integer cell only, so a window is wholly lit or wholly dark.
		float lit = 0.0;
		float warmth = hash21(id * vec2(2.13, 0.77) + vec2(9.1, 3.3));
		vec3 room = mix(lit_color.rgb, vec3(0.72, 0.84, 1.0), step(0.82, warmth));
		room = mix(room, vec3(1.0, 0.42, 0.22), step(warmth, 0.12));
		room *= 0.55 + 0.45 * hash21(id * vec2(0.31, 1.91) + vec2(4.0, 8.0));
		// A lit room seen from outside is a small bright patch inside a dark frame, not a panel
		// of pure white. Strength stays modest: an emissive value high enough to bloom blows the
		// window out to paper white under the night exposure.
		vec3 glow = room * 0.55;
		if (lit_ratio > 0.0 && win > 0.5) {
			float l = hash21(id * vec2(1.37, 2.71) + vec2(0.5, 0.5));
			lit = step(l, lit_ratio);
			// Not every lit room is the same light: generators, bulbs, televisions and the odd
			// cold fluorescent. A single tone across a whole street reads as a texture, not as
			// people.
			col = mix(col, room, lit * 0.92);
		}

		ALBEDO = col;
		// Glass is smooth and reflective; wall is matte.
		ROUGHNESS = mix(0.92 - wetness * 0.35, 0.18, win);
		METALLIC = win * 0.35;
		SPECULAR = 0.42;
		EMISSION = glow * lit;
	}
}
