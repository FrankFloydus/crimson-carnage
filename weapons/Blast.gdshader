shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform int tile = 0;
uniform float opacity = 1.0;
void fragment() {
    vec2 cell = vec2(float(tile % 4),float(tile / 4));
    vec4 c = texture(sheet,(cell+UV)*0.25);
    ALBEDO = c.rgb;
    ALPHA = c.a * opacity;
    if (ALPHA < 0.02) { discard; }
}
