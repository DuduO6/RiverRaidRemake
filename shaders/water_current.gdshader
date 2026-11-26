shader_type canvas_item;
render_mode unshaded;

uniform float current_intensity : hint_range(0.0, 2.0) = 0.65;
uniform float animation_speed : hint_range(0.0, 20.0) = 5.0;
uniform float wave_frequency : hint_range(0.25, 4.0) = 1.0;
uniform float detail_opacity : hint_range(0.0, 0.5) = 0.16;

void fragment() {
	float pixel_step = floor(TIME * animation_speed) * current_intensity;
	vec2 flow_offset = vec2(0.0, pixel_step) * TEXTURE_PIXEL_SIZE;
	vec4 base = texture(TEXTURE, UV + flow_offset);
	float wave = sin((UV.y * wave_frequency + TIME * 0.12) * 6.2831853);
	vec2 detail_offset = vec2(
		wave * TEXTURE_PIXEL_SIZE.x * 2.0,
		-flow_offset.y * 0.45
	);
	vec4 detail = texture(TEXTURE, UV + detail_offset);
	vec3 surface = mix(base.rgb, detail.rgb, detail_opacity);
	COLOR = vec4(surface, base.a) * COLOR;
}
