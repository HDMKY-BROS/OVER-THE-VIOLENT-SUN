shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// Boss'un yön halkası (BossVisual): önde kırmızı kalkan yayı, arkada altın zayıf yay.

uniform float front_degrees = 120.0;
uniform float back_degrees = 120.0;
uniform bool all_weak = false;
uniform vec4 front_color : source_color = vec4(0.85, 0.1, 0.12, 0.9);
uniform vec4 weak_color : source_color = vec4(1.0, 0.8, 0.15, 1.0);
uniform float view_bias = 1.2; // metre: rampada zeminin altında kalmasın

varying vec2 local;

void vertex() {
	local = UV * 2.0 - 1.0;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - view_bias / max(length(view.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float r = length(local);
	// Düşmanın önü -Z: 0 derece ön, 180 derece arka.
	float angle = degrees(acos(clamp(-local.y / max(r, 0.001), -1.0, 1.0)));
	bool is_front = angle <= front_degrees * 0.5;
	bool is_back = angle >= 180.0 - back_degrees * 0.5;
	float inner = (is_back || all_weak) ? 0.8 : 0.88;
	if (r > 0.98 || r < inner || !(is_front || is_back || all_weak)) {
		discard;
	}
	vec4 color = (is_back || all_weak) ? weak_color : front_color;
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
