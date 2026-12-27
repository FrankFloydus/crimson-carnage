import bpy,json,math,sys
from pathlib import Path
from mathutils import Vector as V,Matrix as M
P=Path(__file__).parent
bpy.ops.wm.open_mainfile(filepath=str(P/'Butcher.blend'))
sc=bpy.context.scene
rig=bpy.data.objects['Butcher']
def G(v):return V((v[0],v[2],-v[1]))
for name in ['Mask','Cleaver','Smock','Limbs']:
    o=bpy.data.objects[name]
    t=next(n for n in o.data.materials[0].node_tree.nodes if n.type=='TEX_IMAGE')
    assert t.image.packed_file and list(t.image.size)==[256,256]
    print('PACKED',name,t.image.filepath,t.interpolation)
def posed():
    bpy.context.view_layer.update()
    w=bpy.data.objects['Cleaver']
    rel=(rig.matrix_world@rig.pose.bones['iron'].matrix).inverted()@w.matrix_world
    return tuple(round(i,4) for r in rel for i in r)
start=posed()
for tr in rig.animation_data.nla_tracks:
    for t in rig.animation_data.nla_tracks:t.mute=t.name!=tr.name
    for f in range(1,int(tr.strips[0].frame_end)+1,3):
        sc.frame_set(f)
        assert posed()==start
print('Grip locked',start)
src=json.loads((P/'legacy.json').read_text())
for name,j,offset in [('Mask',3,V((0,-.044,.156))),('Cleaver',9,V((.456,-.735,-.185)))]:
    o=bpy.data.objects[name];m=o.data;uv=m.uv_layers['Paint'].data
    v=0;worst=0;drift=0
    for k in range(0,len(src['index']),3):
        ii=src['index'][k:k+3]
        if src['skinIndex'][ii[0]*4]!=j:continue
        for i in ii:
            orig=V(src['position'][i*3:i*3+3])+offset
            worst=max(worst,(G(m.vertices[m.loops[v].vertex_index].co)-orig).length)
            u,t=src['uv'][i*2:i*2+2]
            drift=max(drift,(uv[v].uv-V((u*2-(1 if j==9 else 0),t*2-1))).length)
            v+=1
    print(name,v//3,'triangles, max position error',worst,'uv error',drift)
    assert v==len(m.loops) and worst<.00002 and drift<.000001
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(P/'Butcher.glb'))
print('GLB reimport',[(o.name,o.type,o.parent_bone) for o in bpy.context.scene.objects])
print('Action names',[(a.name,list(a.frame_range)) for a in bpy.data.actions])

