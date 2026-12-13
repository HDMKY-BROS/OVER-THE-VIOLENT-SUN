// Ana menü gökyüzü: koyu obsidyen-kızıl degrade + yavaş dönen, nefes alan tutulma güneşi.
// Sadece görüntüdür. main_menu.gd'de sky_texture atanırsa bu çizim yerine o görsel gösterilir.
shader_type canvas_item;

uniform sampler2D sky_texture : source_color, filter_linear;
uniform bool use_sky_texture = false;

uniform vec4 top_color : source_color = vec4(0.035, 0.02, 0.035, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.20, 0.05, 0.03, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.55, 0.16, 1.0);
// Güneşin ekrandaki yeri (0-1) ve yarıçapı (ekran yüksekliğine oranla).
uniform vec2 sun_center = vec2(0.66, 0.30);
uniform float sun_radius = 0.10;
// Işınların dönüş hızı (tur / saniye).
uniform float ray_turn_speed = 0.02;
uniform float star_density = 0.996;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	if (use_sky_texture) {
		COLOR = texture(sky_texture, UV);
	} else {
		// En-boy oranı: güneş ekran geniş olsa da yuvarlak kalsın.
		float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec3 col = mix(top_color.rgb, bottom_color.rgb, smoothstep(0.0, 1.0, UV.y));

		// Yıldızlar: üstte daha çok, hafif yanıp sönen.
		vec2 cell = floor(UV * vec2(aspect, 1.0) * 140.0);
		float h = hash(cell);
		float star = step(star_density, h) * (0.5 + 0.5 * sin(TIME * 1.7 + h * 40.0));
		col += vec3(1.0, 0.85, 0.7) * star * 0.55 * (1.0 - UV.y);

		vec2 p = (UV - sun_center) * vec2(aspect, 1.0);
		float d = length(p);
		float ang = atan(p.y, p.x) + TIME * ray_turn_speed * 6.2831853;
		float pulse = 0.88 + 0.12 * sin(TIME * 1.4);
		float outside = max(d - sun_radius, 0.0);

		// Parlak çember (korona), dış parıltı ve dönen ışınlar.
		float ring = exp(-pow((d - sun_radius) / 0.010, 2.0));
		float glow = exp(-outside * 9.0) * step(sun_radius, d);
		float rays = pow(max(sin(ang * 12.0), 0.0), 10.0) + 0.6 * pow(max(sin(ang * 7.0 + 1.3), 0.0), 14.0);
		rays *= exp(-outside * 14.0) * step(sun_radius, d);

		col += sun_color.rgb * (ring * 1.6 + glow * 0.55 + rays * 0.9) * pulse;
		// Güneşin ortası tutulma gibi kapkara.
		float core = 1.0 - smoothstep(sun_radius - 0.006, sun_radius, d);
		col = mix(col, vec3(0.012, 0.0, 0.0), core);

		COLOR = vec4(col, 1.0);
	}
}
