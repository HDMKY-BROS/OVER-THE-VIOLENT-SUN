shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Gerçek Poly Haven 1K PBR Parke Taşı + Yosunlu Toprak Normal & Roughness haritalı
// 6 bölgeli (240m) Diablo karanlık gotik zemin shader'ı:
// - Bölgelere göre taş yol/avlu genişliği
// - Katedral Avlusu & Kan Mühürleri Galerisi boyunca yıpranmış kızıl halı yolu
// - Ara Boss Vaelor arenasında (Z = -45) karanlık madalyon
// - Son Boss Malakor Tapınağı'nda (Z = -126) çatlak kırmızı-altın güneş mozaiği

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_rough : filter_linear_mipmap, repeat_enable;

uniform float cobble_scale = 0.24;
uniform float moss_scale = 0.22;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float macro = fbm(xz * 0.11);

	vec2 uv_c = xz * cobble_scale;
	vec2 uv_m = xz * moss_scale;

	// Gerçek PBR haritaları oku ve karanlık gotik Diablo tonuna çek
	vec3 c_alb = texture(cobble_albedo, uv_c).rgb * vec3(0.42, 0.40, 0.44);
	vec3 c_nor = texture(cobble_normal, uv_c).rgb;
	float c_rgh = texture(cobble_rough, uv_c).r;

	vec3 m_alb = texture(moss_albedo, uv_m).rgb * vec3(0.28, 0.27, 0.25);
	vec3 m_nor = texture(moss_normal, uv_m).rgb;
	float m_rgh = texture(moss_rough, uv_m).r;

	// 6 bölgeye göre taş avlu/yol genişliği
	float road_w = 6.0;
	if (xz.y > 66.0) {
		road_w = 12.5;
	} else if (xz.y > 24.0) {
		road_w = 6.0;
	} else if (xz.y > -16.0) {
		road_w = 13.5;
	} else if (xz.y > -62.0) {
		road_w = 17.0;
	} else if (xz.y > -104.0) {
		road_w = 16.5;
	} else {
		road_w = 18.5;
	}
	float path_mask = 1.0 - smoothstep(road_w - 2.6, road_w + 1.8, abs(xz.x) + (macro - 0.5) * 3.0);

	vec3 col = mix(m_alb, c_alb, path_mask);
	vec3 nor_map = mix(m_nor, c_nor, path_mask);
	float rough = mix(m_rgh, c_rgh, path_mask);

	// Bölge 4 & 5 boyunca yıpranmış kraliyet kızıl halısı (Z: -18 .. -103)
	float carpet_z = (1.0 - smoothstep(-19.0, -17.0, xz.y)) * smoothstep(-104.0, -101.5, xz.y);
	float carpet_wear = smoothstep(0.26, 0.44, fbm(xz * 0.45 + vec2(3.1, 7.4)));
	float carpet_body = (1.0 - smoothstep(2.45, 2.75, abs(xz.x))) * carpet_z * carpet_wear;
	float carpet_trim = (1.0 - smoothstep(0.10, 0.22, abs(abs(xz.x) - 2.28))) * carpet_z * carpet_wear;
	vec3 crimson_velvet = vec3(0.24, 0.035, 0.045) * (0.75 + 0.45 * c_alb.r);
	col = mix(col, crimson_velvet, carpet_body * 0.86);
	col = mix(col, vec3(0.56, 0.38, 0.14), carpet_trim * 0.88);
	rough = mix(rough, 0.88, carpet_body * 0.7);

	// Islak karanlık su birikintileri (meşale & fener ışığında ıslak parıltı!)
	float puddle_n = fbm(xz * 0.16 + vec2(6.1, -4.3));
	float puddle = smoothstep(0.63, 0.72, puddle_n) * (1.0 - carpet_body * 0.8);
	col = mix(col, col * 0.48, puddle * 0.65);
	rough = mix(rough, 0.12, puddle);
	nor_map = mix(nor_map, vec3(0.5, 0.5, 1.0), puddle * 0.8);

	// Ara Boss Vaelor Arenası (Z = -45 merkezli) karanlık şövalye mührü
	vec2 vae_rel = xz - vec2(0.0, -45.0);
	float vae_r = length(vae_rel);
	float vae_ring = 1.0 - smoothstep(0.15, 0.34, abs(vae_r - 8.2));
	float vae_inner = 1.0 - smoothstep(0.14, 0.30, abs(vae_r - 3.6));
	float vae_mask = max(vae_ring, vae_inner);
	col = mix(col, vec3(0.42, 0.16, 0.24), vae_mask * 0.72);
	float vae_glow = vae_inner * (0.35 + 0.35 * sin(TIME * 2.0));

	// Son Boss Tapınağı (Z = -126 merkezli) çatlak kırmızı-altın güneş mozaiği
	vec2 boss_rel = xz - vec2(0.0, -126.0);
	float boss_r = length(boss_rel);
	float boss_ang = atan(boss_rel.y, boss_rel.x);
	float ring1 = 1.0 - smoothstep(0.18, 0.40, abs(boss_r - 12.5));
	float ring2 = 1.0 - smoothstep(0.16, 0.34, abs(boss_r - 5.4));
	float spokes = (1.0 - smoothstep(0.015, 0.032, abs(sin(boss_ang * 4.0)) * (boss_r / 10.0))) * smoothstep(2.2, 5.2, boss_r) * (1.0 - smoothstep(12.2, 12.8, boss_r));
	float gold_mask = max(ring1, max(ring2, spokes * 0.75));
	float disc_mask = 1.0 - smoothstep(4.8, 5.5, boss_r);

	col = mix(col, vec3(0.28, 0.04, 0.04) * (0.65 + 0.6 * c_alb.r), disc_mask * 0.75);
	col = mix(col, vec3(0.68, 0.44, 0.16), gold_mask * 0.85);

	float boss_rune_glow = (1.0 - smoothstep(0.08, 0.25, abs(boss_r - 4.6))) * (0.45 + 0.55 * sin(boss_ang * 12.0 - TIME * 1.4));
	float boss_ember = (1.0 - smoothstep(0.0, 2.5, boss_r)) * (0.5 + 0.35 * sin(TIME * 2.1));

	ALBEDO = col;
	NORMAL_MAP = nor_map;
	NORMAL_MAP_DEPTH = 1.35;
	METALLIC = mix(0.04, 0.48, max(max(gold_mask, carpet_trim * 0.7), puddle * 0.35));
	ROUGHNESS = clamp(rough, 0.12, 0.94);
	EMISSION = vec3(1.0, 0.26, 0.08) * (boss_rune_glow * 0.75 + boss_ember * 0.45) + vec3(0.75, 0.12, 0.26) * vae_glow * 0.5;
}
