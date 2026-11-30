shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(0.95, 0.22, 0.22, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec4 out_col = mix(tex, vec4(flash_color.rgb, tex.a), flash_amount);
	COLOR = out_col;
}
