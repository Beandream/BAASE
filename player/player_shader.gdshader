shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float fade_start : hint_range(0.1, 10.0) = 1.5; // Fully visible beyond this distance
uniform float fade_end : hint_range(0.0, 5.0) = 1.5;    // Completely hidden below this distance

// 4x4 Bayer matrix for ordered screen-door dithering
float bayer4x4(vec2 pos) {
	int x = int(mod(pos.x, 4.0));
	int y = int(mod(pos.y, 4.0));
	int index = y * 4 + x;
	const float matrix[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return matrix[index];
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV) * albedo_color;
	ALBEDO = tex.rgb;

	// Distance from camera (origin in view space) to fragment
	float cam_dist = length(VERTEX);
	float fade = smoothstep(fade_end, fade_start, cam_dist);

	// Discard pixels against the Bayer pattern based on distance
	float threshold = bayer4x4(FRAGCOORD.xy);
	ALPHA = fade;
	ALPHA_SCISSOR_THRESHOLD = threshold;
}
