shader_type canvas_item;

// Optional 32-steps/channel posterize post-pass for the 960x540 WorldDisplay TextureRect.
// Uses centered nearest-level quantization (no darkening drift) and protects team
// primary/accent colors from hue muddying.

uniform bool enabled = false;
uniform float steps_per_channel : hint_range(8.0, 64.0) = 32.0;
uniform vec4 team_accent_color : source_color = vec4(0.95, 0.66, 0.0, 1.0);
uniform vec4 team_primary_color : source_color = vec4(0.11, 0.31, 0.85, 1.0);
uniform float accent_protect_strength : hint_range(0.0, 1.0) = 0.85;
uniform float accent_hue_threshold : hint_range(0.5, 0.99) = 0.92;

float color_alignment(vec3 sample_rgb, vec3 target_rgb) {
	float s_len = length(sample_rgb);
	float t_len = length(target_rgb);
	if (s_len < 0.08 || t_len < 0.08) {
		return 0.0;
	}
	// Require visible chromaticity so neutral concrete/wood isn't mistaken for an accent.
	float max_c = max(sample_rgb.r, max(sample_rgb.g, sample_rgb.b));
	float min_c = min(sample_rgb.r, min(sample_rgb.g, sample_rgb.b));
	float sat = (max_c - min_c) / max(max_c, 0.001);
	if (sat < 0.18) {
		return 0.0;
	}
	float cos_sim = dot(sample_rgb / s_len, target_rgb / t_len);
	return smoothstep(accent_hue_threshold, 0.995, cos_sim);
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	if (!enabled) {
		COLOR = src;
	} else {
		float denom = max(steps_per_channel - 1.0, 1.0);
		vec3 quantized = floor(src.rgb * denom + 0.5) / denom;

		float protect = max(
			color_alignment(src.rgb, team_accent_color.rgb),
			color_alignment(src.rgb, team_primary_color.rgb) * 0.75
		) * accent_protect_strength;

		vec3 final_rgb = mix(quantized, src.rgb, protect);
		COLOR = vec4(final_rgb, src.a);
	}
}
