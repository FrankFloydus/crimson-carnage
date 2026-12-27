shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

// Diffuse pages are literal 8-bit sRGB. Facet shades and muzzle illumination
// were authored in linear space. Convert exactly once for the viewport.
uniform sampler2D skin : filter_nearest, repeat_disable;
uniform sampler2D spatter : filter_nearest, repeat_enable;
uniform vec3 lighting = vec3(0.65);
uniform float wet = 0.0;
uniform int motion = 0;
// Nail age, number fired, rounds left, vent age.
uniform vec4 drive = vec4(10.0, 0.0, 96.0, 10.0);
uniform float lean = 0.0;
varying vec3 shade;
varying vec2 coat_uv;
varying float hidden;

vec3 linear_rgb(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
vec3 display_rgb(vec3 c) {
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0/2.4)) - 0.055, step(vec3(0.0031308), c));
}

void vertex() {
    vec3 p = VERTEX * 100.0;
    hidden = 0.0;
    shade = COLOR.rgb * 2.4;
    if (motion == 1) {
        // The turning mace catches the same stepped camera-space highlights.
        vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
        float facing = max(0.0, dot(n, normalize(vec3(-0.58,0.81,0.42))));
        shade *= 0.41 + floor(9.0 * facing + 0.5) * 0.125;
    } else if (motion == 2) {
        // Slide the strip around the baked guide, one pitch per shot. UV2
        // stores the link index, negative for the follower at the free end.
        int back = int(round(UV2.x));
        float age = drive.y == 0.0 ? 0.085 : min(drive.x,0.085);
        float advance = smoothstep(0.009,0.069,age);
        float u0 = (-p.z-4.0)/2.38;
        float u = u0 + advance - 1.0;
        if (back < 0) {
            u += max(0.0,16.0-drive.z);
        } else {
            if (float(back) > drive.z) { hidden = 1.0; }
            int rolls[24] = int[24](0,5,3,1,6,0,3,2,1,4,0,5,1,2,3,6,3,2,4,1,2,3,0,2);
            int tile = rolls[(int(drive.y)+back+23)%24];
            UV.x = (fract(UV.x*8.0)+float(tile))*0.125;
        }
        if (drive.z <= 0.0 && advance >= 1.0) { hidden = 1.0; }
        float arc = sin(PI*u/16.0)-sin(PI*u0/16.0);
        float along = (u+1.0)/18.0;
        float wave = 0.59*sin(PI*along)*sin(age*PI/0.085)*sin(2.4*PI*along+age*47.0);
        p += vec3(0.038*(u-u0)-3.36*arc-wave,0.25*(u-u0)-0.68*arc+wave,-2.38*(u-u0));
    } else if (motion == 3) {
        float d = clamp((p.z+1.6)/12.6,0.0,1.0);
        float lag = max(0.0,drive.x-0.041*d);
        float release = max(0.0,drive.w-0.058*d);
        float flex = sin(PI*d)*(1.36*sin(52.0*lag)*exp(-lag*15.0)+1.24*sin(31.0*release)*exp(-release*10.0)+0.47*lean);
        float rebound = drive.x < 0.093 ? sin(103.0*drive.x)*exp(-drive.x*39.0) : 0.0;
        float stroke = 1.0-smoothstep(0.009,0.071,drive.x);
        p += vec3(flex,0.38*rebound*(1.0-d)-flex*0.29,(0.83*stroke+0.68*rebound)*(1.0-d)+flex*0.48);
    }
    VERTEX = p * 0.01;
    coat_uv = vec2(p.z*0.8-p.x*0.43-p.y*0.42,p.y*0.91-p.x*0.94)*0.0251;
    coat_uv.y = 1.0-coat_uv.y;
}

void fragment() {
    if (hidden > 0.5) { discard; }
    vec3 c = linear_rgb(texture(skin,UV).rgb) * lighting * shade;
    if (wet > 0.01) {
        vec2 spots = texture(spatter,coat_uv).rg;
        float cover = smoothstep(0.04,0.22,spots.x)*smoothstep(0.0,0.13,wet+spots.y-1.0);
        vec3 clot = vec3(0.016,0.0007,0.001)+vec3(0.42,0.004,0.006)*spots.x*spots.x;
        clot += vec3(0.19,0.012,0.007)*dot(c,vec3(0.22,0.65,0.13));
        c = mix(c,clot,0.9*cover);
    }
    ALBEDO = OUTPUT_IS_SRGB ? display_rgb(c) : c;
}
