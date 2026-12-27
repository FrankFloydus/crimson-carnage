shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform float clock;
uniform bool ribbons;
varying vec3 cell;
void vertex(){
    float age = clock - INSTANCE_CUSTOM.w;
    float life = MODEL_MATRIX[0].x;
    float radius = MODEL_MATRIX[1].y;
    float span = MODEL_MATRIX[2].z;
    float tile = round(COLOR.r*16.);
    vec3 speed = INSTANCE_CUSTOM.xyz;
    vec3 world = MODEL_MATRIX[3].xyz;
    float lead = min(age, life);
    float tail = max(0.,age-span);
    float t = ribbons ? mix(lead,tail,UV.y) : age;
    float gravity = ribbons ? 32. : ((tile>=4. && tile<8.) ? 15. : 23.);
    vec3 velocity = speed;
    if (ribbons) {
        world += speed*t;
        world.y -= .5*gravity*t*t;
        velocity.y -= gravity*t;
    } else {
        float drag = max(.3,span);
        float dt = (1.-exp(-drag*t))/drag;
        world += speed*dt;
        world.y -= (gravity/drag)*(t-dt);
        velocity *= exp(-drag*t);
        velocity.y -= gravity*dt;
    }
    vec4 mv = VIEW_MATRIX * vec4(world,1.);
    vec3 v = mat3(VIEW_MATRIX)*velocity;
    float depth = max(.01,-mv.z);
    vec2 flow = v.xy + v.z*mv.xy/depth;
    vec2 axis = flow/max(.01,length(flow));
    vec2 side = vec2(axis.y,-axis.x);
    if (ribbons) {
        float w = min(radius,depth*.080)*smoothstep(.45,1.48,depth);
        w *= (1.-smoothstep(.105,.55,age))*smoothstep(0.,.043,lead-tail);
        mv.xy += VERTEX.x*side*w;
        cell = vec3((tile+.03+.94*UV.x)*.125,UV.y,COLOR.g);
    } else {
        float w = radius*min(1.,(life-age)*6.)/(1.+age*.92);
        float stretch = min(length(flow)*.045,tile>=8.?.73:.33);
        mv.xy += (VERTEX.x*side+VERTEX.y*axis*(1.+stretch))*min(w,depth*.081)*smoothstep(.27,1.3,depth);
        cell = vec3((UV+vec2(mod(tile,4.),floor(tile*.25)))*.25,COLOR.g);
    }
    bool alive = age>=0. && age<(ribbons?min(.55,life+span):life) && world.y >= -.05;
    POSITION = alive ? PROJECTION_MATRIX*mv : vec4(2.,2.,2.,1.);
}
void fragment() {
    vec4 ink = texture(sheet,cell.xy);
    if (ink.a<.39) discard;
    ALBEDO = ink.rgb * cell.z;
}
