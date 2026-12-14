shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// Kolezyum sancakları için rüzgârda yumuşak dalgalanma shader'ı.

uniform vec4 banner_color : source_color = vec4(0.58, 0.14, 0.12, 1.0);
uniform vec4 trim_color : source_color = vec4(0.85, 0.62, 0.24, 1.0);
uniform float wave_speed = 2.6;
uniform float wave_strength = 0.16;

void vertex() {
	float hang = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wave_speed + VERTEX.x * 2.5 + hang * 4.5) * wave_strength * hang;
	VERTEX.z += wave;
}

void fragment() {
	float border = step(0.88, abs(UV.x * 2.0 - 1.0)) + step(0.9, UV.y);
	float stripe = 1.0 - smoothstep(0.06, 0.09, abs(UV.x - 0.5));
	float diamond = 1.0 - smoothstep(0.16, 0.20, abs(UV.x - 0.5) + abs(UV.y - 0.42));
	float gold = clamp(max(border, max(stripe * 0.35, diamond)), 0.0, 1.0);

	ALBEDO = mix(banner_color.rgb, trim_color.rgb, gold);
	METALLIC = gold * 0.45;
	ROUGHNESS = mix(0.75, 0.35, gold);
}
