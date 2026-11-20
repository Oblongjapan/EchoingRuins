shader_type canvas_item;
// Paints the card's shape in a see-through, flickering color, filled from the top down to `progress` (0 to 1).
// Used for the shift button feedback: a quick flash on a tap, a slow fill while it is held.

uniform vec4 fill_color : source_color = vec4(0.9137255, 0.9372549, 0.9254902, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// How see-through the fill is at its dimmest and brightest.
uniform float min_opacity : hint_range(0.0, 1.0) = 0.2;
uniform float max_opacity : hint_range(0.0, 1.0) = 0.7;
uniform float flicker_rate = 24.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float shape = texture(TEXTURE, UV).a;
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	float tick = floor(TIME * flicker_rate);
	// Every pixel flickers on its own, and the pixels along the fill's leading edge always glow brightest.
	float flicker = hash(pixel + vec2(tick * 1.7, tick * 0.3));
	float edge = step(UV.y, progress) - step(UV.y + 1.5 * TEXTURE_PIXEL_SIZE.y, progress);
	float opacity = mix(min_opacity, max_opacity, flicker);
	opacity = max(opacity, edge * 0.9);
	COLOR = vec4(fill_color.rgb, shape * step(UV.y, progress) * opacity * alpha);
}
