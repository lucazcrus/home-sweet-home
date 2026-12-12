shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D reflection_image : filter_linear, repeat_disable;
uniform bool linear_texture = true;
uniform vec3 plane_center;
uniform vec3 plane_right;
uniform vec3 plane_up;
uniform vec2 plane_size;
uniform vec2 image_scale = vec2(1.0);
varying vec3 world_position;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec3 offset = world_position - plane_center;
    vec2 uv = vec2(dot(offset, plane_right) / plane_size.x,
                   -dot(offset, plane_up) / plane_size.y) * image_scale + vec2(0.5);
    vec3 reflected = texture(reflection_image, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
    if (!linear_texture && !OUTPUT_IS_SRGB) {
        reflected = mix(reflected / 12.92, pow((reflected + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), reflected));
    }
    ALBEDO = reflected * vec3(0.94, 0.96, 0.95);
}
