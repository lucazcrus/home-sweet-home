shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform vec4 fabric_color : source_color = vec4(0.890, 0.867, 0.812, 1.0);
uniform float opening : hint_range(0.0, 1.0) = 0.72;
uniform float side = -1.0;
uniform float half_width = 1.38;
uniform float stack_width = 0.34;
uniform float drop = 4.325;
uniform float pleats = 10.0;

const float TAU_VALUE = 6.28318530718;
const float PI_VALUE = 3.14159265359;

void vertex() {
	float panel_width = mix(half_width, stack_width, opening);
	// Approximately conserve a 2.03 m strip as its projected span closes from
	// 1.38 m to 0.34 m. The gathered fabric no longer doubles its fold depth.
	float amplitude = 0.035 + 0.023326 * opening - 0.008721 * opening * opening;
	float u_sine = sin(UV.x * PI_VALUE);
	float u_cosine = cos(UV.x * PI_VALUE);
	float v_sine = sin(UV.y * PI_VALUE);
	float v_cosine = cos(UV.y * PI_VALUE);
	float phase = UV.x * TAU_VALUE * pleats + 0.18 * u_sine * v_sine;
	float phase_u = TAU_VALUE * pleats + 0.18 * PI_VALUE * u_cosine * v_sine;
	float phase_v = 0.18 * PI_VALUE * u_sine * v_cosine;
	float drape = 0.009 * (1.0 - opening);
	float edge_t = clamp(UV.x / 0.05, 0.0, 1.0);
	float edge_return = 0.018 * (1.0 - smoothstep(0.0, 0.05, UV.x));
	float edge_derivative = UV.x < 0.05 ? -0.018 * 6.0 * edge_t * (1.0 - edge_t) / 0.05 : 0.0;
	float header_t = clamp(UV.y / 0.028, 0.0, 1.0);
	float hem_t = clamp((UV.y - 0.972) / 0.028, 0.0, 1.0);
	float edging = 0.0015 * sin(PI_VALUE * header_t) + 0.0025 * sin(PI_VALUE * hem_t);
	float edging_v = UV.y < 0.028 ? 0.0015 * PI_VALUE * cos(PI_VALUE * header_t) / 0.028 : 0.0;
	edging_v += UV.y > 0.972 ? 0.0025 * PI_VALUE * cos(PI_VALUE * hem_t) / 0.028 : 0.0;
	VERTEX.x = side * (half_width - UV.x * panel_width - drape * u_sine * UV.y * UV.y);
	VERTEX.y = -UV.y * drop;
	VERTEX.z = sin(phase) * amplitude + 0.004 * u_sine * v_sine + edge_return + edging;
	vec3 tangent_u = vec3(-side * (panel_width + drape * PI_VALUE * u_cosine * UV.y * UV.y), 0.0,
		cos(phase) * amplitude * phase_u + 0.004 * PI_VALUE * u_cosine * v_sine + edge_derivative);
	vec3 tangent_v = vec3(-side * drape * u_sine * 2.0 * UV.y, -drop,
		cos(phase) * amplitude * phase_v + 0.004 * PI_VALUE * u_sine * v_cosine + edging_v);
	NORMAL = normalize(cross(tangent_u, tangent_v) * -side);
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
	float header = 1.0 - smoothstep(0.020, 0.028, UV.y);
	float bottom_hem = smoothstep(0.972, 0.986, UV.y);
	float side_hem = 1.0 - smoothstep(0.006, 0.014, min(UV.x, 1.0 - UV.x));
	float hem = max(max(header * 0.065, bottom_hem * 0.038), side_hem * 0.028);
	ALBEDO = fabric_color.rgb * (1.0 + weave * 0.018 + yarn * 0.004 - hem);
	ROUGHNESS = clamp(0.91 + weave * 0.020, 0.87, 0.95);
	SPECULAR = 0.16;
	// Keep the cloth opaque (stable sorting/shadows) with modest backlit linen
	// response. No view-independent emission or always-running cloth simulation.
	BACKLIGHT = fabric_color.rgb * 0.11;
}
