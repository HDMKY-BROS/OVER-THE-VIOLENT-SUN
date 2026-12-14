shader_type canvas_item;

// İkonik Diablo Cam Kan (Can) ve Safir (Mana) Küresi shader'ı!
// - fill_ratio seviyesine göre dalgalanan sıvı yüzeyi
// - İçeride dönen duman/kabarcık derinliği ve üstte parlak cam yansıması

uniform vec4 liquid_dark : source_color = vec4(0.32, 0.02, 0.04, 1.0);
uniform vec4 liquid_bright : source_color = vec4(0.92, 0.14, 0.12, 1.0);
uniform vec4 foam_color : source_color = vec4(1.0, 0.48, 0.35, 1.0);
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	// Küre derinliği (kenarlar koyu, orta hafif aydınlık)
	float sphere_z = sqrt(max(1.0 - r * r, 0.0));
	float height_from_bottom = 1.0 - UV.y;

	// Dalgalanan sıvı yüzeyi
	float wave = sin(UV.x * 11.0 + TIME * 3.2) * 0.018 + cos(UV.x * 19.0 - TIME * 2.3) * 0.010;
	float surface = fill_ratio + wave * smoothstep(0.0, 0.08, fill_ratio) * smoothstep(1.0, 0.92, fill_ratio);

	// İçeride dönen koyu/parlak kan veya mana girdabı
	float swirl1 = sin(p.x * 5.0 + TIME * 1.4 + sin(p.y * 4.0 - TIME * 1.1)) * 0.5 + 0.5;
	float swirl2 = cos(p.y * 7.0 - TIME * 1.8 + p.x * 3.5) * 0.5 + 0.5;
	float swirl = swirl1 * 0.6 + swirl2 * 0.4;

	vec3 empty_glass = vec3(0.05, 0.045, 0.065) * (0.65 + 0.35 * sphere_z);
	vec3 liq = mix(liquid_dark.rgb, liquid_bright.rgb, clamp(swirl * 0.72 + sphere_z * 0.45, 0.0, 1.0));
	// Küre kenarlarında karanlık kırılma
	liq *= smoothstep(1.02, 0.55, r) * 0.65 + 0.35;

	float in_liquid = 1.0 - smoothstep(surface - 0.022, surface + 0.014, height_from_bottom);
	float meniscus = (1.0 - smoothstep(0.0, 0.032, abs(height_from_bottom - surface))) * smoothstep(0.01, 0.06, fill_ratio) * smoothstep(0.99, 0.94, fill_ratio);

	vec3 col = mix(empty_glass, liq, in_liquid);
	col = mix(col, foam_color.rgb, meniscus * 0.75);

	// Üst-sol parlak kavisli cam yansıması (specular highlight)
	float spec = smoothstep(0.52, 0.14, length(p - vec2(-0.36, -0.38))) * 0.42;
	float spec_dot = smoothstep(0.16, 0.04, length(p - vec2(-0.46, -0.46))) * 0.55;
	// Dış koyu demir-bronz halka kenarlığı
	float rim_border = smoothstep(0.86, 0.95, r);
	vec3 metal_rim = vec3(0.45, 0.33, 0.19) * (0.65 + 0.35 * (1.0 - p.y));

	col += vec3(1.0, 0.95, 0.9) * (spec + spec_dot);
	col = mix(col, metal_rim, rim_border);

	float alpha = 1.0 - smoothstep(0.97, 1.0, r);
	COLOR = vec4(col, alpha);
}
