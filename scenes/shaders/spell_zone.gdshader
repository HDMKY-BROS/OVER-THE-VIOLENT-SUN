shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// LoL tarzı dönen rün halkalı alan büyüsü ve hedefleme göstergesi shader'ı.

uniform vec4 zone_color : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform float fill_progress : hint_range(0.0, 1.0) = 1.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.85;
uniform float spin_speed = 1.4;
uniform float pulse_speed = 4.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	float angle = atan(p.y, p.x);
	// Dış keskin halka + dönen rün çentikleri
	float outer_ring = smoothstep(0.88, 0.96, r) * (1.0 - smoothstep(0.97, 1.0, r));
	float rune_notch = 0.5 + 0.5 * sin(angle * 12.0 + TIME * spin_speed * 2.0);
	float inner_ring = smoothstep(0.68, 0.74, r) * (1.0 - smoothstep(0.76, 0.82, r)) * (0.4 + 0.6 * rune_notch);

	// Gecikmeli büyüler için merkezden dışa büyüyen dolum dalgası
	float fill_mask = 1.0 - smoothstep(max(fill_progress - 0.05, 0.0), fill_progress + 0.01, r);
	float fill_edge = smoothstep(max(fill_progress - 0.08, 0.0), fill_progress, r) * fill_mask;

	float radial_glow = pow(r, 1.8) * 0.35 + 0.12;
	float pulse = 0.88 + 0.12 * sin(TIME * pulse_speed);

	float alpha = (outer_ring * 1.15 + inner_ring * 0.65 + fill_mask * radial_glow + fill_edge * 0.7) * opacity * pulse;
	vec3 col = zone_color.rgb * (1.1 + outer_ring * 0.6 + fill_edge * 0.7);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
