shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Raw, lossless sRGB pages. Keep the arithmetic in linear light even in
// Compatibility, whose output target expects encoded colour.
#include "res://render/mist.gdshaderinc"
uniform sampler2D page_0 : filter_nearest, repeat_disable;
uniform sampler2D page_1 : filter_nearest, repeat_disable;
uniform sampler2D page_2 : filter_nearest, repeat_disable;
uniform sampler2D page_3 : filter_nearest, repeat_disable;
uniform sampler2D specks : filter_nearest, repeat_enable;
uniform vec3 lighting = vec3(0.776, 0.0, 0.0); // exposure, burn, hit
uniform float wounds : hint_range(0.0, 1.0) = 0.0;

vec3 decode_color(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 encode_color(vec3 c) {
    return mix(12.92 * c, 1.055 * pow(c, vec3(1.0/2.4)) - 0.055, step(vec3(0.0031308), c));
}

void fragment() {
    vec2 uv = fract(UV * 2.0);
    vec4 paint;
    if (UV.y < 0.5) {
        paint = UV.x < 0.5 ? texture(page_0, uv) : texture(page_1, uv);
    } else {
        paint = UV.x < 0.5 ? texture(page_2, uv) : texture(page_3, uv);
    }
    if (paint.a < 0.2) {
        discard;
    }
    vec3 surface = decode_color(paint.rgb);
    if (wounds > 0.01 && paint.a > 0.81) {
        vec2 wet = texture(specks, UV2).rg;
        float coverage = smoothstep(0.04, 0.22, wet.r) * smoothstep(0.0, 0.13, wounds + wet.g - 1.0);
        float intensity = dot(surface, vec3(0.22,0.65,0.13));
        vec3 clot = vec3(0.016,0.0007,0.001) + vec3(0.42,0.004,0.006)*wet.r*wet.r;
        surface = mix(surface, clot + vec3(0.19,0.012,0.007)*intensity, 0.90*coverage);
    }
    // Vertex alpha carries the original faceted shading (0 .. 1.25).
    vec3 lit = surface * (1.25 * COLOR.a * lighting.x);
    float luma = dot(lit, vec3(0.26, 0.64, 0.10));
    lit = mix(lit, vec3(luma), 0.15) * vec3(0.98, 0.96, 0.94);
    if (paint.a < 0.8) {
        lit = surface * vec3(1.05, 0.72, 0.48);
    }
    lit += (lit + 0.12) * vec3(1.7, 0.45, 0.05) * lighting.y;
    lit += (0.05 + 2.45 * lit) * vec3(1.0, 0.61, 0.39) * lighting.z;
    lit = scene_haze(lit, VERTEX.z, CAMERA_POSITION_WORLD.z);
    ALBEDO = OUTPUT_IS_SRGB ? encode_color(lit) : lit;
}

