shader_type canvas_item;

uniform float corruption_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.5, 8.0) = 2.6;
uniform vec4 dark_color : source_color = vec4(0.03, 0.025, 0.04, 0.72);
uniform vec4 crimson_color : source_color = vec4(0.72, 0.08, 0.11, 0.85);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.0));
	float edge = smoothstep(0.32, 0.78, dist);
	float pulse = 0.55 + 0.45 * sin(TIME * pulse_speed + UV.x * 6.0 + UV.y * 4.0);
	float c_mask = edge * corruption_intensity * (0.65 + 0.35 * pulse);
	vec4 base = mix(vec4(0.0), dark_color, edge * 0.55);
	COLOR = mix(base, crimson_color, clamp(c_mask, 0.0, 0.9));
}
