shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform vec4 fabric_color : source_color = vec4(0.898, 0.867, 0.804, 1.0);
uniform float opening : hint_range(0.0, 1.0) = 0.72;
uniform float side = -1.0;
uniform float half_width = 1.55;
uniform float stack_width = 0.28;
uniform float drop = 4.29;

const float TAU_VALUE = 6.28318530718;
const float PI_VALUE = 3.14159265359;
const float PLEATS = 12.0;

void vertex() {
	float panel_width = mix(half_width, stack_width, opening);
	float amplitude = mix(0.038, 0.088, opening);
	float phase = UV.x * TAU_VALUE * PLEATS;
	float flare = 0.8 + 0.2 * UV.y;
	float soft_wave = 0.009 * sin(UV.x * PI_VALUE) * sin(UV.y * PI_VALUE);
	VERTEX.x = side * (half_width - UV.x * panel_width);
	VERTEX.y = -UV.y * drop;
	VERTEX.z = sin(phase) * amplitude * flare + soft_wave;
	float dx_du = -side * panel_width;
	float dz_du = cos(phase) * TAU_VALUE * PLEATS * amplitude * flare;
	dz_du += 0.009 * PI_VALUE * cos(UV.x * PI_VALUE) * sin(UV.y * PI_VALUE);
	float dz_dv = sin(phase) * amplitude * 0.2;
	dz_dv += 0.009 * PI_VALUE * sin(UV.x * PI_VALUE) * cos(UV.y * PI_VALUE);
	NORMAL = normalize(vec3(dz_du / dx_du, -dz_dv / drop, -1.0));
}

void fragment() {
	// Subpixel weave fades away, avoiding shimmer when viewing the whole house.
	vec2 weave_uv = UV * vec2(1100.0, 3100.0);
	float footprint = max(fwidth(weave_uv.x), fwidth(weave_uv.y));
	float detail = 1.0 - smoothstep(0.18, 0.5, footprint);
	float warp = sin(weave_uv.x * TAU_VALUE);
	float weft = sin(weave_uv.y * TAU_VALUE);
	float weave = (warp * 0.55 + weft * 0.45 + warp * weft * 0.2) * detail;
	float yarn = sin(UV.x * 93.0 + sin(UV.y * 19.0)) * sin(UV.y * 157.0);
	float header = 1.0 - smoothstep(0.016, 0.035, UV.y);
	float bottom_hem = smoothstep(0.983, 0.990, UV.y);
	float side_hem = 1.0 - smoothstep(0.006, 0.014, min(UV.x, 1.0 - UV.x));
	float hem = max(max(header * 0.065, bottom_hem * 0.038), side_hem * 0.028);
	ALBEDO = fabric_color.rgb * (1.0 + weave * 0.025 + yarn * 0.008 - hem);
	ROUGHNESS = clamp(0.88 + weave * 0.035, 0.80, 0.95);
	SPECULAR = 0.22;
	BACKLIGHT = fabric_color.rgb * 0.07;
}
