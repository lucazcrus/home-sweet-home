shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The original house used a 0.90 m porcelain module. The finish follows world
// metres, with a filtered 1.8 mm joint rather than another set of floor boxes.
uniform vec4 tile_color : source_color = vec4(0.847, 0.824, 0.773, 1.0);
uniform vec4 grout_color : source_color = vec4(0.70, 0.68, 0.63, 1.0);
uniform float module_m = 0.90;
uniform float joint_m = 0.0018;
uniform vec2 grid_origin = vec2(6.35, 12.85);
varying vec2 floor_position;

float tile_variation(vec2 tile) {
	return fract(sin(dot(tile, vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 joint_integral(vec2 coordinate, float width) {
	return floor(coordinate) * width + min(fract(coordinate), vec2(width));
}

void vertex() {
	floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tiled = (floor_position - grid_origin) / module_m;
	vec2 footprint_m = max(fwidth(floor_position), vec2(0.0001));
	vec2 footprint = footprint_m / module_m;
	float joint = joint_m / module_m;
	vec2 phase = tiled + joint * 0.5;
	// Analytic pixel coverage keeps the physical joint 1.8 mm wide, even when
	// it becomes smaller than a pixel. A soft edge alone would grow at distance.
	vec2 joints = clamp((joint_integral(phase + footprint * 0.5, joint)
		- joint_integral(phase - footprint * 0.5, joint)) / footprint, 0.0, 1.0);
	float grout = 1.0 - (1.0 - joints.x) * (1.0 - joints.y);
	float tone = (tile_variation(floor(tiled)) - 0.5) * 0.025;
	float mineral = sin(floor_position.x * 6.1 + sin(floor_position.y * 2.7))
		* sin(floor_position.y * 7.6 + floor_position.x * 1.9) * 0.004;
	float detail = 1.0 - smoothstep(0.0012, 0.004, max(footprint_m.x, footprint_m.y));
	float grain = (tile_variation(floor(floor_position * 700.0)) - 0.5) * detail * 0.006;
	ALBEDO = mix(tile_color.rgb * (1.0 + tone + mineral + grain), grout_color.rgb, grout);
	ROUGHNESS = mix(0.58 + tone * 0.35, 0.86, grout);
	SPECULAR = 0.28;
}
