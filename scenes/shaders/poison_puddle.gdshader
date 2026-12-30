shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// Zehirli birikinti (PoisonPuddle): mat, koyu leke. Dolan işaretten (telegraph.gdshader) renksiz de ayrılsın diye
// parlak kenarı, halkası ve dolması yoktur; içinde kabarcıklar ağır ağır şişer.
// TIME bilerek kullanılmaz: durdurma menüsünde birikinti donar.

uniform float radius = 2.0; // metre
uniform float age = 0.0; // saniye
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec4 pool_color : source_color = vec4(0.13, 0.33, 0.05, 0.86);
uniform vec4 bubble_color : source_color = vec4(0.5, 0.74, 0.2, 0.95);
uniform float bubble_size = 0.62; // metre: kabarcıkların aralığı
uniform float view_bias = 0.2; // metre: rampa kırıklarında zeminin altında kalmasın

varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	local = VERTEX.xz;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - view_bias / max(length(view.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float angle = atan(local.y, local.x);
	// Kıyı girintilidir ama hiçbir yerde gerçek sınırı aşmaz.
	float shore = radius * (0.95 + 0.03 * sin(angle * 5.0 + 0.7) + 0.02 * sin(angle * 11.0));
	float border = shore - length(local);
	if (border < 0.0) {
		discard;
	}
	vec2 grid = local / bubble_size;
	vec2 cell = floor(grid);
	float seed = hash(cell);
	vec2 center = vec2(0.3) + 0.4 * vec2(hash(cell + 7.0), hash(cell + 19.0));
	float swell = fract(age * 0.45 + seed);
	float size = 0.28 * swell * step(0.35, seed);
	float bubble = 1.0 - smoothstep(size * 0.75, size + 0.01, length(fract(grid) - center));
	bubble *= 1.0 - smoothstep(0.85, 1.0, swell);
	ALBEDO = mix(pool_color.rgb, bubble_color.rgb, bubble);
	ALPHA = mix(pool_color.a, bubble_color.a, bubble) * smoothstep(0.0, 0.18, border) * opacity;
}
