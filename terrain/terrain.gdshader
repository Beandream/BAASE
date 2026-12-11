shader_type spatial;

uniform vec3 top_color : source_color = vec3(0.20, 0.70, 0.25);
uniform vec3 side_color : source_color = vec3(0.45, 0.35, 0.25);
uniform vec3 bottom_color : source_color = vec3(0.45, 0.45, 0.45);
uniform float slope_threshold : hint_range(0.0, 1.0) = 0.7;
uniform float bottom_slope_threshold : hint_range(0.0, 1.0) = 0.3;

uniform float blend_softness : hint_range(0.01, 0.5) = 0.1;

void fragment() {
	// Convert view-space NORMAL to world space
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	
	float upness = dot(world_normal, vec3(0.0, 1.0, 0.0));
	
	float top_mask = smoothstep(slope_threshold - blend_softness, slope_threshold + blend_softness, upness);
	float bottom_mask = smoothstep(bottom_slope_threshold - blend_softness, bottom_slope_threshold + blend_softness, -upness);
	
	vec3 color = mix(side_color, top_color, top_mask);
	ALBEDO = mix(color, bottom_color, bottom_mask);
}
