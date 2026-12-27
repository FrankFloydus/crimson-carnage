import bpy,json,struct
from mathutils import Vector as V,Matrix as M
from pathlib import Path
P=Path(__file__).resolve().parent
if __name__=='__main__' and 'rig' not in globals():
    bpy.ops.wm.open_mainfile(filepath=str(P/'Butcher.blend'))
sc=bpy.context.scene
obj=bpy.data.objects
rig=obj['Butcher']
names=['Mask','Cleaver','Smock','Limbs']
def active(o):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=o;o.select_set(True)
def G(v):return V((v[0],v[2],-v[1]))
C=M(((1,0,0),(0,0,-1),(0,1,0)))
assert rig.animation_data.action is None,'Push the active Action to a named NLA track first.'
assert all(t.name in ('idle','walk','attack','hit') and len(t.strips)==1 and t.strips[0].frame_start==1 for t in rig.animation_data.nla_tracks)
assert len(rig.animation_data.nla_tracks)==4
assert rig.matrix_world==M.Identity(4)
bones=json.loads((P/'bones.json').read_text())
for i,b in enumerate(bones):
    joint=rig.data.bones[b[0]]
    assert (joint.parent.name if joint.parent else None)==(bones[b[1]][0] if b[1]>=0 else None)
    assert joint.matrix_local.to_quaternion().angle<.0001,'Keep game-space rest axes.'
    b[2]=list(G(joint.head_local))
ids={b[0]:i for i,b in enumerate(bones)}
sc.frame_set(1)
bpy.context.view_layer.update()
local=(rig.matrix_world@rig.pose.bones['iron'].matrix).inverted()@obj['Cleaver'].matrix_world
grip=[list(row) for row in C.transposed()@local.to_3x3()@C]
grip_offset=G(local.translation)
if grip_offset.length < .000001:grip_offset=V((0,0,0))
def extract(part):
    buf={k:[] for k in ('position','normal','shade','uv','uv2','joints','weights','index')}
    seen={}
    for name in part:
        o=obj[name];m=o.data;pg=o['page'];m.calc_loop_triangles()
        data=m.uv_layers['Paint'].data
        saved=m.attributes.get('Shade')
        for tri in m.loop_triangles:
            normal=G(m.polygons[tri.polygon_index].normal)
            for loop in reversed(tri.loops):
                v=m.vertices[m.loops[loop].vertex_index]
                p=G(v.co)
                u,t=data[loop].uv
                assert -.0001<=u<=1.0001 and -.0001<=t<=1.0001,(name,u,t)
                uv=((min(.99995,max(.00005,u))+pg%2)*.5,(min(.99995,max(.00005,1-t))+pg//2)*.5)
                x,y,z=(p if name!='Cleaver' else V(bones[9][2])+grip_offset+M(grip)@p)
                uv2=((x-.42*z)*.78,1-(y-.28*z)*.78)
                shade=saved.data[loop].value if saved else min(1.,(.89+normal.y*.19+normal.z*.11-.077*normal.x)/1.25)
                attrs=tuple(p)+tuple(normal)+uv+(shade,)
                key=(name,v.index,attrs)
                if key not in seen:
                    seen[key]=len(buf['shade'])
                    buf['position'].extend(p);buf['normal'].extend(normal)
                    buf['uv'].extend(uv);buf['uv2'].extend(uv2);buf['shade'].append(shade)
                    if name!='Cleaver':
                        groups=sorted([(ids[o.vertex_groups[g.group].name],g.weight) for g in v.groups if g.weight>0],key=lambda x:-x[1])
                        assert len(groups)<=4 and abs(1-sum(w for i,w in groups))<.0001
                        for joint,w in groups+[(0,0.)]*(4-len(groups)):
                            buf['joints'].append(joint);buf['weights'].append(w)
                buf['index'].append(seen[key])
    print(part,len(seen),'corners',len(buf['index'])//3,'triangles')
    return buf
doc=dict(bones=bones,grip=grip,grip_offset=list(grip_offset),skin=extract(['Smock','Limbs','Mask']),weapon=extract(['Cleaver']),clips={})

tracks=rig.animation_data.nla_tracks
for tr in tracks:
    for t in tracks:t.mute=t.name!=tr.name
    length=int(tr.strips[0].frame_end)-1
    frames=[]
    step={'idle':8,'walk':2,'attack':1,'hit':2}[tr.name]
    if length%step:step=1
    for f in range(0,length+1,step):
        sc.frame_set(1+f)
        def local(i):
            name,parent,p=bones[i]
            b=rig.pose.bones[name]
            delta=b.matrix_basis
            pos=V(p)+G(delta.translation)
            if parent>=0:pos-=V(bones[parent][2])
            q=delta.to_quaternion().normalized()
            return [*pos,q.x,q.z,-q.y,q.w]
        frames.append([local(i) for i in range(len(bones))])
    doc['clips'][tr.name]=dict(length=length*sc.render.fps_base/sc.render.fps,frames=frames)
(P/'asset.json').write_text(json.dumps(doc,separators=(',',':')))
for tr in tracks:tr.mute=False
for o in [rig]+[obj[n] for n in names]:o.hide_set(False);o.hide_viewport=False
active(rig)
for name in names:obj[name].select_set(True)
sc.frame_set(1)
bpy.ops.export_scene.gltf(filepath=str(P/'Butcher.glb'),export_format='GLB',use_selection=True,export_animation_mode='NLA_TRACKS',export_force_sampling=True,export_anim_slide_to_zero=True,export_optimize_animation_size=True,export_yup=True,export_extras=False,export_image_format='AUTO')
with (P/'Butcher.glb').open('rb') as f:
    f.seek(12);size,tag=struct.unpack('<II',f.read(8));data=json.loads(f.read(size))
    print('GLB',[(a['name'],max(data['accessors'][s['input']]['max'][0] for s in a['samplers'])) for a in data['animations']])
    print('GLB JOINTS',[(n['name'],n.get('children',[])) for n in data['nodes'] if n['name'] in ('iron','Cleaver')])

