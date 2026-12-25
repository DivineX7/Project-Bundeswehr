shader_type spatial;
render_mode cull_disabled;
uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal;
uniform sampler2D uniform_map : source_color, filter_linear_mipmap;
uniform bool helmet;

void fragment() {
    vec3 base = texture(base_tex, UV).rgb;
    vec3 tint = texture(uniform_map, UV).rgb;
    float light = dot(base, vec3(.30, .58, .12));
    float fabric = smoothstep(.008, .048, base.b - base.r);
    // Blue marks boots, magenta covers the original SWAT badge.
    bool boots = tint.b > .42 && tint.r < .35;
    bool badge = tint.b > .42 && tint.r > .42;
    // Keep blue mask edges out of the cloth when sampling smaller mip levels.
    tint.b = min(tint.b, tint.g);
    vec3 gear = vec3(.068, .075, .038) * clamp(light * 29., .04, 1.7);
    if (helmet || boots) {
        gear = vec3(.021, .019, .018) * clamp(light * 32., .1, 1.85);
    }
    vec3 cloth = tint * clamp(light * 5.3, .12, 1.8);
    ALBEDO = badge ? vec3(.039, .046, .023) : mix(gear, cloth, boots ? 0. : fabric);
    NORMAL_MAP = badge ? vec3(.5, .5, 1.) : texture(normal_tex, UV).rgb;
    ROUGHNESS = .88;
    SPECULAR = .21;
}
