shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform sampler2D tile : filter_nearest, repeat_disable;
varying vec3 tint;
varying vec4 grid;

void vertex() {
    vec2 plane = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
    grid = vec4((CUSTOM1.z > 0.5 ? plane.yx : plane) * 24.0, CUSTOM1.xy);
    tint = CUSTOM0.rgb;
}

void fragment() {
    vec2 origin = floor(UV * 2.0) * 0.5;
    vec2 uv = UV + (0.5 - fract(grid.xy)) * grid.zw;
    vec4 blood = texture(tile, clamp(uv, origin + 0.003, origin + 0.497));
    if (blood.a < 0.5) { discard; }
    ALBEDO = blood.rgb * pow(tint, vec3(0.455));
    ALPHA = blood.a;
}
