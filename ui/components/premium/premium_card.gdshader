shader_type canvas_item;

// One pass: rounded-rect gradient fill, two light spots, diagonal rays, neon border with inner glow, soft outer glow.
uniform vec2 rect_size = vec2(100.0);
uniform float glow_size = 0.0;
uniform float radius = 40.0;
uniform float border_width = 3.0;
uniform vec4 fill_a : source_color = vec4(0.08, 0.1, 0.18, 1.0);
uniform vec4 fill_b : source_color = vec4(0.08, 0.1, 0.18, 1.0);
uniform float gradient_angle = 0.0;
uniform vec4 border_a : source_color = vec4(0.2, 0.23, 0.38, 1.0);
uniform vec4 border_b : source_color = vec4(0.2, 0.23, 0.38, 1.0);
uniform vec4 glow_color : source_color = vec4(0.0);
uniform vec4 spot_a : source_color = vec4(0.0);
uniform vec3 spot_a_geo = vec3(0.0, 1.0, 0.6);
uniform vec4 spot_b : source_color = vec4(0.0);
uniform vec3 spot_b_geo = vec3(1.0, 0.0, 0.6);
uniform float rays = 0.0;
uniform float inner_glow = 0.35;
uniform float top_highlight = 0.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 over(vec4 top, vec4 bottom) {
	float a = top.a + bottom.a * (1.0 - top.a);
	vec3 c = (top.rgb * top.a + bottom.rgb * bottom.a * (1.0 - top.a)) / max(a, 0.0001);
	return vec4(c, a);
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	float d = rounded_box(local - half_size, half_size, radius);
	vec2 uv = local / rect_size;
	vec2 aspect = vec2(rect_size.x / max(rect_size.y, 1.0), 1.0);
	vec2 dir = vec2(cos(gradient_angle), sin(gradient_angle));
	float t = clamp(dot(uv - 0.5, dir) + 0.5, 0.0, 1.0);
	vec3 fill = mix(fill_a.rgb, fill_b.rgb, t);
	float sa = 1.0 - smoothstep(0.0, spot_a_geo.z, length((uv - spot_a_geo.xy) * aspect));
	float sb = 1.0 - smoothstep(0.0, spot_b_geo.z, length((uv - spot_b_geo.xy) * aspect));
	fill += spot_a.rgb * spot_a.a * sa * sa + spot_b.rgb * spot_b.a * sb * sb;
	if (rays > 0.0) {
		float stripe = sin((local.x * 0.9 + local.y * 1.6) / rect_size.y * 9.0);
		fill += vec3(0.75, 0.55, 1.0) * rays * smoothstep(0.55, 1.0, stripe) * (1.0 - uv.y * 0.7);
	}
	vec4 border = mix(border_a, border_b, clamp(uv.x * 0.7 + (1.0 - uv.y) * 0.3, 0.0, 1.0));
	float inside = clamp(0.5 - d, 0.0, 1.0);
	float depth = max(-d, 0.0);
	fill += border.rgb * border.a * inner_glow * exp(-depth / max(border_width * 4.0, 1.0));
	fill += vec3(1.0) * top_highlight * exp(-depth / 6.0) * smoothstep(0.6, 0.0, uv.y);
	vec4 result = vec4(fill, fill_a.a * inside);
	float ring = clamp(border_width * 0.5 + 0.5 - abs(d + border_width * 0.5), 0.0, 1.0);
	result = over(vec4(border.rgb, border.a * ring), result);
	if (glow_size > 0.0 && d > 0.0) {
		float g = 1.0 - clamp(d / glow_size, 0.0, 1.0);
		result = over(result, vec4(glow_color.rgb, glow_color.a * g * g));
	}
	COLOR = result;
}
