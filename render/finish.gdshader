shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D arms : filter_nearest, repeat_disable;
uniform bool armed;
void fragment(){
 vec3 c=texture(TEXTURE,UV).rgb;
 if(armed){
  vec4 a=texture(arms,UV);
  c=c*(1.0-a.a)+a.rgb;
 }
 vec2 dims=vec2(textureSize(TEXTURE,0));
 vec2 p=floor(UV*dims);
 p.y=dims.y-1.0-p.y;
 vec2 q=mod(p,vec2(2.0));
 float d=mix(mix(0.0,2.0,q.x),mix(3.0,1.0,q.x),q.y);
 COLOR=vec4(floor(clamp(c*1.03-0.011,vec3(0.0),vec3(1.0))*31.0+0.34+d*0.1066)/31.0,1.0);
}
