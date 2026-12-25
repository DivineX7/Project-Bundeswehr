shader_type spatial;
render_mode cull_disabled;
uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D uniform_map : source_color, filter_linear_mipmap;
uniform sampler2D tape : filter_linear_mipmap;
uniform sampler2D team_color : source_color;
uniform bool has_tape;
uniform sampler2D helmet_mask : filter_nearest, repeat_disable;
varying float on_helmet;

void vertex() {
    on_helmet = has_tape ? texelFetch(helmet_mask, ivec2(VERTEX_ID % 256, VERTEX_ID / 256), 0).r : 0.;
}

void fragment() {
    vec3 base = texture(base_tex, UV).rgb;
    vec3 tint = texture(uniform_map, UV).rgb;
    float light = dot(base, vec3(.30, .58, .12));
    float blue = smoothstep(.015, .07, base.b - base.r);
    float fabric = smoothstep(.006, .05, base.r - base.b);
    vec3 gear = vec3(.46, .52, .31) * light;
    bool marker = tint.b > max(tint.g, .09);
    vec3 cloth = vec3(tint.r, tint.g, min(tint.b,tint.g)) * clamp(light * 4., .32, 1.8);
    vec3 col = mix(gear, cloth, fabric);
    if (tint.r > .27 && tint.r > tint.g * 1.4) col = vec3(tint.r, tint.g, 0.);
    if (marker) {
        col = tint.r > .10 ? base : vec3(.16,.15,.14)*light;
    }
    ALBEDO = mix(col, base, blue);
    // Keep the original WEST tape on thighs and helmets only.
    bool legs = UV.x >= .5 && UV.y < .4;
    bool helmet = on_helmet > .5;
    if (has_tape && (legs || helmet)) ALBEDO = mix(ALBEDO, texture(team_color, UV).rgb, texture(tape, UV).r);
    ROUGHNESS = .87;
    SPECULAR = .22;
}
