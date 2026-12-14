shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// League of Legends Arena tarzı el boyaması taş zemin, yosunlu derzler,
// altın güneş rün halkaları ve sütun/duvar kenarlarında yumuşak gölge (AO).

uniform float arena_radius = 25.0;
uniform vec4 inner_stone_a : source_color = vec4(0.34, 0.30, 0.27, 1.0);
uniform vec4 inner_stone_b : source_color = vec4(0.27, 0.25, 0.25, 1.0);
uniform vec4 outer_stone : source_color = vec4(0.18, 0.21, 0.26, 1.0);
uniform vec4 moss_color : source_color = vec4(0.18, 0.33, 0.22, 1.0);
uniform vec4 grout_color : source_color = vec4(0.10, 0.11, 0.14, 1.0);
uniform vec4 bronze_color : source_color = vec4(0.76, 0.55, 0.27, 1.0);
uniform vec4 rune_glow : source_color = vec4(1.0, 0.66, 0.22, 1.0);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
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
		v += a * value_noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float r = length(xz);
	float angle = atan(xz.y, xz.x);

	// El boyaması taş dokusu (fırça dokusu hissi veren yumuşak fbm)
	float paint = fbm(xz * 0.22);
	float fine = fbm(xz * 1.15);

	// İç sıcak kumtaşı + dış soğuk mavi-gri taş geçişi (LoL sıcak/soğuk kontrastı)
	float outer_mix = smoothstep(13.2, 15.6, r);
	vec3 tile_base = mix(inner_stone_a.rgb, inner_stone_b.rgb, smoothstep(0.25, 0.75, paint));
	tile_base = mix(tile_base, outer_stone.rgb * (0.85 + 0.3 * paint), outer_mix);

	// Radyal ve dairesel taş karo derzleri
	float ring_step = 2.6;
	float ring_id = floor(r / ring_step);
	float ring_f = fract(r / ring_step);
	float radial_grout = 1.0 - smoothstep(0.02, 0.065, min(ring_f, 1.0 - ring_f));

	float segs = max(8.0, floor((ring_id + 1.0) * 6.0));
	float ang_shift = mod(ring_id, 2.0) * 0.5;
	float seg_u = fract((angle / TAU + 0.5) * segs + ang_shift);
	float ang_grout = 1.0 - smoothstep(0.012, 0.042, min(seg_u, 1.0 - seg_u));
	float tile_hash = hash21(vec2(ring_id, floor((angle / TAU + 0.5) * segs + ang_shift)));

	// Her karoya hafif el boyaması ton farkı
	tile_base *= (0.91 + 0.18 * tile_hash);
	tile_base *= (0.92 + 0.16 * fine);

	float grout = max(radial_grout, ang_grout) * smoothstep(3.8, 4.8, r);
	vec3 col = mix(tile_base, grout_color.rgb, grout * 0.78);

	// Dış bölgelerde ve derzlerde yumuşak stilize yosun lekeleri
	float moss_mask = smoothstep(0.56, 0.78, fbm(xz * 0.28 + vec2(4.2, -3.1))) * smoothstep(9.0, 21.0, r);
	col = mix(col, moss_color.rgb * (0.8 + 0.4 * fine), moss_mask * (0.35 + grout * 0.5));

	// Bronz kolezyum savaş halkaları (4.5m merkez, 14.2m orta halka, 22.8m dış halka)
	float ring_center = 1.0 - smoothstep(0.18, 0.34, abs(r - 4.5));
	float ring_mid = 1.0 - smoothstep(0.16, 0.30, abs(r - 14.2));
	float ring_outer = 1.0 - smoothstep(0.24, 0.44, abs(r - 22.8));
	float bronze_mask = max(ring_center, max(ring_mid, ring_outer));

	// 8 radyal bronz yol çizgisi
	float spoke_ang = abs(sin(angle * 4.0));
	float spoke_mask = (1.0 - smoothstep(0.012, 0.028, spoke_ang * (r / 12.0))) * smoothstep(4.5, 5.2, r) * (1.0 - smoothstep(22.2, 23.0, r));
	bronze_mask = max(bronze_mask, spoke_mask * 0.72);

	col = mix(col, bronze_color.rgb * (0.85 + 0.25 * fine), bronze_mask);

	// Merkezde nabız gibi parlayan güneş rünü halkası
	float rune_wave = 0.5 + 0.5 * sin(angle * 16.0 - TIME * 1.2);
	float center_rune = (1.0 - smoothstep(0.06, 0.18, abs(r - 3.65))) * (0.45 + 0.55 * rune_wave);
	float inner_sun = (1.0 - smoothstep(0.8, 1.35, r)) * (0.55 + 0.45 * sin(TIME * 2.2));

	// 4 sütunun (9.5, 9.5) ve duvarların çevresinde yapay ortam gölgesi (contact AO)
	vec2 ap = abs(xz);
	float pillar_dist = length(ap - vec2(9.5, 9.5));
	float pillar_ao = smoothstep(1.3, 3.6, pillar_dist);
	float wall_ao = 1.0 - smoothstep(arena_radius - 3.2, arena_radius, r) * 0.55;
	col *= mix(0.52, 1.0, pillar_ao) * wall_ao;

	// 4 doğma kapısı önünde hafif kırmızı büyü parıltısı
	float north_d = length(xz - vec2(0.0, -22.2));
	float south_d = length(xz - vec2(0.0, 22.2));
	float east_d = length(xz - vec2(22.2, 0.0));
	float west_d = length(xz - vec2(-22.2, 0.0));
	float gate_glow = 1.0 - smoothstep(1.2, 5.2, min(min(north_d, south_d), min(east_d, west_d)));

	ALBEDO = col;
	METALLIC = bronze_mask * 0.45;
	ROUGHNESS = mix(0.84, 0.42, bronze_mask);
	EMISSION = rune_glow.rgb * (center_rune * 0.65 + inner_sun * 0.35) + vec3(0.95, 0.22, 0.12) * gate_glow * (0.35 + 0.12 * sin(TIME * 3.0));
}
