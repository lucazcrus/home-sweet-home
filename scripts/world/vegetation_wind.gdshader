shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Narrow opaque/double-sided material contract verified against the actual
// imported plants. Unsupported source features keep their original material.
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_base_map = false;
uniform bool has_normal_map = false;
uniform bool use_vertex_color = false;
uniform bool vertex_color_srgb = false;
uniform float surface_roughness = 0.8;
uniform float surface_metallic = 0.0;
uniform float surface_specular = 0.5;
uniform float normal_strength = 1.0;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);

uniform float wind_phase = 0.0;
uniform float wind_strength = 0.0;
uniform float wind_amplitude = 0.018;
uniform float wind_seed = 0.0;
uniform float anchor_height = 0.25;
uniform float bend_height = 1.0;
uniform vec2 wind_direction = vec2(0.94, 0.34);
uniform bool front_palms = false;

// An analytic weight and gradient keep stems rooted and transform the normal
// and tangent frame with the bend. No time uniform means a paused pose freezes.
float bend_weight(vec3 position, out vec3 gradient) {
    float distance_from_root;
    float span;
    vec3 direction_from_root;
    if (front_palms && position.y > 1.25) {
        // Exact crown positions from the two original palms. Their rigid trunks
        // stay intact; each frond/rachis remains pinned at either crown.
        vec3 a = position - vec3(7.9516, 2.12, 22.5);
        vec3 b = position - vec3(8.9496, 1.72, 22.18);
        vec3 delta = dot(a, a) < dot(b, b) ? a : b;
        float radius = length(delta);
        distance_from_root = radius - 0.04;
        span = 1.45;
        direction_from_root = delta / max(radius, 0.0001);
    } else {
        distance_from_root = position.y - anchor_height;
        span = bend_height;
        direction_from_root = vec3(0.0, 1.0, 0.0);
    }
    float t = clamp(distance_from_root / span, 0.0, 1.0);
    gradient = direction_from_root * (6.0 * t * (1.0 - t) / span);
    return t * t * (3.0 - 2.0 * t);
}

void vertex() {
    UV = UV * uv_scale + uv_offset;
    if (vertex_color_srgb && !OUTPUT_IS_SRGB) {
        COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
    }
    if (wind_strength > 0.0) {
        mat3 basis = mat3(MODEL_MATRIX);
        mat3 inverse_basis = transpose(basis); // Only rigid authored transforms bind.
        vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
        vec3 gradient;
        float weight = bend_weight(world_position, gradient);
        float phase = wind_phase + wind_seed;
        float wave = 0.72 * sin(phase) + 0.28 * sin(phase * 2.0 + 0.7);
        vec3 displacement = vec3(wind_direction.x, 0.0, wind_direction.y) * (wave * wind_amplitude * wind_strength);
        VERTEX += inverse_basis * (displacement * weight);

        // Inverse transpose of I + displacement * gradient^T, without a full
        // per-vertex inverse. Tangents follow the same Jacobian as the surface.
        vec3 world_normal = basis * NORMAL;
        world_normal -= gradient * dot(displacement, world_normal) / (1.0 + dot(gradient, displacement));
        NORMAL = normalize(inverse_basis * world_normal);
        vec3 world_tangent = basis * TANGENT;
        vec3 world_binormal = basis * BINORMAL;
        if (dot(world_tangent, world_tangent) > 0.00001) {
            TANGENT = normalize(inverse_basis * (world_tangent + displacement * dot(gradient, world_tangent)));
        }
        if (dot(world_binormal, world_binormal) > 0.00001) {
            BINORMAL = normalize(inverse_basis * (world_binormal + displacement * dot(gradient, world_binormal)));
        }
    }
}

void fragment() {
    vec3 color = base_color.rgb;
    // Scalar legacy leaves must never sample an anisotropic fallback white map.
    if (has_base_map) {
        color *= texture(base_map, UV).rgb;
    }
    if (use_vertex_color) {
        color *= COLOR.rgb;
    }
    ALBEDO = color;
    ROUGHNESS = surface_roughness;
    METALLIC = surface_metallic;
    SPECULAR = surface_specular;
    if (has_normal_map) {
        NORMAL_MAP = texture(normal_map, UV).rgb;
        NORMAL_MAP_DEPTH = normal_strength;
    }
}
