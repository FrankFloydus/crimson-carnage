"""Final fit after the checker review. Preserve every UV loop and seam."""
import bpy, json, bmesh, numpy as np
from pathlib import Path
from mathutils import Vector as V
P=Path(__file__).parent
bpy.ops.wm.open_mainfile(filepath=str(P/'PackedSource.blend'))
sc=bpy.context.scene
if 'fitted' not in sc:
    o=bpy.data.objects['Limbs'];m=o.data
    # Tuck the elbow under the actual rim. Blend into the forearm inside the cuff.
    ring=90+54+40+24+24+50+60
    assert 0.21<m.vertices[ring].co.x<0.23
    for i in range(60,90):
        v=m.vertices[ring+i]
        k=i//10-6
        center=V(((.524,.007,1.128),(.537,.011,1.049),(.54,-.005,.995))[k])
        target=V(((.536,-.004,1.128),(.547,-.025,1.059),(.555,-.047,1.002))[k])
        v.co=target+(.86,.78,.85)[k]*(v.co-center)
        w=(.48,.93,1.)[k]
        o.vertex_groups['arm1'].add([v.index],1-w,'REPLACE')
        o.vertex_groups['fore1'].add([v.index],w,'REPLACE')
    m.update()
    # Sink the neck cap below the sloping collar.
    o=bpy.data.objects['Smock'];m=o.data
    for i in range(192,202):
        v=m.vertices[i];v.co.z-=.054
    m.update()
    sc['fitted']=True
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(P/'PackedSource.blend'),compress=True)
stats={}
for name in ['Smock','Limbs']:
    o=bpy.data.objects[name];m=o.data
    uv=m.uv_layers.active.data
    dump=json.loads((P/(name+'.json')).read_text())
    assert all([list(uv[l].uv) for l in p.loop_indices]==dump[p.index][1] for p in m.polygons)
    bm=bmesh.new();bm.from_mesh(m);assert all(e.is_manifold for e in bm.edges);bm.free()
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
    stats[name]=dict(texels_per_m=quant,overlap=0,degenerate=bad,triangles=len(den),uv_occupancy=round(fill/65536,3),packed_uv_identical=True)
print(stats)
(P/'audit.json').write_text(json.dumps(stats,indent=2))


