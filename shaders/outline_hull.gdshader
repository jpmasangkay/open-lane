shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Screen-consistent ~2px near-black inverted-hull outline for 960x540 SubViewport.
// Uses smooth averaged corner normals packed into (UV.x, UV.y, UV2.x) by MeshBuilder
// so flat-shaded low-poly boxes extrude cleanly without split corner seams.

uniform vec4 outline_color : source_color = vec4(0.045, 0.045, 0.06, 1.0);
uniform float outline_width_px : hint_range(0.5, 4.0) = 2.0;
uniform vec2 viewport_resolution = vec2(960.0, 540.0);
uniform float max_distance_scale : hint_range(2.0, 30.0) = 14.0;
uniform float depth_bias : hint_range(0.0, 0.01) = 0.0006;

void vertex() {
	vec3 packed_normal = vec3(UV.x, UV.y, UV2.x);
	float packed_len = length(packed_normal);
	vec3 extrude_normal = packed_len > 0.1 ? (packed_normal / packed_len) : NORMAL;

	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_normal = normalize((MODELVIEW_MATRIX * vec4(extrude_normal, 0.0)).xyz);
	vec4 clip_normal = PROJECTION_MATRIX * vec4(view_normal, 0.0);

	vec2 ndc_dir = clip_normal.xy;
	float dir_len = length(ndc_dir);
	if (dir_len > 0.0001) {
		ndc_dir /= dir_len;
	}

	// 2px in NDC space (-1..+1) on the 960x540 3D SubViewport, clamped for distance stability.
	vec2 ndc_offset = (outline_width_px * 2.0) / max(viewport_resolution, vec2(1.0));
	float clamped_w = clamp(clip_pos.w, 1.0, max_distance_scale);
	clip_pos.xy += ndc_dir * ndc_offset * clamped_w;
	clip_pos.z += depth_bias * clip_pos.w;
	POSITION = clip_pos;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
