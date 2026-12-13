shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Bölüm II (Yeniden Tasarlanmış Açık Radyal Hub Harita):
// - Merkezde (0, 0) yuvarlak taş meydanlı Gizemli Sisköy
// - Batıya (Örümcek Değirmeni), Doğuya (Cadı Bataklığı), Güneye (Giriş) ve Kuzeye (Sunak) uzanan 4 orman yolu
// - Doğu Bataklığı'nda (66, 0) mor cadı çemberi, Kuzey Sunak'ta (0, -62) zümrüt druid boynuz mozaiği

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_rough : filter_linear_mipmap, repeat_enable;

uniform float cobble_scale = 0.25;
uniform float moss_scale = 0.20;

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
	float macro = fbm(xz * 0.10);

	vec2 uv_c = xz * cobble_scale;
	vec2 uv_m = xz * moss_scale;

	vec3 c_alb = texture(cobble_albedo, uv_c).rgb * vec3(0.35, 0.38, 0.40);
	vec3 c_nor = texture(cobble_normal, uv_c).rgb;
	float c_rgh = texture(cobble_rough, uv_c).r;

	vec3 m_alb = texture(moss_albedo, uv_m).rgb * vec3(0.15, 0.25, 0.18);
	vec3 m_nor = texture(moss_normal, uv_m).rgb;
	float m_rgh = texture(moss_rough, uv_m).r;

	// 1. Merkez Sisköy dairesel meydanı (r <= 21m)
	float village_r = length(xz - vec2(0.0, 1.0));
	float village_mask = 1.0 - smoothstep(16.5, 22.0, village_r + (macro - 0.5) * 3.0);

	// 2. Kuzey-Güney ana yolu (X ~ 0, Z: -76..+42)
	float ns_sway = sin(xz.y * 0.09) * 1.8 * smoothstep(18.0, 26.0, abs(xz.y));
	float ns_mask = (1.0 - smoothstep(3.8, 7.2, abs(xz.x - ns_sway) + (macro - 0.5) * 2.5))
		* smoothstep(-80.0, -74.0, xz.y) * (1.0 - smoothstep(38.0, 44.0, xz.y));

	// 3. Doğu-Batı orman kolları (Z ~ 0, X: -76..+76)
	float ew_sway = sin(xz.x * 0.09) * 2.4 * smoothstep(18.0, 28.0, abs(xz.x));
	float ew_mask = (1.0 - smoothstep(4.2, 8.2, abs(xz.y - ew_sway) + (macro - 0.5) * 2.8))
		* smoothstep(-78.0, -72.0, xz.x) * (1.0 - smoothstep(72.0, 78.0, xz.x));

	// 4. Batı Değirmen açıklığı (-66, 0), Doğu Cadı Bataklığı (+66, 0), Kuzey Sunak (0, -62)
	float west_clear = 1.0 - smoothstep(10.0, 15.5, length(xz - vec2(-65.0, 0.0)) + (macro - 0.5) * 3.0);
	float east_clear = 1.0 - smoothstep(10.0, 15.5, length(xz - vec2(65.0, 0.0)) + (macro - 0.5) * 3.0);
	float north_clear = 1.0 - smoothstep(13.5, 19.5, length(xz - vec2(0.0, -62.0)) + (macro - 0.5) * 2.8);

	float path_mask = clamp(max(max(village_mask, max(ns_mask, ew_mask)), max(max(west_clear, east_clear), north_clear)), 0.0, 1.0);

	// Doğu Bataklığı biraz daha mor-sisli nemli ton, Batı Ormanı koyu yosunlu, Köy meydanı net taş parke!
	float east_tint = smoothstep(20.0, 42.0, xz.x);
	vec3 swamp_moss = m_alb * vec3(0.85, 0.78, 1.15);
	vec3 forest_base = mix(m_alb, swamp_moss, east_tint * 0.65);
	vec3 trail_col = mix(c_alb * vec3(0.85, 0.90, 0.82), c_alb * vec3(1.12, 1.08, 1.00), village_mask);

	vec3 col = mix(forest_base, trail_col, path_mask);
	vec3 nor_map = mix(m_nor, c_nor, path_mask);
	float rough = mix(m_rgh, c_rgh, path_mask);

	// Bataklık & yağmur su birikintileri
	float puddle_n = fbm(xz * 0.15 + vec2(-3.7, 5.2));
	float puddle = smoothstep(0.58 - east_tint * 0.08, 0.69 - east_tint * 0.06, puddle_n);
	col = mix(col, col * vec3(0.42, 0.52, 0.58), puddle * 0.65);
	rough = mix(rough, 0.10, puddle);
	nor_map = mix(nor_map, vec3(0.5, 0.5, 1.0), puddle * 0.82);

	// Sisköy merkez taş meydan halkası (0, 2)
	float sq_r = length(xz - vec2(0.0, 2.0));
	float sq_ring = 1.0 - smoothstep(0.14, 0.36, abs(sq_r - 8.2));
	col = mix(col, vec3(0.50, 0.46, 0.36), sq_ring * 0.62);

	// Doğu Cadı Bataklığı rün çemberi (65, 0)
	vec2 wit_rel = xz - vec2(65.0, 0.0);
	float wit_r = length(wit_rel);
	float wit_ang = atan(wit_rel.y, wit_rel.x);
	float wit_ring = 1.0 - smoothstep(0.14, 0.34, abs(wit_r - 8.0));
	float wit_glow = (1.0 - smoothstep(0.08, 0.25, abs(wit_r - 4.2))) * (0.45 + 0.55 * sin(wit_ang * 8.0 + TIME * 1.8));
	col = mix(col, vec3(0.32, 0.14, 0.44), wit_ring * 0.72);

	// Kuzey Kadim Boynuzlu Sunak druid mozaiği (0, -62)
	vec2 boss_rel = xz - vec2(0.0, -62.0);
	float boss_r = length(boss_rel);
	float boss_ang = atan(boss_rel.y, boss_rel.x);
	float b_ring1 = 1.0 - smoothstep(0.16, 0.38, abs(boss_r - 12.6));
	float b_ring2 = 1.0 - smoothstep(0.15, 0.32, abs(boss_r - 5.2));
	float b_spokes = (1.0 - smoothstep(0.015, 0.032, abs(sin(boss_ang * 3.0)) * (boss_r / 9.5))) * smoothstep(2.0, 5.0, boss_r) * (1.0 - smoothstep(12.2, 13.0, boss_r));
	float rune_stone = max(b_ring1, max(b_ring2, b_spokes * 0.75));
	float core_disc = 1.0 - smoothstep(4.6, 5.4, boss_r);

	col = mix(col, vec3(0.05, 0.20, 0.16) * (0.6 + 0.6 * c_alb.g), core_disc * 0.78);
	col = mix(col, vec3(0.32, 0.70, 0.56), rune_stone * 0.74);

	float boss_rune_glow = (1.0 - smoothstep(0.08, 0.25, abs(boss_r - 4.6))) * (0.45 + 0.55 * sin(boss_ang * 10.0 - TIME * 1.6));
	float boss_core = (1.0 - smoothstep(0.0, 2.4, boss_r)) * (0.45 + 0.35 * sin(TIME * 2.3));

	ALBEDO = col;
	NORMAL_MAP = nor_map;
	NORMAL_MAP_DEPTH = 1.35;
	METALLIC = mix(0.03, 0.38, max(rune_stone, puddle * 0.35));
	ROUGHNESS = clamp(rough, 0.10, 0.95);
	EMISSION = vec3(0.16, 0.94, 0.68) * (boss_rune_glow * 0.85 + boss_core * 0.45) + vec3(0.66, 0.24, 0.98) * wit_glow * 0.72;
}
