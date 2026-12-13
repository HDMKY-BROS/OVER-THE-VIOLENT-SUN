shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Diablo IV tarzı karanlık gotik karakter shader'ı:
// - Zengin metalik/pürüzlülük tepkisi (meşale ve fener ışığında gerçekçi parıltı)
// - Karanlık taş zeminde silüetin kaybolmaması için soğuk ay ışığı kenar vurgusu (rim light)
// - Hasar anında kısa parlama (hit_flash) ve durum etkisi tonu (status_tint)

uniform vec4 albedo_color : source_color = vec4(0.3, 0.32, 0.38, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.07, 0.06, 0.12, 1.0);
uniform vec4 rim_color : source_color = vec4(0.75, 0.78, 0.92, 1.0);
uniform float rim_power : hint_range(1.0, 6.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.42;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.25;
uniform float roughness_amount : hint_range(0.05, 1.0) = 0.46;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 0.0;
uniform vec4 status_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float status_mix : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float top_gradient_strength : hint_range(0.0, 0.5) = 0.24;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float grad = clamp(v_local_y * 0.42 + 0.58, 0.58, 1.15);
	// Karanlık gotik palet: renkleri hafif olgun ve ağırlaştırır
	vec3 base = albedo_color.rgb * 0.88 * mix(1.0, grad, top_gradient_strength);
	base = mix(base, status_tint.rgb, status_mix * 0.65);
	base = mix(base, vec3(1.0, 0.96, 0.90), hit_flash);

	ALBEDO = base;
	METALLIC = clamp(metallic_amount + 0.1, 0.0, 0.92);
	ROUGHNESS = clamp(roughness_amount * 0.92, 0.14, 0.9);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	vec3 rim = mix(rim_color.rgb, status_tint.rgb, status_mix) * fresnel * rim_strength;
	vec3 status_glow = status_tint.rgb * (status_mix * 0.42);
	EMISSION = emission_color.rgb * emission_energy + rim + status_glow + vec3(hit_flash * 1.35);
}
