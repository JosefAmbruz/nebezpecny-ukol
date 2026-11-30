shader_type canvas_item;

uniform float dim : hint_range(0.0, 1.0) = 0.72;

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	float gray = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * dim;
	COLOR = vec4(vec3(gray), tex.a);
}
