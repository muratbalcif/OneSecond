shader_type canvas_item;

// Stadium light rays + soft colour pools; animated only through `motion` (0 when reduced motion is on).
uniform vec2 rect_size = vec2(1080.0, 2340.0);
uniform vec4 top_color : source_color = vec4(0.09, 0.07, 0.2, 1.0);
uniform vec4 mid_color : source_color = vec4(0.04, 0.05, 0.11, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.03, 0.04, 0.09, 1.0);
uniform vec4 ray_left : source_color = vec4(0.55, 0.26, 1.0, 1.0);
uniform vec4 ray_right : source_color = vec4(0.28, 0.55, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.13, 0.9, 0.94, 1.0);
uniform vec4 magenta : source_color = vec4(0.85, 0.27, 0.94, 1.0);
uniform float ray_strength = 0.35;
uniform float ray_reach = 0.45;
uniform float motion = 1.0;
uniform float particles = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * rect_size / rect_size.x;
	float h = rect_size.y / rect_size.x;
	vec3 col = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, 0.35, uv.y));
	col = mix(col, bottom_color.rgb, smoothstep(0.35, 1.0, uv.y));
	float sway = sin(TIME * 0.25) * 0.04 * motion;
	vec2 left_src = vec2(-0.05, -0.08);
	vec2 right_src = vec2(1.05, -0.08);
	vec2 dl = p - left_src;
	vec2 dr = p - right_src;
	float al = atan(dl.y, dl.x);
	float ar = atan(dr.y, -dr.x);
	float beams_l = pow(max(sin(al * 11.0 + sway * 6.0), 0.0), 6.0) + 0.6 * pow(max(sin(al * 5.0 + 1.3), 0.0), 8.0);
	float beams_r = pow(max(sin(ar * 11.0 - sway * 6.0 + 0.7), 0.0), 6.0) + 0.6 * pow(max(sin(ar * 5.0 + 2.1), 0.0), 8.0);
	float fade_l = exp(-length(dl) / (ray_reach * h)) ;
	float fade_r = exp(-length(dr) / (ray_reach * h));
	col += ray_left.rgb * beams_l * fade_l * ray_strength;
	col += ray_right.rgb * beams_r * fade_r * ray_strength;
	col += ray_left.rgb * 0.22 * exp(-length(p - vec2(0.15, 0.02 * h)) * 3.0) * ray_strength * 2.0;
	col += ray_right.rgb * 0.18 * exp(-length(p - vec2(0.9, 0.03 * h)) * 3.0) * ray_strength * 2.0;
	col += accent.rgb * 0.05 * exp(-length(p - vec2(0.5 + sway, 0.04 * h)) * 4.0);
	col += magenta.rgb * 0.05 * exp(-length(p - vec2(0.95, 0.55 * h)) * 2.5);
	col += ray_left.rgb * 0.04 * exp(-length(p - vec2(0.05, 0.75 * h)) * 2.5);
	if (particles > 0.0) {
		vec2 cell = floor(uv * vec2(18.0, 18.0 * h));
		vec2 local = fract(uv * vec2(18.0, 18.0 * h)) - 0.5;
		float r = hash(cell);
		vec2 offset = vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5;
		float twinkle = 0.6 + 0.4 * sin(TIME * motion * (0.5 + r) + r * 6.28);
		float dot_mask = step(0.9, r) * smoothstep(0.06, 0.0, length(local - offset * 0.6));
		col += vec3(0.7, 0.8, 1.0) * dot_mask * 0.35 * twinkle * particles * (1.0 - uv.y * 0.6);
	}
	COLOR = vec4(col, 1.0);
}
