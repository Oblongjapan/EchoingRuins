shader_type canvas_item;
// Looping preview of a saved Time Shift recording: every part (character, sword, shields, projectiles) keeps its
// own look but is cut across the same few horizontal planes in the world. The slices slide sideways and
// flicker, with a one pixel gap at each cut.

uniform float rate = 10.0;
// Largest sideways slide of a slice, in pixels.
uniform float max_shift = 3.0;
uniform vec3 tint : source_color = vec3(0.45, 1.0, 0.9);
// The part's rectangle in its texture sheet, in pixels (x, y, width, height). Set by RecordingEcho every frame.
uniform vec4 region_px = vec4(0.0, 0.0, 16.0, 16.0);
// World-space top and height of the character's body, which the cut planes are spread over.
uniform float plane_top = 0.0;
uniform float plane_height = 16.0;
// -1 when the part is drawn mirrored, so slices slide the same way in the world.
uniform float flip = 1.0;
// Fades the whole character in and out (cutscenes).
uniform float fade : hint_range(0.0, 1.0) = 1.0;

varying vec2 world_pos;
varying vec2 axis_x;
varying vec2 axis_y;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	axis_x = MODEL_MATRIX[0].xy;
	axis_y = MODEL_MATRIX[1].xy;
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	float step_time = floor(TIME * rate);
	float height = (world_pos.y - plane_top) / plane_height;

	// Three cut planes wandering around fixed heights make four slices.
	float cut_a = 0.24 + (hash(vec2(step_time, 1.0)) - 0.5) * 0.12;
	float cut_b = 0.5 + (hash(vec2(step_time, 2.0)) - 0.5) * 0.12;
	float cut_c = 0.74 + (hash(vec2(step_time, 3.0)) - 0.5) * 0.12;
	float slice = step(cut_a, height) + step(cut_b, height) + step(cut_c, height);

	// Each slice slides a whole number of pixels, or stays put some of the time.
	float slide = floor((hash(vec2(slice, step_time)) - 0.5) * 2.0 * max_shift + 0.5);
	slide *= step(0.3, hash(vec2(slice, step_time + 11.0)));

	float half_row = 0.5 / plane_height;
	float cut_gap = max(step(abs(height - cut_a), half_row), max(step(abs(height - cut_b), half_row), step(abs(height - cut_c), half_row)));

	// The slide is sideways in the world, so turn it into the part's own (possibly rotated) texture axes.
	mat2 axes = mat2(axis_x, axis_y);
	vec2 world_slide = vec2(slide * flip, 0.0);
	vec2 local_slide = abs(determinant(axes)) > 0.0001 ? inverse(axes) * world_slide : world_slide;

	vec2 source = floor(pixel) + 0.5 - round(local_slide);
	vec2 inside_axes = step(region_px.xy, source) * step(source, region_px.xy + region_px.zw);
	vec4 color = texture(TEXTURE, source * TEXTURE_PIXEL_SIZE);
	color.rgb = mix(color.rgb, tint, 0.15 * step(0.5, abs(slide)));
	color.a *= inside_axes.x * inside_axes.y * (1.0 - cut_gap) * 0.9 * fade;
	COLOR = color;
}
