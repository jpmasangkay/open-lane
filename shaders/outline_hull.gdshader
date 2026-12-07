shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Screen-consistent ~2px near-black inverted-hull outline for 960x540 SubViewport.
// Extrudes VERTEX directly in local space using smooth corner normals packed into
// (UV.x, UV.y, UV2.x) by MeshBuilder, letting Godot handle native projection and depth
// (100% safe under GL Compatibility & Reversed-Z — never covers front faces).

uniform vec4 outline_color : source_color = vec4(0.045, 0.045, 0.06, 1.0);
uniform float outline_width_px : hint_range(0.5, 4.0) = 2.0;
uniform vec2 viewport_resolution = vec2(960.0, 540.0);
uniform float max_world_extrusion : hint_range(0.005, 0.08) = 0.028;

void vertex() {
	vec3 packed_normal = vec3(UV.x, UV.y, UV2.x);
	float packed_len = length(packed_normal);
	vec3 extrude_normal = packed_len > 0.1 ? (packed_normal / packed_len) : NORMAL;

	// Compute world-space size of 1 screen pixel at this vertex's view depth
	float view_z = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.5);
	float proj_y = max(abs(PROJECTION_MATRIX[1][1]), 0.1);
	float world_per_px = (2.0 * view_z) / (proj_y * max(viewport_resolution.y, 1.0));
	float extrude_dist = clamp(world_per_px * outline_width_px, 0.004, max_world_extrusion);

	VERTEX += extrude_normal * extrude_dist;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
