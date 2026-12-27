// Match the yard / interior transition in the original exp2 fog, using
// eye-space Z rather than radial distance so the screen edges stay crisp.
vec3 scene_haze(vec3 lit, float eye_z, float observer_z) {
    float interior = clamp(min((-observer_z-9.0)/5.0, (observer_z+48.0)/5.0),0.0,1.0);
    float d = eye_z * (0.0225 + 0.013 * interior);
    vec3 fog_color = mix(vec3(0.05448,0.0356,0.04374),vec3(0.009134,0.0075,0.008023),interior);
    return mix(fog_color,lit,exp(-d*d));
}
