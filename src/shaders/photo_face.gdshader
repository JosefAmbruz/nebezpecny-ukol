shader_type spatial;
render_mode unshaded;

// Reálná fotka obalená kolem kulaté hlavy, střed fotky je vždy na přední straně.
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_disable;
// Kolik stupňů obvodu hlavy fotka obalí (360 = celá koule).
uniform float wrap_degrees : hint_range(90.0, 360.0) = 280.0;
// Výřez fotky, který se na hlavu natáhne (obličej od čela po bradu).
uniform vec2 crop_min = vec2(0.0, 0.03);
uniform vec2 crop_max = vec2(1.0, 0.98);

// UV souřadnice u přední strany hlavy (kam patří střed obličeje).
const float FRONT_U = 0.491;

void fragment() {
	// Roztažení kolem přední strany, ne od zátylku -> obličej zůstane vepředu při jakémkoli obalení
	vec2 uv = vec2((UV.x - FRONT_U) * 360.0 / wrap_degrees + 0.5, UV.y);
	vec2 photo_uv = mix(crop_min, crop_max, uv);
	ALBEDO = texture(photo, clamp(photo_uv, vec2(0.0), vec2(1.0))).rgb;
}
