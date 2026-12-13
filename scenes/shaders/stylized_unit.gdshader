shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// League of Legends tarzı stilize karakter shader'ı:
// - Yumuşak sıcak/soğuk ton geçişli boyalı gölgeleme
// - Üstten bakışta silüeti zeminden ayıran Fresnel kenar ışığı (rim light)
// - Hasar anında kısa beyaz parlama (hit_flash) ve durum etkisi tonu (status_tint)

uniform vec4 albedo_color : source_color = vec4(0.3, 0.45, 0.7, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.16, 0.14, 0.28, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.85, 0.65, 1.0);
uniform float rim_power : hint_range(1.0, 6.0) = 2.8;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.55;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.15;
uniform float roughness_amount : hint_range(0.05, 1.0) = 0.48;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 0.0;
uniform vec4 status_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float status_mix : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float top_gradient_strength : hint_range(0.0, 0.5) = 0.22;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	// LoL tarzı üstten alta yumuşak boyalı değer gradyanı (omuz/baş parlak, alt kısım koyu)
	float grad = clamp(v_local_y * 0.45 + 0.55, 0.65, 1.18);
	vec3 base = albedo_color.rgb * mix(1.0, grad, top_gradient_strength);
	base = mix(base, status_tint.rgb, status_mix * 0.68);
	base = mix(base, vec3(1.0, 0.98, 0.94), hit_flash);

	ALBEDO = base;
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	vec3 rim = mix(rim_color.rgb, status_tint.rgb, status_mix) * fresnel * rim_strength;
	vec3 status_glow = status_tint.rgb * (status_mix * 0.45);
	EMISSION = emission_color.rgb * emission_energy + rim + status_glow + vec3(hit_flash * 1.4);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Stilize yumuşak ramp: keskin çizgi film yerine LoL'ün boyalı yarı-toon geçişi
	float ramp = smoothstep(-0.18, 0.35, ndl);
	vec3 lit_tint = mix(shadow_tint.rgb, vec3(1.04, 1.0, 0.96), ramp);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * lit_tint * 0.92;

	// Stilize yumuşak parlama (zırh/silah highlight)
	vec3 half_vec = normalize(LIGHT + VIEW);
	float spec = pow(max(dot(NORMAL, half_vec), 0.0), mix(12.0, 48.0, 1.0 - roughness_amount));
	float spec_band = smoothstep(0.35, 0.65, spec) * (0.12 + metallic_amount * 0.55);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * spec_band * ramp;
}
