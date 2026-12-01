shader_type canvas_item;
// The Shapeshift animation (see ShiftCone.gd). The sprite dematerializes pixel by pixel: whole texels blink out in random
// order, never moved or bent, while a front climbs from the feet. Below the front the character's pixels live on a few
// twisting strands that spiral around it and thin out into the air above. `progress` 0 draws the sprite untouched,
// 1 only strands. Playing progress backwards rains the strands down and pixels settle into the new form from the top.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Share of pixels that are drawn; the rest blink out at random, so a sprite fades by pixels instead of smoothly.
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// The middle of the character's feet, in the sprite's own coordinates.
uniform vec2 anchor = vec2(0.0);
uniform float half_width = 8.0;
uniform float body_height = 16.0;
// How high the strands reach above the feet.
uniform float strand_height = 24.0;
// The sprite's quad in its own coordinates (x, y, width, height). Set by ShiftCone every frame.
uniform vec4 rect = vec4(0.0, 0.0, 16.0, 16.0);
// -1 when the sprite is drawn mirrored.
uniform float flip = 1.0;
// How tightly the strands wind (radians per pixel of height), how fast they turn, and 1 to climb or -1 to descend.
uniform float twist = 0.4;
uniform float spin = 7.0;
uniform float spin_direction = 1.0;

const int STRANDS = 3;

varying vec2 local_pos;
varying vec2 world_pos;
varying vec2 axis_x;
varying vec2 axis_y;
varying vec4 tint;
varying flat vec2 feet_world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// The sprite's texel at a world offset from the fragment, whole and unfiltered. Transparent outside the sprite's own quad.
vec4 texel_at(sampler2D tex, vec2 uv, vec2 texel_size, vec2 sprite_pos, mat2 axes, vec2 world_delta) {
	vec2 local_delta = abs(determinant(axes)) > 0.0001 ? inverse(axes) * world_delta : world_delta;
	vec2 source = rect.xy + floor(sprite_pos + local_delta - rect.xy) + 0.5;
	vec2 inside = step(rect.xy, source) * step(source, rect.xy + rect.zw);
	vec4 color = texture(tex, uv + vec2(flip, 1.0) * (source - sprite_pos) * texel_size);
	color.a *= inside.x * inside.y;
	return color;
}

void vertex() {
	tint = COLOR;
	feet_world = (MODEL_MATRIX * vec4(anchor, 0.0, 1.0)).xy;
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	axis_x = MODEL_MATRIX[0].xy;
	axis_y = MODEL_MATRIX[1].xy;
}

void fragment() {
	vec2 feet = floor(feet_world);
	float d = floor(world_pos.x) - feet.x + 0.5;
	float h = feet.y - floor(world_pos.y) - 0.5;
	float hn = clamp(h / strand_height, 0.0, 1.0);
	mat2 axes = mat2(axis_x, axis_y);

	float band = max(body_height * 0.35, 3.0);
	float front = progress * (strand_height + band);
	float t = clamp((front - max(h, 0.0)) / band, 0.0, 1.0);
	float pixel_hash = hash(vec2(d, h));

	// The character itself, in place and untouched, except that pixels blink out (and flash white just before).
	vec4 color = texture(TEXTURE, UV);
	float gone = step(pixel_hash, t) * step(0.0001, t);
	float spark = (1.0 - gone) * step(0.0001, t) * step(pixel_hash, t + 0.15);
	color.rgb = mix(color.rgb, vec3(1.0), 0.75 * spark);
	color.a *= 1.0 - gone;

	// The strands: each is a one pixel wide helix, drawn in the colors of random pixels of the character.
	float reach = step(0.0, h) * step(h, min(front, strand_height));
	if (reach > 0.0) {
		float radius = half_width * (0.6 - 0.35 * hn) + 0.5;
		float best_depth = -2.0;
		int best = -1;
		for (int n = 0; n < STRANDS; n++) {
			float angle = float(n) * 6.2831853 / float(STRANDS) + h * twist - TIME * spin * spin_direction;
			float x_a = radius * sin(angle - twist * 0.5);
			float x_b = radius * sin(angle + twist * 0.5);
			float low = min(x_a, x_b);
			float high = min(max(x_a, x_b), low + 2.0);
			float depth = cos(angle);
			if (d + 1.0 > low && d - 1.0 < high && depth > best_depth) {
				best_depth = depth;
				best = n;
			}
		}
		float thinning = step(smoothstep(0.7, 1.0, hn), hash(vec2(d, h) + 9.0));
		if (best >= 0 && thinning > 0.0) {
			vec4 strand = vec4(0.0);
			float flicker = floor(TIME * 12.0);
			for (int k = 0; k < 3; k++) {
				if (strand.a > 0.5) {
					break;
				}
				float pick = hash(vec2(d, h) + vec2(float(k) * 7.1 + float(best) * 3.3 + flicker, flicker));
				float source_x = floor((pick * 2.0 - 1.0) * half_width) + 0.5;
				float source_y = floor(clamp(hn * body_height + (pick - 0.5) * 4.0, 0.0, body_height - 1.0)) + 0.5;
				vec2 world_delta = vec2(feet.x + source_x, feet.y - source_y) - world_pos;
				strand = texel_at(TEXTURE, UV, TEXTURE_PIXEL_SIZE, local_pos, axes, world_delta);
			}
			if (strand.a > 0.5) {
				float lum = dot(strand.rgb, vec3(0.299, 0.587, 0.114));
				float gray = clamp(0.1 + hn * 1.1, 0.0, 1.0);
				strand.rgb = mix(strand.rgb, vec3(lum * 1.15 + 0.06), gray);
				strand.rgb *= 0.65 + 0.35 * step(0.0, best_depth);
				color = strand;
			}
		}
	}

	color.a *= step(hash(vec2(d, h) + 23.0), alpha);
	COLOR = color * tint;
}
