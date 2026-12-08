shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, depth_draw_opaque;

// Clean 2-band unshaded outdoor sky backdrop (DRIVEWAY golden-hour, PARK summer daylight).
// Renders vertex-colored sky bands without fog washout or bloom in 1 draw call.

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	ALBEDO = v_color.rgb;
}
