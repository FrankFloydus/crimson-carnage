shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D diffuse : source_color, filter_nearest, repeat_disable, hint_default_white;
uniform float proximity = 1.0;
uniform float heat = 0.0;
void vertex() {
    // Native mesh colors are packed at half brightness to retain the hot highlights.
    VERTEX *= mix(1.0, smoothstep(.24,1.52,-MODELVIEW_MATRIX[3].z), proximity);
}
void fragment() {
    vec3 gain = pow(vec3(1.)+heat*vec3(3.6,1.23,.26),vec3(.4545));
    ALBEDO = texture(diffuse,UV).rgb * COLOR.rgb * 2.0 * gain;
}
