shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// Yere tıklama göstergesi (ClickIndicator3D). Tek kare yüzeye üç farklı efekt çizer.
// mode: 0 hareket, 1 saldırı-hareket, 2 düşman hedef kilidi. progress: 0 başlangıç, 1 bitiş.

uniform int mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 main_color : source_color = vec4(0.49, 0.91, 0.98, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.87, 0.6, 1.0);

// Kenarı yumuşatılmış dolgu: d < 0 içerisi.
float fill(float d) {
	float aa = max(fwidth(d), 0.001);
	return 1.0 - smoothstep(-aa, aa, d);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float close_in = 1.0 - pow(1.0 - progress, 3.0);
	float fade = 1.0 - smoothstep(0.55, 1.0, progress);

	// Dört yönü tek yöne katla: q.x merkezden uzaklık, q.y yana kayma.
	// Hareket okları köşelerde, saldırı işaretleri eksenlerde durur.
	vec2 d = mode == 0 ? vec2(p.x + p.y, p.x - p.y) * 0.70711 : p;
	vec2 q = abs(d.x) > abs(d.y) ? vec2(abs(d.x), d.y) : vec2(abs(d.y), d.x);
	float side = abs(q.y);

	float shape = 0.0;
	float accent = 0.0;
	if (mode == 0) {
		float tip = mix(0.68, 0.24, close_in);
		shape = fill(max(abs(q.x - tip - side) - 0.075, side - 0.2));
		float ring_r = mix(0.05, 0.6, close_in);
		accent = fill(abs(r - ring_r) - 0.022) * (1.0 - progress) * 0.9;
	} else if (mode == 1) {
		float tip = mix(0.62, 0.14, close_in);
		shape = fill(max(side - (q.x - tip) * 0.38, q.x - tip - 0.34));
		accent = exp(-r * r * 40.0) * smoothstep(0.25, 0.5, progress) * 1.2;
	} else {
		float ring_r = mix(0.92, 0.62, close_in);
		shape = fill(max(abs(r - ring_r) - 0.05, 0.2 - side));
		shape = max(shape, fill(max(side - (q.x - ring_r + 0.2) * 0.45, q.x - ring_r - 0.05)));
		accent = fill(r - ring_r) * 0.22 * (1.0 - progress);
	}

	accent = clamp(accent, 0.0, 1.0);
	ALBEDO = mix(main_color.rgb, accent_color.rgb, accent * (1.0 - shape));
	ALPHA = max(shape, accent) * fade;
}
