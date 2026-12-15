// Kahraman bir objenin arkasında kalınca düz mavi silüet (issue #64).
// Kahramanın meshlerine material_overlay olarak verilir (Player._apply_hero_silhouette).
// Derinlik testi kapalı çizilir; sahnenin derinlik dokusunda kahramanın önünde bir şey
// varsa o piksel mavi boyanır, yoksa atılır. Kahramanın kendi kolu gövdesinin arkasında
// kalınca mavi görünmesin diye engel en az min_gap metre önde olmalı. Ayrıca silüet sadece
// OcclusionFader kahramanın arkada kaldığını bulunca açılır (strength); açık alanda kapalı.
// Soldurulan objeler (occlusion_dither) derinlik yazmaya devam eder, silüet onlarda da görünür.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 silhouette_color : source_color = vec4(0.25, 0.55, 1.0, 0.85);
uniform float min_gap = 0.9;
// 0 = kapalı, 1 = açık. Player.set_silhouette_active yumuşakça değiştirir.
uniform float strength = 0.0;

void fragment() {
	if (strength <= 0.001) {
		discard;
	}
	float depth = texture(depth_texture, SCREEN_UV).r;
	// Godot 4.3+ (Forward+): NDC z doğrudan derinlik değeridir.
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_dist = -view.z / view.w;
	float frag_dist = -VERTEX.z;
	if (frag_dist - scene_dist < min_gap) {
		discard;
	}
	ALBEDO = silhouette_color.rgb;
	ALPHA = silhouette_color.a * strength;
}
