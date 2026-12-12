shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform float phase = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform bool ripple = false;

void vertex() {
	if (!ripple) {
		float wave = sin(UV.y * 28.0 - phase * 12.0) * 0.00045;
		VERTEX.x += wave;
		VERTEX.z += wave * 0.45;
	}
}

void fragment() {
	float streak = 0.5 + 0.5 * sin(UV.y * 29.0 - phase * 12.0);
	ALBEDO = mix(vec3(0.50, 0.69, 0.71), vec3(0.80, 0.90, 0.91), streak * 0.45);
	ROUGHNESS = 0.12;
	SPECULAR = 0.45;
	ALPHA = amount * (0.18 + streak * 0.15) * (ripple ? 0.65 : 1.0);
}
