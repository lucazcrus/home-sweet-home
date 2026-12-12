shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float phase_seconds = 0.0;
uniform float volume_height = 5.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rain_color : source_color = vec4(0.68, 0.74, 0.80, 0.32);

varying float life_fade;
varying float variation;

void vertex() {
	// Explicit application-owned phase: no TIME, particle simulation or CPU
	// instance uploads. Integer quarter speeds wrap seamlessly after 256 s.
	float speed = 1.0 + floor(INSTANCE_CUSTOM.y * 4.0) * 0.25;
	float life = fract(INSTANCE_CUSTOM.x - phase_seconds * speed);
	float height = volume_height - 0.32;
	VERTEX.y *= mix(0.75, 1.25, INSTANCE_CUSTOM.z);
	VERTEX.x += VERTEX.y * 0.10;
	VERTEX.x += 0.025 * sin(phase_seconds * 1.57079632679 + INSTANCE_CUSTOM.x * 6.28318530718);
	VERTEX.z += 0.015 * cos(phase_seconds * 1.57079632679 + INSTANCE_CUSTOM.x * 6.28318530718);
	VERTEX.y += (life - 0.5) * height;
	life_fade = smoothstep(0.0, 0.06, life) * (1.0 - smoothstep(0.94, 1.0, life));
	variation = mix(0.65, 1.0, INSTANCE_CUSTOM.w);
}

void fragment() {
	float side = 1.0 - smoothstep(0.0, 0.5, abs(UV.x - 0.5));
	float length_fade = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.72, 1.0, UV.y));
	ALBEDO = rain_color.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = rain_color.a * amount * side * length_fade * life_fade * variation;
}
