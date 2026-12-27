import bpy,json,math
from pathlib import Path
from mathutils import Vector
P=Path(__file__).parent
bpy.ops.wm.open_mainfile(filepath=str(P/'PackedSource.blend'))
sc=bpy.context.scene
sc.render.engine='CYCLES';sc.cycles.samples=1;sc.cycles.bake_type='EMIT'
sc.render.image_settings.file_format='PNG'
def setup(o):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=o;o.select_set(True)
    m=o.data
    ma=bpy.data.materials.new('Projection');ma.use_nodes=True;m.materials.append(ma)
    nt=ma.node_tree;nt.nodes.clear();new=nt.nodes.new;link=nt.links.new
    uv=m.uv_layers.new(name='Study')
    atlas=new('ShaderNodeTexImage');atlas.image=bpy.data.images.load(str(P/'material.png'))
    attrs=new('ShaderNodeUVMap');attrs.uv_map='Study'
    link(attrs.outputs[0],atlas.inputs[0])
    light=new('ShaderNodeEmission')
    link(atlas.outputs[0],light.inputs[0]);link(light.outputs[0],new('ShaderNodeOutputMaterial').inputs[0])
    offset=0;fidx=0
    def grid(n,rows,rect,div=None,vs=None):
        nonlocal offset,fidx
        if not div:div=n//2
        if not vs:vs=[i/(rows-1) for i in range(rows)]
        for k in range(n*(rows-1)+2):
            face=m.polygons[fidx];fidx+=1
            r,b=divmod(k,n)
            for loop in face.loop_indices:
                j=m.loops[loop].vertex_index-offset
                row,col=divmod(j,n)
                back=b>=div
                x,y,w,h=rect(back,row) if callable(rect) else rect
                if k>=n*(rows-1):
                    a=.5+.3*math.sin(2*math.pi*col/n);c=.08+.039*math.cos(2*math.pi*col/n) if k==n*(rows-1) else .87+.037*math.cos(2*math.pi*col/n)
                else:
                    a=(col if not back else (col or n)-div)/(n-div if back else div)
                    c=vs[row]
                uv.data[loop].uv=((x+w*a)/1254.,1.-(y+h*c)/1254.)
        offset+=rows*n
    meat=(8,637,602,606);shade=(25,781,365,376)
    if o.name=='Smock':
        grid(16,12,lambda back,row:(636 if back else 8,6,611,613),8,[0,.029,.075,.143,.216,.318,.43,.54,.674,.813,.915,1.])
        grid(10,3,(7,35,126,180))
    else:
        for i in range(2):
            grid(10,9,lambda b,r:((15+245*i) if not b else (292-223*i),640,290,603))
            if i==0:
                grid(9,6,(119,727,284,500),5)
                grid(8,5,(20,730,254,241))
                grid(6,4,(341,717,150,147))
            else:
                grid(10,12,(633,630,303,618),5,[0,.017,.05,.074,.248,.42,.49,.539,.623,.745,.91,1])
                grid(7,5,(687,874,73,297),7)
            grid(8,3,(669,985-627,300,196),8)
            grid(10,5,(946,632,300,331))
            grid(10,6,(946,928,300,317),5,[0,.186,.478,.682,.805,.99])
        assert fidx==len(m.polygons),(fidx,len(m.polygons))
    m.uv_layers.active_index=0;m.uv_layers[0].active_render=True
    target=new('ShaderNodeTexImage')
    im=bpy.data.images.new(o.name+'Ground',width=768,height=768,alpha=False)
    target.image=im;nt.nodes.active=target
    bpy.ops.object.bake(type='EMIT',margin=4,margin_type='EXTEND',use_clear=True,uv_layer='Paint')
    im.filepath_raw=str(P/(o.name+'Ground.png'));im.file_format='PNG';im.save()
for name in ['Smock','Limbs']:setup(bpy.data.objects[name])
