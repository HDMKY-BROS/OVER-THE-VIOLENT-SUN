shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// Düşmanın yerdeki saldırı işareti (Telegraph): çizgi ya da daire.
// Oyuncu büyüleri (spell_zone) ışık ekler ve döner; bu koyu ve sabittir, böylece ayırt edilir.
// TIME bilerek kullanılmaz: durdurma menüsünde işaret tamamen donar.

uniform int shape = 0; // Telegraph.Shape: 0 daire, 1 çizgi
uniform vec2 size = vec2(2.0); // metre
uniform int pattern = 0; // Telegraph.Pattern: 0 yok, 1 ok, 2 halka
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0; // vuruş anı parlaması
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec4 fill_color : source_color = vec4(0.34, 0.0, 0.02, 0.8);
uniform vec4 edge_color : source_color = vec4(1.0, 0.24, 0.12, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.36; // daha dolmamış kısım
uniform float edge_width = 0.2; // metre
uniform float front_width = 0.2; // metre
uniform float arrow_spacing = 1.4; // metre
uniform float ring_spacing = 0.9; // metre

uniform float view_bias = 0.25; // metre: rampa kırıklarında zeminin altında kalmasın

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
	// Ekrandaki yeri değişmeden kameraya biraz yaklaşır.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - view_bias / max(length(view.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float border; // en yakın kenara uzaklık, içeride artı
	float travelled; // dolmanın başladığı yerden uzaklık
	float reach; // dolmanın bittiği uzaklık
	if (shape == 0) {
		reach = size.x * 0.5;
		travelled = length(local);
		border = reach - travelled;
	} else {
		// Çizgi düşmandan (+Z ucu) ileriye (-Z) dolar.
		reach = size.y;
		travelled = size.y * 0.5 - local.y;
		border = min(size.x * 0.5 - abs(local.x), size.y * 0.5 - abs(local.y));
	}
	if (border < 0.0) {
		discard;
	}
	float front = progress * reach;
	float filled = step(travelled, front);
	float edge = 1.0 - smoothstep(edge_width * 0.7, edge_width, border);
	float front_line = filled * smoothstep(front - front_width, front, travelled) * step(0.001, progress);
	float bright = clamp(max(edge, front_line * 0.85), 0.0, 1.0);
	if (pattern == 1) {
		// İleriyi gösteren oklar.
		bright = max(bright, step(fract((travelled + abs(local.x)) / arrow_spacing), 0.22) * 0.75);
	} else if (pattern == 2) {
		bright = max(bright, step(fract(travelled / ring_spacing), 0.14) * 0.6);
	}

	vec3 color = mix(fill_color.rgb, edge_color.rgb, bright);
	float alpha = mix(mix(base_alpha, fill_color.a, filled), edge_color.a, bright);
	ALBEDO = mix(color, vec3(1.0, 0.85, 0.7), flash * 0.7);
	ALPHA = clamp(alpha + flash * 0.3, 0.0, 1.0) * opacity;
}
