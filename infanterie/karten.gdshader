shader_type canvas_item;

varying vec4 modulation;
uniform sampler2D pattern : source_color, filter_linear, repeat_disable;
uniform bool sandbox = false;
uniform bool vehicle = false;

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
    if (sandbox) {
        float tape = smoothstep(0.025, 0.13, src.b - max(src.r, src.g));
        sand = max(sand, tape);
        if (vehicle) {
            vec2 p = UV * vec2(23.0, 17.0);
            float field = sin(p.y + 1.6*sin(p.x)) + 0.68*cos(1.6*p.x - p.y) + 0.36*sin(3.1*p.y + p.x);
            tint = mix(vec3(0.54,0.64,0.42), vec3(0.61,0.43,0.32), smoothstep(0.59,0.65,field));
            tint = mix(vec3(0.26,0.27,0.26), tint, smoothstep(-0.84,-0.78,field));
            sand = max(sand, smoothstep(0.08,0.24,light));
        }
    }
    COLOR = vec4(mix(src.rgb, light * tint, sand), src.a) * modulation;
}
