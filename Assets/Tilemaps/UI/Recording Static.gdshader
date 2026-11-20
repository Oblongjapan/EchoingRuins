shader_type canvas_item;
// Flickering TV static with the odd glitched row, drawn over a character icon in the HUD.

uniform vec2 cells = vec2(7.0, 6.0);
uniform float rate = 14.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float step_time = floor(TIME * rate);
	vec2 cell = floor(UV * cells);
	float speck = step(0.62, hash(cell + vec2(step_time * 1.37, step_time * 0.71)));
	float glitch_row = step(0.82, hash(vec2(cell.y, step_time * 3.1)));
	vec3 noise_color = vec3(step(0.5, hash(cell + step_time * 2.3)) * 0.9 + 0.05);
	vec3 glitch_color = mix(vec3(0.0, 1.0, 0.9), vec3(1.0, 0.1, 0.7), step(0.5, hash(vec2(step_time, cell.y))));
	COLOR = vec4(mix(noise_color, glitch_color, glitch_row), max(speck * 0.55, glitch_row * 0.7));
}
