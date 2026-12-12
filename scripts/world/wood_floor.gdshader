shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A finish on the existing floor, never another slab or collider. The plank
// module is a visual finish estimate, independent of the measured house plan.
uniform vec4 wood_color : source_color = vec4(0.588, 0.447, 0.325, 1.0);
uniform sampler2D wood_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float plank_width_m = 0.16;
uniform float plank_length_m = 1.28;
uniform float joint_m = 0.0012;
varying vec2 world_floor;

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 coverage_integral(vec2 coordinate, vec2 width) {
	return floor(coordinate) * width + min(fract(coordinate), width);
}

void vertex() {
	world_floor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - vec2(0.15);
}

void fragment() {
	vec2 module = vec2(plank_width_m, plank_length_m);
	vec2 cell = world_floor / module;
	float row = floor(cell.x);
	cell.y += mod(row, 3.0) / 3.0;
	vec2 footprint = max(fwidth(world_floor) / module, vec2(0.00001));
	vec2 joint = vec2(joint_m) / module;
	vec2 phase = cell + joint * 0.5;
	vec2 edge = clamp((coverage_integral(phase + footprint * 0.5, joint)
		- coverage_integral(phase - footprint * 0.5, joint)) / footprint, 0.0, 1.0);
	float gap = 1.0 - (1.0 - edge.x) * (1.0 - edge.y);
	vec2 grain_uv = vec2(world_floor.x / 0.48, world_floor.y / 1.6);
	float grain = texture(wood_map, grain_uv).r;
	float tone = (variation(floor(cell)) - 0.5) * 0.08;
	vec3 finish = wood_color.rgb * (0.72 + 0.30 * grain + tone);
	ALBEDO = mix(finish, wood_color.rgb * 0.58, gap);
	NORMAL_MAP = texture(wood_normal, grain_uv).rgb;
	NORMAL_MAP_DEPTH = 0.18 * (1.0 - gap);
	ROUGHNESS = mix(0.64 + tone * 0.25, 0.85, gap);
	SPECULAR = 0.28;
}
