shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float density=0.60;
void fragment(){
 float r=length((UV-0.5)*2.0);
 ALBEDO=vec3(0.018,0.009,0.008);
 ALPHA=(1.0-smoothstep(0.05,0.94,r))*density;
}
