shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture;
uniform sampler2D noise_tx : repeat_enable;

uniform vec4 key_color : source_color = vec4(0.0, 1.0, 0.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.0065, 0.0065, 0.0065, 1.0);
uniform vec4 shadow_color2 : source_color = vec4(0.0, 0.0, 0.0, 1.0);

uniform float mask_range = 0.1;

uniform float distort_amnt = 0.021;
uniform float distort_scale = 3.718;
uniform float distort_speed = 0.029;

uniform float step_point = 0.5;

const vec2 unit_vec = vec2(1.0);

float mask_match(vec4 a, vec4 b) {
	return length(abs(a - b));
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// noise-driven distortion
	vec2 noise_uv = fract(uv * distort_scale + vec2(TIME * distort_speed));

	vec2 noise_sample = texture(noise_tx, noise_uv).xy;

	vec2 distort_vec = (noise_sample * 2.0 - 1.0) * distort_amnt;

	vec4 screen_distorted = texture(screen_tex, uv - distort_vec);
	vec4 screen_normal = texture(screen_tex, uv);

	// second noise layer (your shadow variation idea)
	vec2 noise_sample2 = texture(noise_tx, noise_uv + distort_vec * 2.0).xy;

	// chroma mask checks
	float dist1 = mask_match(key_color, screen_distorted);
	float dist2 = mask_match(key_color, screen_normal);

	bool hit_distorted = dist1 < mask_range;
	bool hit_normal = dist2 < mask_range;

	if (hit_distorted) {
		COLOR = mix(shadow_color, shadow_color2, step(step_point, noise_sample2.x));
	}
	else if (hit_normal) {
		COLOR = shadow_color;
	}
	else {
		COLOR = screen_normal;
	}
}