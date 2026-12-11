shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Style A Clean Stylized Sports Cel + Warm Court Rim-Lighting shader for Godot 4.7.2 Compatibility (GLES3).
// Supports:
//  - Smooth-skinned 1.0x athletic characters (smooth vertex normals, soft-stepped 3-band cel ramp,
//    warm court Fresnel rim-light 0.18-0.28 for silhouette pop with ZERO inverted-hull outlines)
//  - Crisp architectural venue meshes (subtle glossy sheen bands on indoor hardwood floors)
//  - Tone-balanced multi-light accumulation cap (court always brightest, zero bloom, zero whiteout)

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 team_accent_color : source_color = vec4(0.95, 0.66, 0.0, 1.0);
uniform float team_accent_mix : hint_range(0.0, 1.0) = 0.0;
uniform float use_alpha_accent_mask : hint_range(0.0, 1.0) = 0.0;
uniform float use_alpha_emissive_mask : hint_range(0.0, 1.0) = 0.0;
uniform float use_instance_custom_tint : hint_range(0.0, 1.0) = 0.0;
uniform float derive_flat_normals : hint_range(0.0, 1.0) = 0.0;

uniform float shadow_band_low : hint_range(-0.5, 0.8) = 0.12;
uniform float shadow_band_high : hint_range(0.1, 1.0) = 0.54;
uniform float dark_step_level : hint_range(0.15, 0.85) = 0.50;
uniform float mid_step_level : hint_range(0.35, 1.0) = 0.80;
uniform float cel_softness : hint_range(0.0, 0.25) = 0.04;

// Warm court Fresnel rim-lighting (0.18-0.28 on characters/ball; 0.0 on court floor)
uniform float rim_strength : hint_range(0.0, 0.50) = 0.0;
uniform vec4 rim_color : source_color = vec4(1.0, 0.90, 0.74, 1.0);
uniform float rim_power : hint_range(1.2, 6.0) = 2.8;

// Subtle stylized glossy specular sheen band for indoor hardwood floors (SCHOOL_GYM / COLLEGE / PRO)
uniform float hardwood_sheen : hint_range(0.0, 0.45) = 0.0;

uniform float diffuse_gain : hint_range(0.05, 1.5) = 0.34;
uniform float max_diffuse_factor : hint_range(0.20, 1.6) = 0.78;
uniform float ambient_lift : hint_range(0.0, 0.40) = 0.0;

uniform sampler2D surface_tex : hint_default_white, filter_linear, repeat_enable;
uniform float surface_tex_strength : hint_range(0.0, 1.0) = 0.0;
uniform float surface_tex_gain : hint_range(0.8, 1.25) = 1.0;
uniform vec2 surface_tex_scale = vec2(0.5, 0.5);
// 0 = horizontal court/key XZ (preserves crisp painted lines at y >= 0.0042)
// 1 = vertical walls (XY/ZY box projection, abs(n.y) < 0.5)
// 2 = vertical LED ribbon dot matrix (abs(n.y) < 0.5)
// 3 = X-facing driveway privacy fence slats (abs(n.x) > 0.7 and y < 2.2)
uniform int surface_tex_mode = 0;

varying vec4 v_vertex_color;
varying vec4 v_instance_custom;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_vertex_color = COLOR;
	v_instance_custom = INSTANCE_CUSTOM;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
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

	float alpha_mask = clamp(1.0 - v_vertex_color.a, 0.0, 1.0);
	vec3 accent_target = mix(team_accent_color.rgb, v_instance_custom.rgb, use_instance_custom_tint);
	float mask_enable = max(use_alpha_accent_mask, use_instance_custom_tint);
	float total_accent_weight = clamp(max(team_accent_mix, alpha_mask * mask_enable), 0.0, 1.0);

	vec3 tinted_color = accent_target * baked_luma;
	vec3 final_albedo = clamp(mix(base_color, tinted_color, total_accent_weight), vec3(0.0), vec3(1.0));

	if (surface_tex_strength > 0.001) {
		vec3 wn = abs(v_world_normal);
		float tex_mask = 0.0;
		vec2 tex_uv = vec2(0.0);
		if (surface_tex_mode == 0) {
			if (v_world_normal.y > 0.7 && v_world_pos.y < 0.0042) {
				tex_mask = 1.0;
				tex_uv = v_world_pos.xz * surface_tex_scale;
			}
		} else if (surface_tex_mode == 1) {
			if (wn.y < 0.5) {
				tex_mask = 1.0;
				tex_uv = (wn.x > wn.z ? v_world_pos.zy : v_world_pos.xy) * surface_tex_scale;
			}
		} else if (surface_tex_mode == 2) {
			if (wn.y < 0.5) {
				tex_mask = 1.0;
				tex_uv = (wn.x > wn.z ? v_world_pos.zy : v_world_pos.xy) * surface_tex_scale;
			}
		} else if (surface_tex_mode == 3) {
			if (wn.x > 0.7 && v_world_pos.y < 2.2) {
				tex_mask = 1.0;
				tex_uv = v_world_pos.zy * surface_tex_scale;
			}
		}
		if (tex_mask > 0.5) {
			vec3 tex_sample = texture(surface_tex, tex_uv).rgb * surface_tex_gain;
			final_albedo = clamp(final_albedo * mix(vec3(1.0), tex_sample, surface_tex_strength), vec3(0.0), vec3(1.0));
		}
	}

	ALBEDO = final_albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;

	// Warm court Fresnel rim-light (clean silhouette separation with zero dark outline seams)
	vec3 rim_emit = vec3(0.0);
	if (rim_strength > 0.001) {
		float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndotv, rim_power);
		float rim_band = smoothstep(0.16, 0.74, fresnel);
		float up_weight = mix(0.65, 1.0, smoothstep(-0.35, 0.55, v_world_normal.y));
		rim_emit = rim_color.rgb * (rim_band * rim_strength * up_weight);
	}

	float self_lit_weight = alpha_mask * use_alpha_emissive_mask;
	vec3 base_lift = final_albedo * ambient_lift;
	vec3 display_emit = final_albedo * (self_lit_weight * 0.82);
	EMISSION = base_lift + display_emit + rim_emit;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float lit_signal = ndotl * ATTENUATION;

	float contribution_scale = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		// Style A sleek 3-step cel ramp with controlled soft transition edge
		float soft = max(cel_softness, 0.005);
		float band_mid = smoothstep(shadow_band_low - soft, shadow_band_low + soft, lit_signal);
		float band_hi = smoothstep(shadow_band_high - soft, shadow_band_high + soft, lit_signal);
		float step_value = mix(dark_step_level, mid_step_level, band_mid);
		step_value = mix(step_value, 1.0, band_hi);

		float shadow_cut = mix(dark_step_level * 0.86, 1.0, smoothstep(0.28, 0.44, ATTENUATION));
		contribution_scale = min(step_value, shadow_cut);

		// Subtle stylized glossy hardwood sheen band on indoor courts (never clips wood to white)
		if (hardwood_sheen > 0.001 && v_world_normal.y > 0.75 && v_world_pos.y < 0.0042) {
			vec3 half_v = normalize(LIGHT + VIEW);
			float ndoth = max(dot(NORMAL, half_v), 0.0);
			float sheen_band = smoothstep(0.86, 0.94, ndoth) * smoothstep(0.35, 0.55, ATTENUATION);
			float gloss_fade = smoothstep(0.70, 0.95, ndoth);
			vec3 spec_add = LIGHT_COLOR * ((sheen_band * 0.65 + gloss_fade * 0.25) * hardwood_sheen * 0.34);
			SPECULAR_LIGHT = min(SPECULAR_LIGHT + spec_add, vec3(0.20));
		}
	} else {
		contribution_scale = clamp(max(ndotl, 0.0) * ATTENUATION, 0.0, 1.0) * 0.55;
	}

	vec3 added = ALBEDO * LIGHT_COLOR * (contribution_scale * diffuse_gain / 3.14159265);
	vec3 max_diffuse = ALBEDO * max_diffuse_factor;
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + added, max_diffuse);
}
