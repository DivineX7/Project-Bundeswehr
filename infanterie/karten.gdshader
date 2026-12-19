shader_type canvas_item;

varying vec4 modulation;
uniform sampler2D pattern : source_color, filter_linear, repeat_disable;

void vertex() {
    modulation = COLOR;
}

void fragment() {
    vec4 src = texture(TEXTURE, UV);
    // Mirror a clean fabric patch of West.dxt1, away from flags and tape.
    vec2 patch_uv = abs(fract(UV * 1.65) * 2.0 - 1.0);
    vec2 atlas_uv = (vec2(34.0, 54.0) + patch_uv * 92.0) / vec2(1024.0, 1280.0);
    vec3 cloth = texture(pattern, atlas_uv).rgb;
    float light = dot(src.rgb, vec3(0.30, 0.58, 0.12));
    // Preserve dark weapons, neutral highlights and saturated equipment.
    float sand = smoothstep(0.012, 0.088, src.r - src.b)
               * (1.0 - smoothstep(0.10, 0.22, src.r - src.g));
    vec3 tint = mix(vec3(0.66, 0.82, 0.49), cloth * 2.15, 0.65);
    COLOR = vec4(mix(src.rgb, light * tint, sand), src.a) * modulation;
}
