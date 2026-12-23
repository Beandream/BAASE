shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.12, 0.18, 0.34);
uniform vec3 horizon_color : source_color = vec3(0.83, 0.40, 0.34);
uniform vec3 sunset_glow_color : source_color = vec3(1.0, 0.50, 0.30);
uniform vec3 cloud_shadow_color : source_color = vec3(0.34, 0.25, 0.36);
uniform vec3 cloud_light_color : source_color = vec3(1.0, 0.72, 0.52);

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);

	float lower = mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x);
	float upper = mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x);
	return mix(lower, upper, local.y);
}

float cloud_noise(vec2 point) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		sum += value_noise(point) * amplitude;
		point = point * 2.03 + vec2(13.7, 7.1);
		amplitude *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float sky_gradient = smoothstep(-0.12, 0.78, direction.y);
	vec3 sky_color = mix(horizon_color, zenith_color, sky_gradient);

	float warm_glow = exp(-max(direction.y, 0.0) * 5.0);
	warm_glow *= 1.0 - smoothstep(0.34, 0.72, direction.y);
	sky_color = mix(sky_color, sunset_glow_color, warm_glow * 0.56);

	vec2 cloud_uv = direction.xz / max(direction.y + 0.62, 0.22);
	cloud_uv.x *= 0.72;
	cloud_uv = cloud_uv * 3.2 + vec2(TIME * 0.008, TIME * 0.002);
	float broad_clouds = cloud_noise(cloud_uv);
	float small_clouds = cloud_noise(cloud_uv * 2.5 + vec2(8.3, 17.1));
	float cloud_shape = broad_clouds + (small_clouds - 0.5) * 0.18;
	float cloud_coverage = smoothstep(0.48, 0.67, cloud_shape);
	float cloud_band = smoothstep(-0.045, 0.075, direction.y);
	cloud_band *= 1.0 - smoothstep(0.34, 0.52, direction.y);
	float cloud_mask = cloud_coverage * cloud_band * 0.88;

	float cloud_warmth = 1.0 - smoothstep(0.02, 0.4, direction.y);
	vec3 cloud_color = mix(cloud_shadow_color, cloud_light_color, cloud_warmth);
	vec3 upper_sky = mix(sky_color, cloud_color, cloud_mask);

	vec2 lower_cloud_uv = direction.xz / max(0.58 - direction.y, 0.3);
	lower_cloud_uv = lower_cloud_uv * 8.0 + vec2(-TIME * 0.005, TIME * 0.003);
	float lower_broad_clouds = cloud_noise(lower_cloud_uv);
	float lower_detail_clouds = cloud_noise(lower_cloud_uv * 2.2 + vec2(21.4, 5.6));
	float lower_cloud_shape = lower_broad_clouds + (lower_detail_clouds - 0.5) * 0.16;
	float lower_coverage = smoothstep(0.45, 0.64, lower_cloud_shape);
	float below_horizon = 1.0 - smoothstep(-0.3, -0.015, direction.y);
	float lower_cloud_mask = lower_coverage * below_horizon * 0.92;

	float lower_cloud_warmth = smoothstep(-1.0, -0.06, direction.y);
	vec3 lower_cloud_color = mix(vec3(0.23, 0.27, 0.4), vec3(0.82, 0.52, 0.49), lower_cloud_warmth);
	COLOR = mix(upper_sky, lower_cloud_color, lower_cloud_mask);
}
