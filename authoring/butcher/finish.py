"""Blender 4.2, background. Run from a copy of the authoring directory."""
import bpy,bmesh,json,sys,struct
from mathutils import Vector as V,Matrix as M
from pathlib import Path
P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
import animate
bpy.ops.wm.open_mainfile(filepath=str(P/'PackedSource.blend'))
sc=bpy.context.scene
sc.render.engine='CYCLES';sc.cycles.samples=1;sc.cycles.bake_type='EMIT'
sc.render.image_settings.file_format='PNG'
bpy.context.preferences.filepaths.save_version=0
obj=bpy.data.objects
names=['Mask','Cleaver','Smock','Limbs']
pages=['skinHunt0','skinHunt1','skinSlaughter0','skinSlaughter1']
def active(o):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=o;o.select_set(True)
def bake(o):
    active(o)
    m=o.data
    ma=bpy.data.materials.new('Bake - '+o.name);ma.use_nodes=True;m.materials.append(ma)
    nt=ma.node_tree;nt.nodes.clear();new=nt.nodes.new;link=nt.links.new
    mask=m.color_attributes.new(name='LocalColor',type='FLOAT_COLOR',domain='CORNER')
    tags=json.loads(o['regions'])
    strength={'clot':.73,'hood':.3,'apron_seam':.66,'apron':.70,'strap':.65,'glove':.5,'cuff':.67,'amber':.57,'boot':.58,'pants':.54,'sole':.4,'gauntlet':.5}
    for face,tag in zip(m.polygons,tags):
        weight=strength.get(tag,.58)
        mult={'sole':(.48,.43,.42),'clot':(1.0,.62,.56),'crease':(.65,.53,.52),'boot':(.83,.94,.76),'strap':(.95,.83,.72),'cuff':(1.,.86,.62),'hood':(.51,.43,.4)}.get(tag,(1.,.98,.97))
        for loop in face.loop_indices:mask.data[loop].color=(*mult,weight)
    vl=new('ShaderNodeVertexColor');vl.layer_name='LocalColor'
    mix=new('ShaderNodeMixRGB')
    link(vl.outputs['Alpha'],mix.inputs[0])
    for i,stage in enumerate(('Ground','Paint')):
        tex=new('ShaderNodeTexImage');tex.image=bpy.data.images.load(str(P/(o.name+stage+'.png')))
        tex.interpolation='Linear';link(tex.outputs[0],mix.inputs[i+1])
    shade=new('ShaderNodeMixRGB');shade.blend_type='MULTIPLY';shade.inputs[0].default_value=1
    link(mix.outputs[0],shade.inputs[1]);link(vl.outputs['Color'],shade.inputs[2])
    emit=new('ShaderNodeEmission');emit.inputs[1].default_value=1.36 if o.name=='Smock' else 1.24
    link(shade.outputs[0],emit.inputs[0]);link(emit.outputs[0],new('ShaderNodeOutputMaterial').inputs[0])
    target=new('ShaderNodeTexImage')
    im=bpy.data.images.new('Output '+o.name,width=256,height=256,alpha=False)
    target.image=im;nt.nodes.active=target
    bpy.ops.object.bake(type='EMIT',margin=4,margin_type='EXTEND',use_clear=True,uv_layer='Paint')
    im.filepath_raw=str(P/(pages[o['page']]+'.png'));im.file_format='PNG';im.save()
    m.materials.clear();m.color_attributes.remove(mask)
    bpy.data.materials.remove(ma);bpy.data.images.remove(im)
def surface(o):
    m=o.data
    bm=bmesh.new();bm.from_mesh(m)
    print(o.name,'signed volume',bm.calc_volume(signed=True),'non-manifold edges',sum(not e.is_manifold for e in bm.edges))
    if bm.calc_volume(signed=True)<0:
        bmesh.ops.reverse_faces(bm,faces=list(bm.faces));bm.to_mesh(m);m.update()
    bm.free()
    ma=bpy.data.materials.new('Butcher | '+o.name);ma.use_nodes=True
    m.materials.clear();m.materials.append(ma)
    nt=ma.node_tree
    tex=nt.nodes.new('ShaderNodeTexImage');tex.location=(-490,170)
    tex.image=bpy.data.images.load(str(P/(pages[o['page']]+'.png')));tex.image.pack()
    tex.interpolation='Closest';tex.extension='EXTEND';nt.nodes.active=tex
    bs=nt.nodes['Principled BSDF'];bs.inputs['Roughness'].default_value=1.
    nt.links.new(tex.outputs[0],bs.inputs['Base Color'])
for name in names:
    if name in ['Smock','Limbs'] and 'nobake' not in sys.argv:bake(obj[name])
    surface(obj[name])
def B(v):return V((v[0],-v[2],v[1]))
def G(v):return V((v[0],v[2],-v[1]))
bones=json.loads((P/'bones.json').read_text())
grip=json.loads((P/'grip.json').read_text())
ids={b[0]:i for i,b in enumerate(bones)}
arm=bpy.data.armatures.new('Butcher')
rig=bpy.data.objects.new('Butcher',arm);sc.collection.objects.link(rig)
active(rig);bpy.ops.object.mode_set(mode='EDIT')
for name,parent,p in bones:
    b=arm.edit_bones.new(name);b.head=B(p);b.tail=b.head+V((0,.11,0));b.roll=0
    if parent>=0:b.parent=arm.edit_bones[bones[parent][0]]
bpy.ops.object.mode_set(mode='OBJECT')
arm.display_type='STICK'
bpy.context.view_layer.update()
for name in names:
    o=obj[name];mw=o.matrix_world.copy()
    o.parent=rig
    if name=='Cleaver':
        o.parent_type='BONE';o.parent_bone='iron'
    else:
        mod=o.modifiers.new('Skin','ARMATURE');mod.object=rig
    bpy.context.view_layer.update()
    o.matrix_world=mw;bpy.context.view_layer.update()
    assert sum(abs(e) for row in (o.matrix_world-mw) for e in row)<.0001
animate.animate(rig)
exec((P/'export_master.py').read_text())
for tr in tracks:tr.mute=tr.name!='idle'
sc.frame_set(1)
sc.render.engine='BLENDER_WORKBENCH'
sc.display.shading.light='FLAT';sc.display.shading.color_type='TEXTURE';sc.display.shading.show_cavity=False
for a in bpy.context.screen.areas:
    if a.type!='VIEW_3D':continue
    space=a.spaces.active;space.overlay.show_overlays=False
    space.shading.light='FLAT';space.shading.color_type='TEXTURE';space.shading.type='SOLID'
    r=space.region_3d;r.view_location=V((-.08,-.1,.98));r.view_distance=3.8;r.view_perspective='ORTHO'
    r.view_rotation=V((.28,1,-.12)).to_track_quat('-Z','Y')
for name in names:
    im=obj[name].data.materials[0].node_tree.nodes.active.image
    im.filepath='//'+Path(im.filepath).name
sc.render.filepath='//render/'
bpy.ops.wm.save_as_mainfile(filepath=str(P/'Butcher.blend'),compress=True)

