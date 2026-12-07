shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;

// Subtle grounded radial contact shadow disc for players and basketball.
// Uses vertex color alpha for soft radial falloff + opacity uniform faded with jump height.

uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(COLOR.a * opacity, 0.0, 1.0);
}
