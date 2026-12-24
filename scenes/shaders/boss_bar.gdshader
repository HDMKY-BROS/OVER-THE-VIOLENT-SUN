shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// Boss'un büyü / sersemleme çubuğu (BossVisual). Hep kameraya bakar.

uniform vec4 color : source_color = vec4(1.0);
uniform float ratio : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	bool is_border = UV.x < 0.015 || UV.x > 0.985 || UV.y < 0.16 || UV.y > 0.84;
	bool is_full = !is_border && UV.x <= ratio;
	ALBEDO = is_full ? color.rgb : vec3(0.03, 0.03, 0.05);
	ALPHA = is_full ? 1.0 : 0.85;
}
