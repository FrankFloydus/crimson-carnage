shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void vertex(){
    vec4 p = MODELVIEW_MATRIX[3];
    float width = max(.016,-p.z*1.15/VIEWPORT_SIZE.y);
    p.xy += VERTEX.xy*width;
    POSITION=PROJECTION_MATRIX*p;
}
void fragment(){
    ALBEDO=vec3(.667,.631,.553);
    ALPHA=.49;
}
