shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform bool soot = false;
varying vec4 grid;
varying vec4 region;
void vertex() {
    vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.);
    vec3 u = MODEL_MATRIX[0].xyz;
    vec3 v = -MODEL_MATRIX[1].xyz;
    region = INSTANCE_CUSTOM;
    grid = vec4(vec2(dot(world.xyz,normalize(u)),dot(world.xyz,normalize(v))) * 24.,
                (region.zw-region.xy) / (vec2(length(u),length(v))*24.));
}
void fragment() {
    vec2 sample_uv = mix(region.xy,region.zw,UV);
    if (!soot) {
        // Lock blood to the receiver in 1/24 m blocks, even when marks overlap.
        vec2 cell = floor(sample_uv*2.)*.5;
        sample_uv = clamp(sample_uv+(.5-fract(grid.xy))*grid.zw,cell+.003,cell+.497);
    }
    vec4 ink = texture(sheet,sample_uv);
    if (ink.a < (soot?.13:.5)) discard;
    ALBEDO = ink.rgb * COLOR.rgb;
    ALPHA = ink.a;
}
