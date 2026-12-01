shader_type canvas_item;
// The Shapeshift animation (see ShiftCone.gd). Every sprite of a character is bent around one cone standing on the
// character's feet: the pixels of a row wrap around the cone, rows climb it and lose their color on the way up.
// `progress` 0 draws the sprite untouched, 1 a full cone. A front rises from the feet as progress grows; below it
// the sprite is the cone, above it the sprite is untouched. Playing progress backwards pours a form down the cone.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// World position of the middle of the character's feet.
uniform vec2 anchor = vec2(0.0);
uniform float half_width = 8.0;
uniform float body_height = 16.0;
uniform float cone_height = 24.0;
// The sprite's quad in its own coordinates (x, y, width, height). Set by ShiftCone every frame.
uniform vec4 rect = vec4(0.0, 0.0, 16.0, 16.0);
// -1 when the sprite is drawn mirrored.
uniform float flip = 1.0;
// How many half turns the cone twists over its height, and how fast it spins.
uniform float twist = 3.0;
uniform float spin = 6.0;

varying vec2 local_pos;
varying vec2 world_pos;
varying vec2 axis_x;
varying vec2 axis_y;

varying vec4 tint;

void vertex() {
	tint = COLOR;
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	axis_x = MODEL_MATRIX[0].xy;
	axis_y = MODEL_MATRIX[1].xy;
}

void fragment() {
	float d = world_pos.x - anchor.x;
	float h = anchor.y - world_pos.y;
	float soft = cone_height * 0.25;
	float front = progress * (cone_height + soft);
	float m = smoothstep(0.0, soft, front - max(h, 0.0));
	float hn = clamp(h / cone_height, 0.0, 1.0);
	float radius = half_width * (1.0 - hn);

	// Where this pixel comes from: sideways it wraps around the cone, vertically the rows climb it.
	float around = asin(clamp(d / max(radius, 0.001), -1.0, 1.0)) * 0.63662;
	float turn = hn * twist + TIME * spin * 0.1;
	float wrapped = mod(around + turn + 1.0, 2.0) - 1.0;
	float source_x = mix(d, wrapped * half_width, m);
	float source_h = mix(h, hn * body_height, m);

	vec2 world_delta = vec2(source_x - d, h - source_h);
	mat2 axes = mat2(axis_x, axis_y);
	vec2 local_delta = abs(determinant(axes)) > 0.0001 ? inverse(axes) * world_delta : world_delta;
	vec2 source = rect.xy + floor(local_pos + local_delta - rect.xy) + 0.5;
	vec2 inside = step(rect.xy, source) * step(source, rect.xy + rect.zw);
	vec4 color = texture(TEXTURE, UV + vec2(flip, 1.0) * (source - local_pos) * TEXTURE_PIXEL_SIZE);

	float gray = m * clamp(0.1 + hn * 1.2, 0.0, 1.0);
	float lum = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	color.rgb = mix(color.rgb, vec3(lum * 1.15 + 0.06), gray);
	float cut = step(abs(d), mix(half_width * 2.5, radius, smoothstep(0.0, 0.35, m)));
	float tip = 1.0 - smoothstep(0.85, 1.0, hn) * m;
	color.a *= inside.x * inside.y * cut * tip * alpha;
	COLOR = color * tint;
}
