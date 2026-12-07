shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Flat-shaded low-poly 3-step toon ramp shader for Godot 4.7.2 Compatibility (GLES3).
// Supports:
//  1) Baked vertex colors (per-part albedo + fake AO + court-line scuff wear)
//  2) Team accent tinting (uniform mix or COLOR.a < 1.0 accent mask)
//  3) MultiMesh per-instance palette swatch tinting via INSTANCE_CUSTOM (for CrowdSystem)
//  4) Court brightness lift so the playing floor is always the brightest element (no bloom)

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 team_accent_color : source_color = vec4(0.95, 0.66, 0.0, 1.0);
uniform float team_accent_mix : hint_range(0.0, 1.0) = 0.0;
uniform float use_alpha_accent_mask : hint_range(0.0, 1.0) = 0.0;
uniform float use_instance_custom_tint : hint_range(0.0, 1.0) = 0.0;
uniform float shadow_band_low : hint_range(-0.5, 0.8) = 0.14;
uniform float shadow_band_high : hint_range(0.1, 1.0) = 0.56;
uniform float dark_step_level : hint_range(0.1, 0.8) = 0.44;
uniform float mid_step_level : hint_range(0.3, 1.0) = 0.76;
uniform float diffuse_gain : hint_range(0.5, 3.0) = 1.65;
uniform float court_brightness_lift : hint_range(0.0, 0.45) = 0.0;

varying vec4 v_instance_custom;

void vertex() {
	v_instance_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 base_color = COLOR.rgb * albedo_tint.rgb;
	float baked_luma = clamp(max(COLOR.r, max(COLOR.g, COLOR.b)), 0.15, 1.0);

	// Vertices tagged with COLOR.a < 1.0 receive either team accent or per-instance crowd swatch.
	float alpha_mask = 1.0 - COLOR.a;
	vec3 accent_target = mix(team_accent_color.rgb, v_instance_custom.rgb, use_instance_custom_tint);
	float mask_enable = max(use_alpha_accent_mask, use_instance_custom_tint);
	float total_accent_weight = clamp(max(team_accent_mix, alpha_mask * mask_enable), 0.0, 1.0);

	vec3 tinted_color = accent_target * baked_luma;
	vec3 final_albedo = mix(base_color, tinted_color, total_accent_weight);

	ALBEDO = clamp(final_albedo, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	if (court_brightness_lift > 0.001) {
		EMISSION = final_albedo * court_brightness_lift;
	}
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float lit_signal = ndotl * ATTENUATION;

	// Discrete 3-step toon ramp (shadow / mid / bright).
	float step_value = dark_step_level;
	if (lit_signal > shadow_band_high) {
		step_value = 1.0;
	} else if (lit_signal > shadow_band_low) {
		step_value = mid_step_level;
	}

	// Hard shadow cut when directional shadows occlude a lit face.
	float shadow_cut = mix(dark_step_level, 1.0, step(0.35, ATTENUATION));
	float ramp = min(step_value, shadow_cut);

	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * (ramp * diffuse_gain / 3.14159265);
}
