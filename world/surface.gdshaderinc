// CUSTOM0 carries the original linear RGB vertex illumination at float
// precision. Godot's normal COLOR channel would clip values above one.
#include "res://render/mist.gdshaderinc"
uniform sampler2D tile : filter_nearest, repeat_enable;
uniform bool mirrored = false;
uniform float threshold = 0.0;
uniform vec4 muzzle = vec4(0.0);
uniform vec4 fire_a = vec4(0.0);
uniform vec4 fire_b = vec4(0.0);
varying vec3 lighting;

float flash_at(vec3 p, vec4 event, float attenuation) {
    float f = max(0.0, 1.0 - distance(p, event.xyz) * attenuation);
    return f * f * event.w;
}

vec3 to_linear(vec3 c) {
    return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThanEqual(c, vec3(0.04045)));
}

vec3 to_output(vec3 c) {
    if (!OUTPUT_IS_SRGB) { return c; }
    // Compatibility runs ALBEDO through a cubic sRGB approximation and
    // uses a power transfer at the end of its canvas pass. Invert the
    // cubic here to keep the very dark, near-black ramp above clipping.
    vec3 srgb = mix(1.055 * pow(max(c, vec3(0.0)), vec3(0.41666)) - 0.055,
                    c * 12.92, lessThanEqual(c, vec3(0.0031308)));
    vec3 target = pow((srgb + 0.055) / 1.055, vec3(2.4));
    vec3 x = max(srgb, vec3(0.045));
    for (int i = 0; i < 2; i++) {
        x -= (x * (x * (x * 0.305306011 + 0.682171111) + 0.012522878) - target)
           / (x * (x * 0.915918033 + 1.364342222) + 0.012522878);
    }
    return x;
}

void vertex() {
    lighting = CUSTOM0.rgb;
    if (CUSTOM0.a >= 0.0) {
        vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
        if (muzzle.w > 0.0) {
            lighting += vec3(2.4, 1.25, 0.33) * flash_at(p, muzzle, 0.135);
        }
        if (fire_a.w + fire_b.w > 0.0) {
            lighting += vec3(5.2, 1.86, 0.42) *
                (flash_at(p, fire_a, 0.079) + flash_at(p, fire_b, 0.079));
        }
    }
}

void fragment() {
    vec2 st = UV;
    if (mirrored) {
        st = min(vec2(0.99999), 1.0 - abs(mod(st, 2.0) - 1.0));
    }
    vec4 texel = texture(tile, st);
    if (texel.a < threshold) { discard; }
    ALBEDO = to_output(scene_haze(to_linear(texel.rgb) * lighting, VERTEX.z, CAMERA_POSITION_WORLD.z));
}

