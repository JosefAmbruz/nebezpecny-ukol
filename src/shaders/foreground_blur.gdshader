shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(0.04, 0.035, 0.08, 0.92);
uniform float blur_radius : hint_range(0.0, 0.04) = 0.009;
uniform vec2 aspect_scale = vec2(0.5625, 1.0); // 9/16 kompenzace pro 16:9 texturu

void fragment() {
	vec2 r = blur_radius * aspect_scale;
	float a = texture(albedo_texture, UV).a * 0.16;

	// Vnitřní prstenec (8 vzorků)
	vec2 r1 = r * 0.5;
	a += texture(albedo_texture, UV + vec2( r1.x,  0.0 )).a * 0.065;
	a += texture(albedo_texture, UV + vec2(-r1.x,  0.0 )).a * 0.065;
	a += texture(albedo_texture, UV + vec2( 0.0 ,  r1.y)).a * 0.065;
	a += texture(albedo_texture, UV + vec2( 0.0 , -r1.y)).a * 0.065;
	a += texture(albedo_texture, UV + vec2( r1.x,  r1.y) * 0.7071).a * 0.065;
	a += texture(albedo_texture, UV + vec2(-r1.x,  r1.y) * 0.7071).a * 0.065;
	a += texture(albedo_texture, UV + vec2( r1.x, -r1.y) * 0.7071).a * 0.065;
	a += texture(albedo_texture, UV + vec2(-r1.x, -r1.y) * 0.7071).a * 0.065;

	// Vnější prstenec (8 vzorků)
	a += texture(albedo_texture, UV + vec2( r.x,  0.0)).a * 0.04;
	a += texture(albedo_texture, UV + vec2(-r.x,  0.0)).a * 0.04;
	a += texture(albedo_texture, UV + vec2( 0.0,  r.y)).a * 0.04;
	a += texture(albedo_texture, UV + vec2( 0.0, -r.y)).a * 0.04;
	a += texture(albedo_texture, UV + vec2( r.x,  r.y) * 0.7071).a * 0.04;
	a += texture(albedo_texture, UV + vec2(-r.x,  r.y) * 0.7071).a * 0.04;
	a += texture(albedo_texture, UV + vec2( r.x, -r.y) * 0.7071).a * 0.04;
	a += texture(albedo_texture, UV + vec2(-r.x, -r.y) * 0.7071).a * 0.04;

	ALBEDO = tint_color.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * tint_color.a;
}
