shader_type sky;
uniform sampler2D west : filter_nearest, repeat_enable;
uniform sampler2D east : filter_nearest, repeat_enable;
uniform float time_of_night = 0.0;

void sky(){
 vec3 d=EYEDIR;
 float h=max(0.0,d.y);
 float u=fract(0.5+atan(d.x,-d.z)*0.15915494+time_of_night*0.00073)*2.0;
 vec2 uv=vec2(fract(u),1.0-clamp(0.015+(max(0.0,h-0.083)*1.24),0.006,0.996));
 vec3 col=(u<1.0?texture(west,uv):texture(east,uv)).rgb;
 col=pow(max((col+0.055)/1.055,vec3(0.0)),vec3(2.4))*vec3(1.25,1.05,1.02);
 col=mix(vec3(0.137,0.069,0.061),col,smoothstep(0.02,0.13,h));
 col=mix(col,vec3(0.014,0.012,0.02),smoothstep(0.59,0.96,h));
 COLOR=1.055*pow(col,vec3(1.0/2.4))-0.055;
}
