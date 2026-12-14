shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Kolezyum doğma kapıları için dönen enerji girdabı shader'ı.

uniform vec4 core_color : source_color = vec4(1.0, 0.35, 0.12, 1.0);
uniform vec4 rim_color : source_color = vec4(0.75, 0.08, 0.18, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);

	float swirl = sin(a * 5.0 - r * 9.0 + TIME * 4.5) * 0.5 + 0.5;
	float rings = sin(r * 14.0 - TIME * 5.0) * 0.5 + 0.5;
	float mask = 1.0 - smoothstep(0.65, 1.02, r);
	float center_hot = 1.0 - smoothstep(0.0, 0.45, r);

	vec3 col = mix(rim_color.rgb, core_color.rgb, clamp(swirl * 0.65 + center_hot * 0.7, 0.0, 1.0));
	col += vec3(1.0, 0.85, 0.5) * center_hot * 0.55;

	ALBEDO = col;
	ALPHA = clamp(mask * (0.45 + 0.35 * swirl + 0.25 * rings), 0.0, 0.95);
}
