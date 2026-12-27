shader_type spatial;
// Yere yayılan duman (GroundSmoke). Duman seviyesindeki tek yüzeyden bakılır: alttaki nokta ne
// kadar derindeyse o kadar örtülür. Baş seçilir, ayaklar ve yer silikleşir.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dust_color : source_color = vec3(0.6, 0.55, 0.48);
uniform float density = 1.0;
uniform float front = 0.0;
uniform float reach = 40.0;
uniform float dense_part = 0.72;
uniform float height = 3.4;
// Yerdeki (height kadar derindeki) en yoğun örtme.
uniform float thickness = 2.3;

varying vec3 world_vertex;

void vertex() {
	world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	vec3 ground = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	// Üs, yeri kapatırken başları açık bırakır: karakterler siluet gibi seçilir.
	float below = pow(clamp((world_vertex.y - ground.y) / height, 0.0, 1.1), 1.6);

	// Yüzeyle zeminin ortasından okunur: kamera kayınca duman yere yapışık durmaz.
	vec2 at = mix(world_vertex, ground, 0.5).xz;
	vec2 away = at - NODE_POSITION_WORLD.xz;
	vec2 outward = normalize(away + vec2(0.001));
	float big = texture(noise, at * 0.021 - outward * TIME * 0.006).r;
	float small = texture(noise, at * 0.067 + vec2(TIME * 0.011, -TIME * 0.008)).r;
	float cloud = big * 0.65 + small * 0.35;

	// Yayılan ve kenarda seyrelen ön, düzensiz kenarlı.
	float edge = min(front, reach);
	float spread = 1.0 - smoothstep(edge * dense_part, edge + 0.01, length(away) + (cloud - 0.5) * 9.0);
	// Dağılırken ince yerler önce açılır.
	float left = smoothstep(1.0 - density * 1.35, 1.35 - density * 1.35, cloud) * smoothstep(0.0, 0.25, density);
	float amount = thickness * below * spread * left * mix(0.72, 1.25, cloud);
	// Kamera dumanın içinden yükselirken yüzey birden belirmesin.
	float near_camera = smoothstep(1.0, 7.0, length(VERTEX));

	ALBEDO = dust_color * mix(0.72, 1.12, small * 0.6 + big * 0.4);
	ALPHA = (1.0 - exp(-amount)) * near_camera;
}
