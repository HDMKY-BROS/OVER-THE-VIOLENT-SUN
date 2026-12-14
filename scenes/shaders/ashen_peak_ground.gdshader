shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Bölüm III (Yeniden Tasarlanmış S-Kıvrımlı Volkanik Uçurum & Lav Nehirleri Haritası!):
// - 4 Obsidyen Ada & 3 Lav Köprüsü: Güney-Batı Kamp -> Doğu Köprüsü -> Doğu Kalesi (Ignis)
//   -> Batı Köprüsü -> Batı Tutulma Zirvesi (Ayna Seçimi) -> Kuzey-Doğu Krater Tahtı (Solarius)!
// - Adaların dışındaki tüm yarıklar kaynayan, akan parlak magma nehirleri!

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_rough : filter_linear_mipmap, repeat_enable;

uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_rough : filter_linear_mipmap, repeat_enable;

uniform float cobble_scale = 0.24;
uniform float basalt_scale = 0.20;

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

float sd_box(vec2 p, vec2 c, vec2 b) {
	vec2 d = abs(p - c) - b;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float macro = fbm(xz * 0.12);

	// 4 Volkanik Ada + 3 Lav Köprüsü için tam SDF birleşimi!
	float d_sw_camp = sd_box(xz, vec2(-46.0, 50.0), vec2(20.0, 18.0));
	float d_br1     = sd_box(xz, vec2(0.0, 49.0), vec2(28.0, 7.2));
	float d_e_fort  = sd_box(xz, vec2(47.0, 26.0), vec2(21.0, 38.0));
	float d_br2     = sd_box(xz, vec2(0.0, -2.0), vec2(28.0, 8.2));
	float d_w_peak  = sd_box(xz, vec2(-47.0, -23.0), vec2(21.0, 35.0));
	float d_br3     = sd_box(xz, vec2(-19.0, -48.0), vec2(10.0, 8.2));
	float d_crater  = sd_box(xz, vec2(17.0, -53.0), vec2(29.0, 27.0));

	float land_d = min(min(min(d_sw_camp, d_br1), min(d_e_fort, d_br2)), min(min(d_w_peak, d_br3), d_crater));
	float land_mask = 1.0 - smoothstep(-1.4, 1.8, land_d + (macro - 0.5) * 2.2);
	float rim_heat = (1.0 - smoothstep(0.0, 4.2, abs(land_d))) * land_mask;

	vec2 uv_c = xz * cobble_scale;
	vec2 uv_b = xz * basalt_scale;
	vec3 c_alb = texture(cobble_albedo, uv_c).rgb * vec3(0.35, 0.27, 0.27);
	vec3 c_nor = texture(cobble_normal, uv_c).rgb;
	float c_rgh = texture(cobble_rough, uv_c).r;

	vec3 b_alb = texture(moss_albedo, uv_b).rgb * vec3(0.20, 0.14, 0.15);
	vec3 b_nor = texture(moss_normal, uv_b).rgb;
	float b_rgh = texture(moss_rough, uv_b).r;

	float inner_stone = 1.0 - smoothstep(-6.0, -1.5, land_d + (macro - 0.5) * 2.0);
	vec3 rock_col = mix(b_alb, c_alb, inner_stone);
	vec3 nor_map = mix(b_nor, c_nor, inner_stone);
	float rough = mix(b_rgh, c_rgh, inner_stone);

	// Akan kaynar magma nehirleri (adaların dışındaki tüm yarıklar!)
	float flow1 = fbm(xz * 0.16 + vec2(TIME * 0.18, -TIME * 0.12));
	float flow2 = fbm(xz * 0.34 - vec2(TIME * 0.14, TIME * 0.22));
	float magma_bright = smoothstep(0.28, 0.78, flow1 * 0.65 + flow2 * 0.35);
	vec3 magma_col = mix(vec3(0.55, 0.06, 0.01), vec3(1.0, 0.68, 0.12), magma_bright);
	float lava_ocean = 1.0 - land_mask;

	// Kara üzerinde ince çatlak lav damarları
	float crack_n = abs(fbm(xz * 0.26 + vec2(0.0, TIME * 0.03)) - 0.5);
	float land_crack = (1.0 - smoothstep(0.012, 0.042, crack_n)) * land_mask * 0.45;

	vec3 col = mix(magma_col * 0.4, rock_col, land_mask);
	rough = mix(0.25, rough, land_mask);

	// Doğu Kalesi Ara Boss Ignis arenası (48, 4)
	float ig_r = length(xz - vec2(48.0, 4.0));
	float ig_ring = 1.0 - smoothstep(0.14, 0.36, abs(ig_r - 8.2));
	float ig_core = 1.0 - smoothstep(0.12, 0.28, abs(ig_r - 3.6));
	col = mix(col, vec3(0.80, 0.38, 0.10), max(ig_ring, ig_core) * 0.75 * land_mask);
	float ig_glow = ig_core * (0.5 + 0.4 * sin(TIME * 2.8)) * land_mask;

	// Batı Tutulma Aynası çemberi (-48, -28)
	float mir_r = length(xz - vec2(-48.0, -28.0));
	float mir_ring = 1.0 - smoothstep(0.12, 0.32, abs(mir_r - 6.8));
	col = mix(col, vec3(0.62, 0.44, 0.92), mir_ring * 0.72 * land_mask);
	float mir_glow = mir_ring * (0.45 + 0.4 * sin(TIME * 2.2)) * land_mask;

	// Kuzey-Doğu Krater Tahtı — Tutulma Güneş Mozaiği (18, -56)
	vec2 sun_rel = xz - vec2(18.0, -56.0);
	float sun_r = length(sun_rel);
	float sun_ang = atan(sun_rel.y, sun_rel.x);
	float s_ring1 = 1.0 - smoothstep(0.18, 0.42, abs(sun_r - 13.0));
	float s_ring2 = 1.0 - smoothstep(0.16, 0.36, abs(sun_r - 6.0));
	float s_rays = (1.0 - smoothstep(0.015, 0.035, abs(sin(sun_ang * 6.0)) * (sun_r / 11.0))) * smoothstep(2.5, 5.8, sun_r) * (1.0 - smoothstep(12.5, 13.2, sun_r));
	float gold_mask = max(s_ring1, max(s_ring2, s_rays * 0.8)) * land_mask;
	float eclipse_disc = (1.0 - smoothstep(4.2, 5.0, sun_r)) * land_mask;

	col = mix(col, vec3(0.04, 0.02, 0.03), eclipse_disc * 0.90);
	col = mix(col, vec3(0.88, 0.56, 0.14), gold_mask * 0.90);

	float corona_glow = (1.0 - smoothstep(0.12, 0.42, abs(sun_r - 4.8))) * (0.65 + 0.35 * sin(sun_ang * 14.0 - TIME * 2.2)) * land_mask;

	ALBEDO = col;
	NORMAL_MAP = nor_map;
	NORMAL_MAP_DEPTH = mix(0.25, 1.4, land_mask);
	METALLIC = mix(0.05, 0.62, gold_mask);
	ROUGHNESS = clamp(rough, 0.16, 0.94);
	EMISSION = magma_col * (lava_ocean * 1.45 + rim_heat * 0.55 + land_crack * 0.85)
		+ vec3(1.0, 0.54, 0.12) * (corona_glow * 1.35 + ig_glow * 0.9)
		+ vec3(0.68, 0.42, 1.0) * mir_glow * 0.75;
}
