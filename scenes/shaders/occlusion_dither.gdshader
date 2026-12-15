// Kamerayla kahraman arasına giren objeyi "delikli" (ekran desenli) saydamlaştırır (issue #64).
// OcclusionFader ve ScatterLayer, solan objeye geçici olarak bu malzemeyi verir.
// Neden yarı saydam (alpha) değil: kayalar üst üste birçok katmandan oluşuyor; alpha'da
// katmanlar birikip yine opak görünür. Burada her katman aynı ekran pikselini atar, kaç
// katman olursa olsun aynı delikler açık kalır. Obje derinlik yazmaya devam eder, böylece
// kahramanın mavi silüeti (hero_silhouette) solan objenin üstünde de görünür.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform float roughness_value = 0.9;
// 0 = opak, 1 = tamamen görünmez. Her obje için ayrı (instance uniform).
instance uniform float fade = 0.0;

void fragment() {
	// 4x4 Bayer deseni: ekranın her pikseli için sabit bir eşik.
	const float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	int x = int(FRAGCOORD.x) % 4;
	int y = int(FRAGCOORD.y) % 4;
	float threshold = (bayer[y * 4 + x] + 0.5) / 16.0;
	if (fade > threshold) {
		discard;
	}
	vec4 c = albedo_color;
	if (use_texture) {
		c *= texture(albedo_texture, UV);
	}
	ALBEDO = c.rgb;
	ROUGHNESS = roughness_value;
}
