shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D tile : filter_nearest, repeat_disable;
uniform bool halo = false;
uniform float effect_time = 0.0;
varying vec3 lamp_color;
varying float strength;

void vertex() {
    lamp_color = CUSTOM0.rgb;
    if (halo) {
        MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
                                             INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
        strength = 0.47 + sin(effect_time * 16.0 + CUSTOM0.a * 77.0) * 0.065;
    } else {
        strength = CUSTOM0.a;
    }
}

void fragment() {
    float opacity = texture(tile, UV).a * strength;
    vec3 gain = lamp_color * opacity;
    // Compatibility blends in display color. A local linear fit to
    // the sRGB transfer around a dim room preserves additive-looking
    // light while taking contrast out of the lit background.
    float p = max(max(gain.r, gain.g), gain.b);
    float alpha = (halo ? 0.24 : 0.65) * max(0.0001, 1.0 - pow(0.023 / (0.023 + p), 0.58333));
    vec3 background = vec3(0.015);
    vec3 lit = background + gain;
    if (OUTPUT_IS_SRGB) {
        background = 1.055 * pow(background, vec3(0.41666)) - 0.055;
        lit = 1.055 * pow(lit, vec3(0.41666)) - 0.055;
    }
    ALBEDO = background + (lit - background) / alpha;
    ALPHA = alpha;
}
