import numpy as np
from mathutils import geometry
bpy.ops.preferences.addon_enable(module='uvpackmaster3')
props=sc.uvpm3_props
props.normalize_islands=True
props.margin=.00785
props.rotation_step=90
props.heuristic_enable=True
props.heuristic_search_time=3
sc.tool_settings.use_uv_select_sync=True
stats={}
for o in parts:
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True);bpy.context.view_layer.objects.active=o
    m=o.data
    m.uv_layers.new(name='Paint')
    bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.unwrap(method='CONFORMAL',margin=.0008)
    status=bpy.ops.uvpackmaster3.pack(mode_id='pack.single_tile')
    print(o.name,'PACK',status,flush=True)
    assert 'FINISHED' in status
    bpy.ops.uv.select_all(action='DESELECT')
    bpy.ops.uv.select_overlap(extend=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    overlap=[p.index for p in m.polygons if p.select]
    print('OVERLAP',o.name,len(overlap),overlap[:16])
    uv=m.uv_layers.active.data
    m.calc_loop_triangles()
    den=[];area=[];bad=0;fill=0
    for tri in m.loop_triangles:
        a=np.array([m.vertices[i].co[:] for i in tri.vertices])
        b=np.array([uv[i].uv[:] for i in tri.loops])*256.
        density=np.linalg.svd(np.linalg.pinv(a[1:]-a[0])@(b[1:]-b[0]),compute_uv=False)
        if tri.area<1e-8 or min(density)<.00001:bad+=1
        den.append(np.prod(density)**.5);area.append(tri.area)
        fill+=abs(np.linalg.det(b[1:]-b[0]))*.5
    ix=np.argsort(den);cum=np.cumsum(np.array(area)[ix])/sum(area)
    quant=np.interp([.10,.5,.90],cum,np.array(den)[ix]).round(2).tolist()
    stats[o.name]=dict(texels_per_m=quant,overlap=len(overlap),degenerate=bad,triangles=len(den),uv_occupancy=round(fill/65536,3))
    print(o.name,stats[o.name],flush=True)
    # Save the actual corner layout and region ids for the atlas print.
    labels=json.loads(o['regions'])
    dump=[(labels[p.index],[list(uv[l].uv) for l in p.loop_indices]) for p in m.polygons]
    (P/(o.name+'.json')).write_text(json.dumps(dump))
    m.materials.clear()
(P/'audit.json').write_text(json.dumps(stats,indent=2))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.wm.save_as_mainfile(filepath=str(P/'PackedSource.blend'),compress=True)
im=bpy.data.images.new('Checker',width=256,height=256);im.generated_type='UV_GRID'
ma=bpy.data.materials.new('UV grid');ma.use_nodes=True
tex=ma.node_tree.nodes.new('ShaderNodeTexImage');tex.image=im
ma.node_tree.nodes.active=tex
for o in parts:o.data.materials.append(ma)
sc.display.shading.color_type='TEXTURE'
view('checker')
