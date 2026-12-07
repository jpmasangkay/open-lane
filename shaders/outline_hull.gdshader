shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Screen-consistent ~2px near-black inverted-hull outline for 960x540 SubViewport.
// - Static venue props (use_vertex_normal = 0.0): reads smooth corner normals packed into
//   (UV.x, UV.y, UV2.x) by MeshBuilder.
// - GPU-skinned character rigs (use_vertex_normal = 1.0): reads smooth corner normals directly
//   from NORMAL, which Godot's skinning stage rotates cleanly with animated limbs!

uniform vec4 outline_color : source_color = vec4(0.045, 0.045, 0.06, 1.0);
uniform float outline_width_px : hint_range(0.5, 4.0) = 2.0;
uniform vec2 viewport_resolution = vec2(960.0, 540.0);
uniform float max_world_extrusion : hint_range(0.005, 0.08) = 0.028;
uniform float use_vertex_normal : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	vec3 extrude_normal = NORMAL;
	if (use_vertex_normal < 0.5) {
		vec3 packed_normal = vec3(UV.x, UV.y, UV2.x);
		float packed_len = length(packed_normal);
		extrude_normal = packed_len > 0.1 ? (packed_normal / packed_len) : NORMAL;
	} else {
		float n_len = length(NORMAL);
		extrude_normal = n_len > 0.001 ? (NORMAL / n_len) : vec3(0.0, 1.0, 0.0);
	}

	// Compute world-space size of 1 screen pixel at this vertex's view depth
	float view_z = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.5);
	float proj_y = max(abs(PROJECTION_MATRIX[1][1]), 0.1);
	float world_per_px = (2.0 * view_z) / (proj_y * max(viewport_resolution.y, 1.0));
	// When using skinned vertex normals, UV.x = 1.0 suppresses outline on tiny facial/jersey surface details
	float outline_mask = use_vertex_normal > 0.5 ? (1.0 - clamp(UV.x, 0.0, 1.0)) : 1.0;
	float extrude_dist = clamp(world_per_px * outline_width_px, 0.004, max_world_extrusion) * outline_mask;

	VERTEX += extrude_normal * extrude_dist;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
