shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Flat-shaded low-poly 3-step toon ramp shader for Godot 4.7.2 Compatibility (GLES3).
// Supports:
//  - Static venue meshes (explicit flat face NORMAL)
//  - GPU-skinned character rigs (smooth outline NORMAL in vertex stage + flat face NORMAL
//    derived per-triangle in fragment() via dFdx/dFdy when derive_flat_normals = 1.0)
//  - Tone-balanced multi-light accumulation cap (court always brightest, never clipped white)

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 team_accent_color : source_color = vec4(0.95, 0.66, 0.0, 1.0);
uniform float team_accent_mix : hint_range(0.0, 1.0) = 0.0;
uniform float use_alpha_accent_mask : hint_range(0.0, 1.0) = 0.0;
uniform float use_alpha_emissive_mask : hint_range(0.0, 1.0) = 0.0;
uniform float use_instance_custom_tint : hint_range(0.0, 1.0) = 0.0;
uniform float derive_flat_normals : hint_range(0.0, 1.0) = 0.0;

uniform float shadow_band_low : hint_range(-0.5, 0.8) = 0.14;
uniform float shadow_band_high : hint_range(0.1, 1.0) = 0.56;
uniform float dark_step_level : hint_range(0.15, 0.85) = 0.48;
uniform float mid_step_level : hint_range(0.35, 1.0) = 0.78;

uniform float diffuse_gain : hint_range(0.05, 1.5) = 0.34;
uniform float max_diffuse_factor : hint_range(0.20, 1.6) = 0.78;
uniform float ambient_lift : hint_range(0.0, 0.40) = 0.0;

varying vec4 v_vertex_color;
varying vec4 v_instance_custom;

void vertex() {
	v_vertex_color = COLOR;
	v_instance_custom = INSTANCE_CUSTOM;
}

void fragment() {
	// Derive razor-sharp flat-shaded face normals from view-space derivatives for GPU-skinned
	// characters whose vertex NORMAL stores smooth corner normals for watertight outline extrusion.
	if (derive_flat_normals > 0.5) {
		vec3 flat_n = cross(dFdx(VERTEX), dFdy(VERTEX));
		float flat_len = length(flat_n);
		if (flat_len > 0.00001) {
			flat_n /= flat_len;
			if (dot(flat_n, NORMAL) < 0.0) {
				flat_n = -flat_n;
			}
			NORMAL = flat_n;
		}
	}

	vec3 base_color = v_vertex_color.rgb * albedo_tint.rgb;
	float baked_luma = clamp(max(v_vertex_color.r, max(v_vertex_color.g, v_vertex_color.b)), 0.18, 1.0);

	// Vertices tagged with COLOR.a < 1.0 either blend toward team_accent / crowd INSTANCE_CUSTOM
	// OR act as self-lit flat scoreboard/lamp displays (zero bloom) when use_alpha_emissive_mask is set.
	float alpha_mask = clamp(1.0 - v_vertex_color.a, 0.0, 1.0);
	vec3 accent_target = mix(team_accent_color.rgb, v_instance_custom.rgb, use_instance_custom_tint);
	float mask_enable = max(use_alpha_accent_mask, use_instance_custom_tint);
	float total_accent_weight = clamp(max(team_accent_mix, alpha_mask * mask_enable), 0.0, 1.0);

	vec3 tinted_color = accent_target * baked_luma;
	vec3 final_albedo = clamp(mix(base_color, tinted_color, total_accent_weight), vec3(0.0), vec3(1.0));

	ALBEDO = final_albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;

	float self_lit_weight = alpha_mask * use_alpha_emissive_mask;
	vec3 base_lift = final_albedo * ambient_lift;
	vec3 display_emit = final_albedo * (self_lit_weight * 0.82);
	EMISSION = base_lift + display_emit;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float lit_signal = ndotl * ATTENUATION;

	float contribution_scale = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		// Crisp 3-step toon ramp + hard directional shadow cut
		float step_value = dark_step_level;
		if (lit_signal > shadow_band_high) {
			step_value = 1.0;
		} else if (lit_signal > shadow_band_low) {
			step_value = mid_step_level;
		}
		float shadow_cut = mix(dark_step_level * 0.85, 1.0, step(0.35, ATTENUATION));
		contribution_scale = min(step_value, shadow_cut);
	} else {
		// Smooth, subtle contribution from overhead/porch fixture OmniLight3Ds (no bullseye rings)
		contribution_scale = clamp(max(ndotl, 0.0) * ATTENUATION, 0.0, 1.0) * 0.55;
	}

	vec3 added = ALBEDO * LIGHT_COLOR * (contribution_scale * diffuse_gain / 3.14159265);
	// Cap total accumulated diffuse light per channel relative to ALBEDO so multiple lights
	// never clip warm wood or concrete to pure #FFFFFF while keeping white lines near 1.0.
	vec3 max_diffuse = ALBEDO * max_diffuse_factor;
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + added, max_diffuse);
}
