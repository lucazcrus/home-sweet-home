shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// A self-contained ambient screen. The controller advances this uniform only
// while switched on and visible; it deliberately does not use shader TIME.
uniform float power : hint_range(0.0, 1.0) = 0.0;
uniform float elapsed = 0.0;
uniform vec4 dark_glass : source_color = vec4(0.018, 0.025, 0.035, 1.0);

void fragment() {
    vec2 p = UV;
    vec2 rounded = abs(p - vec2(0.5)) - vec2(0.495, 0.492);
    if (length(max(rounded, vec2(0.0))) > 0.006) {
        discard;
    }
    float drift = elapsed * 0.055;
    float wave = sin(p.x * 4.6 + drift) * 0.085 + sin(p.x * 8.8 - drift * 0.7) * 0.018;
    float ridge = p.y + wave;
    vec3 sky = mix(vec3(0.021, 0.073, 0.114), vec3(0.14, 0.33, 0.35), smoothstep(0.0, 1.0, p.y));
    vec3 coast = mix(vec3(0.025, 0.15, 0.20), vec3(0.36, 0.43, 0.33), smoothstep(0.36, 0.85, ridge));
    vec3 scene = mix(sky, coast, smoothstep(0.45, 0.60, ridge));
    float sun = 1.0 - smoothstep(0.050, 0.057, length((p - vec2(0.74, 0.30)) * vec2(1.69, 1.0)));
    scene = mix(scene, vec3(0.74, 0.50, 0.24), sun * 0.7);
    float ribbon = 1.0 - smoothstep(0.003, 0.007, abs(ridge - 0.62));
    scene += vec3(0.13, 0.21, 0.19) * ribbon * 0.25;
    ALBEDO = mix(dark_glass.rgb, scene * 0.12, power);
    EMISSION = scene * power * 1.35;
    METALLIC = 0.06;
    ROUGHNESS = mix(0.23, 0.38, power);
    SPECULAR = 0.26;
}
