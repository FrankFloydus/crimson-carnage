shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D skin : filter_nearest, repeat_disable;
uniform float value=0.91;
void fragment(){
 vec3 c=texture(skin,UV).rgb;
 ALBEDO=max(vec3(0.0),(c+0.055)*pow(COLOR.rgb*value,vec3(1.0/2.4))-0.055);
}
