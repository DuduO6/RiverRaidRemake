shader_type canvas_item;
render_mode unshaded;

uniform vec2 longitudinal_axis = vec2(0.0, 1.0);
uniform float foam_speed : hint_range(0.0, 8.0) = 2.0;
uniform float foam_opacity : hint_range(0.0, 1.0) = 0.32;

float foam_mask(vec3 color) {
	float neutral_brightness = min(min(color.r, color.g), color.b);
	return smoothstep(0.68, 0.94, neutral_brightness);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float pixel_step = floor(TIME * foam_speed);
	vec2 offset = longitudinal_axis * pixel_step * TEXTURE_PIXEL_SIZE;
	vec4 moving = texture(TEXTURE, UV + offset);
	float moving_foam = foam_mask(moving.rgb) * foam_opacity;
	vec3 color = mix(base.rgb, moving.rgb, moving_foam);
	COLOR = vec4(color, base.a) * COLOR;
}
