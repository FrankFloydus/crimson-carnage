shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never;
uniform sampler2D tile : filter_nearest, repeat_disable;
void fragment() {
    float alpha = texture(tile, UV).a * 0.56;
    ALBEDO = vec3(0.043137,0.011765,0.019608);
    ALPHA = OUTPUT_IS_SRGB ? (1.0 - pow(1.0-alpha, 0.46)) : alpha;
}
