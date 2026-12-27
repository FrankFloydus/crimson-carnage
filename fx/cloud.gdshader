shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D blast : source_color, filter_nearest, repeat_disable;
uniform sampler2D mist : source_color, filter_nearest, repeat_disable;
uniform sampler2D grit : source_color, filter_nearest, repeat_disable;
uniform sampler2D slag : source_color, filter_nearest, repeat_disable;
uniform float clock;
varying vec2 aim;
varying vec4 paint;
varying vec3 cell;
void vertex() {
    float age = clock - INSTANCE_CUSTOM.w;
    float life = MODEL_MATRIX[0].x;
    float radius = MODEL_MATRIX[1].y;
    float id = MODEL_MATRIX[2].z-1.;
    float row = floor(id+.001);
    float seed = fract(id)*6.283;
    float t = clamp(age/life,0.,1.);
    vec3 velocity = INSTANCE_CUSTOM.xyz;
    vec3 world = MODEL_MATRIX[3].xyz;
    bool jet = row==9.;
    bool wake = row>=10.;
    bool ash = row>=5. && row<=8.;
    bool fade = jet || row==4. || (t>.46 && radius>2.);
    if (jet) row=1.;
    float angle = seed+age*2.;
    float width = 1.;
    paint = COLOR;
    world += velocity*(ash ? (1.-exp(-age*5.4))/5.4 : age);
    if (wake) {
        float tile = row-10.;
        if (tile>=4.) {
            tile-=4.;
            world.y += (tile==1.?-2.75:.80)*age*age;
            radius *= tile==1. ? 1.9-t : .86+t*1.65;
            width = tile==1.?.63:1.;
            paint.a *= 1.-t;
            angle+=t;
        }
        cell = vec3((vec2(tile,3.)+UV*.97+.015)*.25,3.);
    } else if (ash) {
        world.y-=.27*age*age;
        paint.a*=(1.-t)*(1.-t*.58);
        radius*=.33+1.23*sqrt(t);
        cell=vec3((UV+vec2(mod(floor(seed),4.),row-5.))*.25,2.);
    } else {
        if(row!=0.) world.y+=age*age*(jet?2.:1.);
        if(row==1. && t>.43) row=2.;
        radius*=jet ? .33+t : (row==0.?1.-t*.54:.45+t*.86);
        paint.a*=(jet?.76-.27*t:1.)*min(1.,(1.-t)*2.8);
        if(fade) paint.a*=-1.;
        cell=row==4. ? vec3(UV,1.) : vec3((UV+vec2(mod(floor(seed+age*18.),4.),row))*.25,0.);
    }
    vec4 mv = VIEW_MATRIX * vec4(world,1.);
    float c=cos(angle),s=sin(angle);
    mv.xy+=mat2(vec2(c,s),vec2(-s,c))*VERTEX.xy*vec2(width,1.)*radius;
    paint.a*=smoothstep(wake?.22:.45,wake?.91:1.55,-mv.z);
    aim=mv.xy/max(.02,-mv.z);
    POSITION=age>=0. && age<life ? PROJECTION_MATRIX*mv : vec4(2.,2.,2.,1.);
}
void fragment(){
    vec4 col;
    if(cell.z>2.5) col=texture(slag,cell.xy);
    else if(cell.z>1.5) col=texture(grit,cell.xy);
    else if(cell.z>.5) col=texture(mist,cell.xy);
    else col=texture(blast,cell.xy);
    float weight=paint.a<0.?min(1.,.10+.23*floor(length(aim)*61.)):1.;
    if (col.a < (cell.z>2.5?.024:.1)) discard;
    ALBEDO=col.rgb*paint.rgb;
    ALPHA=col.a*abs(paint.a)*weight;
}
