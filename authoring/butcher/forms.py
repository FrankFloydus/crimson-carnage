import bpy,bmesh,json,sys,math
from pathlib import Path
from mathutils import Vector as V,Matrix as M
from math import sin,cos,pi
P=Path(__file__).parent
orig=json.loads((P/'legacy.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def B(v):return V((v[0],-v[2],v[1]))
names=[b[0] for b in orig['bones']]
base=[[0,.82,0],[0,.93,0],[0,.91,.08],[0,1.56,.312],[-.173,.85,0],[-.216,.465,.05],[-.226,.115,-.028],[-.37,1.515,.025],[-.539,1.09,-.006],[-.581,.762,.145]]
base+= [[-x,y,z] for x,y,z in base[4:9]]
for j in (4,5,6,10,11,12):base[j][0]+=(.06 if j>9 else -.06)
bones=[[name,b[1],v] for name,b,v in zip(names,orig['bones'],base)]
(P/'bones.json').write_text(json.dumps(bones))
def frame():
    y=V((-.365,-.59,.72)).normalized()
    x=V((.80,.20,.57));x=(x-y*x.dot(y)).normalized()
    return M((x,y,x.cross(y))).transposed()
C=M(((1,0,0),(0,0,-1),(0,1,0)))
grip=frame()
(P/'grip.json').write_text(json.dumps([list(r) for r in grip]))
def mesh(name,verts,faces):
    m=bpy.data.meshes.new(name)
    m.from_pydata([B(v) for v in verts],[],faces);m.update()
    o=bpy.data.objects.new(name,m);sc.collection.objects.link(o)
    return o
def preserve(j,name):
    vmap={};verts=[];polys=[];src=[]
    for n in range(0,len(orig['index']),3):
        ii=orig['index'][n:n+3]
        if orig['skinIndex'][ii[0]*4]!=j:continue
        row=[]
        for i in ii:
            p=V(orig['position'][i*3:i*3+3])
            if j==3:p+=V((0,-.044,.156))
            else:p-=V((-.456,.735,.185))
            key=tuple(round(k,5) for k in p)
            if key not in vmap:vmap[key]=len(verts);verts.append(p)
            row.append(vmap[key])
        polys.append(row);src.extend(ii)
    o=mesh(name,verts,polys);m=o.data
    m.uv_layers.new(name='Paint');attr=m.attributes.new('Shade','FLOAT','CORNER');uv=m.uv_layers.active
    for l,i in enumerate(src):
        u,v=orig['uv'][i*2:i*2+2]
        uv.data[l].uv=(u*2-(1 if j==9 else 0),v*2-1)
        attr.data[l].value=orig['color'][i*3]/1.25
    o['page']=1 if j==9 else 0
    if j==9:
        o.matrix_world=M.Translation(B(base[9]))@(C@grip@C.transposed()).to_4x4()
    else:o.vertex_groups.new(name='head').add(list(range(len(verts))),1.,'REPLACE')
    return o
mask=preserve(3,'Mask')
weapon=preserve(9,'Cleaver')
palette={'apron':(.124,.114,.10),'apron_seam':(.165,.144,.123),'clot':(.258,.072,.054),'hide':(.364,.142,.114),'crease':(.218,.077,.064),'hood':(.111,.087,.07),'strap':(.156,.123,.090),'pants':(.154,.12,.10),'glove':(.76,.49,.119),'cuff':(.87,.615,.19),'amber':(.627,.374,.076),'boot':(.195,.19,.103),'sole':(.078,.06,.05),'gauntlet':(.27,.112,.083)}
def begin():
    global coords,faces,seams,tags,weights
    coords=[];faces=[];seams=set();tags=[];weights=[]
def seam(a,b):seams.add(tuple(sorted((a,b))))
def face(ids,label):
    faces.append(ids);tags.append(label)
def loft(rows,sides,region,split=(0,),block=(),fn=None):
    rings=[]
    for k,row in enumerate(rows):
        y,x,z,w,d,j=row[:6]; ring=[]
        for i in range(sides):
            ang=2*pi*i/sides-pi/2
            q=V((x+w*sin(ang),y,z+d*cos(ang)))
            if fn:q=fn(k,i,q)
            ring.append(len(coords));coords.append(q)
            weights.append({j:1} if isinstance(j,str) else j)
        rings.append(ring)
    for k,r in enumerate(rings):
        t=rings[min(k+1,len(rows)-1)]
        for i in range(sides):
            a,b=r[i],r[(i+1)%sides]
            if k in block or k in (0,len(rows)-1):seam(a,b)
            if k<len(rows)-1:
                if i in split:seam(a,t[i])
                face([a,t[i],t[(i+1)%sides],b],region(k,i) if callable(region) else region)
    face(rings[0],region(0,0) if callable(region) else region)
    face(rings[-1][::-1],region(len(rows)-2,0) if callable(region) else region)
def finish(name,page):
    o=mesh(name,coords,faces);m=o.data
    for e in m.edges:e.use_seam=e.key in seams
    bm=bmesh.new();bm.from_mesh(m);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    issues=len([ed for ed in bm.edges if not ed.is_manifold])
    print("SHAPE",name,len(bm.verts),len(bm.faces),'non-manifold',issues)
    assert not issues
    bm.to_mesh(m);bm.free();m.update()
    o['regions']=json.dumps(tags);o['page']=page
    for i,ww in enumerate(weights):
        for j,w in ww.items():
            vg=o.vertex_groups.get(j) or o.vertex_groups.new(name=j)
            vg.add([i],w,'REPLACE')
    for tag in dict.fromkeys(tags):
        ma=bpy.data.materials.get(tag) or bpy.data.materials.new(tag)
        ma.diffuse_color=(*(x**2.2 for x in palette[tag]),1)
        m.materials.append(ma)
    for p,t in zip(m.polygons,tags):p.material_index=m.materials.find(t)
    return o
# Continuous flexible garment, widened over the belly, draping nearly to the boot tops.
begin()
bot='apron';up='body'
def mix(t):return {'apron':t,'body':1-t}
def tailor(k,i,q):
    a=cos(pi*i/8-pi/2)
    if k<=3:
        q.y+=.037*max(-a,0)-.025*max(a,0)
        q.y+=.017*sin(pi*i/8-pi/2)
    if k>=7:
        q.z+=.012*sin(i*3.1+.56)*min(1.,(k-6)*.44)
    if k==11:q.y+=.012*sin(2.51*i+.21)
    return q
def cloth(k,i):
    if k==0:return 'hood'
    if k<5:
        if i>=8:
            if k==1 or i in [9+k//2,14-k//2]:return 'strap'
            return 'hide' if k<=3 else 'crease'
        if k<3:
            if i in (1,2,5,6):return 'strap'
            return 'crease' if k<2 or i in (0,7) else 'apron'
    if k>=9:return 'clot'
    return 'apron'
loft([(1.818,0,.043,.125,.211,up),(1.753,0,.016,.255,.26,up),(1.634,-.009,.0,.375,.30,up),
(1.495,-.007,.003,.421,.318,up),(1.37,0,.019,.368,.325,up),(1.23,.006,.039,.334,.347,mix(.07)),
(1.107,.01,.070,.37,.38,mix(.24)),(.965,.006,.086,.402,.401,mix(.57)),(.824,0,.085,.432,.404,mix(.86)),
(.64,0,.074,.427,.39,bot),(.493,-.006,.068,.439,.365,bot),(.363,-.007,.077,.453,.38,bot)],16,cloth,(0,8),fn=tailor)
# Short neck disappearing behind the original mask.
loft([(1.846,0,.172,.12,.12,up),(1.677,0,.183,.182,.183,up),(1.433,0,.147,.172,.144,up)],10,'hood',(0,5))
body=finish("Smock",2)
begin()
for side in [-1,1]:
    def X(x):return side*x
    arm='arm'+str(side);fore='fore'+str(side);thigh='thigh'+str(side);shin='shin'+str(side);foot='foot'+str(side)
    def muscle(k,i,p):
        p.y-=side*.017
        if k in [1,2,3]:
            p.z+=.016*cos(i*pi/5-pi/2)
        return p
    loft([(1.702,X(.314),.02,.094,.115,arm),(1.650,X(.366),.01,.147,.175,arm),(1.538,X(.403),.005,.177,.188,arm),
    (1.425,X(.437),.025,.171,.17,arm),(1.351,X(.45),.034,.136,.132,arm),(1.248,X(.489),.016,.134,.155,arm),
    (1.145,X(.524),-.007,.114,.118,arm),(1.066,X(.537),-.011,.104,.105,arm),(1.012,X(.54),.005,.077,.079,arm)],10,
    lambda k,i:'crease' if k==7 else 'hide',(0,5),fn=muscle)
    if side==-1:
        loft([(1.169,X(.526),-.016,.077,.085,fore),(1.083,X(.533),.01,.112,.119,fore),
        (1.007,X(.557),.032,.137,.135,fore),(.92,X(.561),.036,.123,.131,fore),(.795,X(.573),.094,.088,.103,fore),(.74,X(.58),.14,.073,.071,fore)],9,'hide',(0,5))
        # Folded grip about the original cleaver handle, with one continuous knuckle mass.
        def fit(k,i,v):return V(base[9])+grip@v
        loft([(.095,0,0,.073,.072,fore),(.071,-.004,0,.094,.084,fore),(.022,-.007,0,.101,.092,fore),
        (-.064,0,0,.09,.081,fore),(-.096,0,0,.057,.058,fore)],8,'gauntlet',(0,4),fn=fit)
        loft([(.075,.052,-.023,.041,.045,fore),(.045,.079,-.04,.046,.039,fore),(-.012,.077,-.059,.036,.035,fore),(-.041,.061,-.062,.026,.026,fore)],6,'gauntlet',(0,),fn=fit)
    else:
        loft([(1.172,.533,-.008,.102,.107,fore),(1.157,.546,.006,.145,.145,fore),(1.119,.548,.009,.148,.154,fore),
        (1.104,.539,.012,.132,.137,fore),(.997,.554,.044,.127,.135,fore),(.887,.574,.091,.102,.108,fore),
        (.845,.579,.108,.107,.099,fore),(.814,.579,.128,.097,.094,fore),(.754,.571,.155,.112,.106,fore),
        (.672,.561,.192,.11,.095,fore),(.58,.542,.188,.09,.062,fore),(.543,.53,.157,.058,.044,fore)],10,
        lambda k,i:'cuff' if k<3 else ('glove' if k<9 else 'amber'),(0,5),block=(3,))
        loft([(.823,.52,.154,.034,.037,fore),(.77,.486,.189,.054,.056,fore),(.721,.462,.232,.052,.042,fore),
            (.667,.452,.249,.036,.036,fore),(.641,.44,.236,.021,.022,fore)],7,'glove',(0,))
    def X(x):return side*(x+.06)
    def toe(k,i,q):
        q.x+=side*.147*(q.z+.028)
        return q
    loft([(.83,X(.178),.006,.125,.136,thigh),(.578,X(.207),.045,.126,.136,thigh),(.435,X(.218),.048,.108,.111,thigh)],8,'pants',(0,))
    loft([(.512,X(.216),.042,.125,.136,shin),(.451,X(.218),.039,.137,.143,shin),(.325,X(.225),.001,.127,.128,shin),
        (.175,X(.226),-.021,.105,.116,shin),(.107,X(.226),-.014,.097,.106,shin)],10,'boot',(0,5))
    loft([(.225,X(.226),-.021,.091,.104,foot),(.163,X(.226),-.004,.121,.142,foot),
          (.109,X(.233),.04,.143,.206,foot),(.055,X(.236),.041,.144,.22,foot),(.04,X(.236),.041,.149,.224,foot),(0,X(.236),.041,.146,.221,foot)],10,lambda k,i:'boot' if k<3 else 'sole',(0,5),fn=toe)
limbs=finish("Limbs",3)
parts=[body,limbs]
sc.render.engine='BLENDER_WORKBENCH'
sc.display.shading.light='STUDIO';sc.display.shading.studio_light='paint.sl'
sc.display.shading.color_type='SINGLE';sc.display.shading.single_color=(.54,.48,.41)
sc.display.shading.show_cavity=True;sc.display.shading.cavity_type='BOTH'
sc.render.resolution_x=560;sc.render.resolution_y=480;sc.render.resolution_percentage=100
def view(mode):
    bpy.ops.object.camera_add()
    cam=bpy.context.object;sc.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=2.49
    for i,p in enumerate([(0,-5,1.42),(-5,0,1.07),(2,5,1.7),(-3,-4,1.52)]):
        cam.location=V(p)
        cam.rotation_euler=(V((-.08,-.105,1.0))-cam.location).to_track_quat('-Z','Y').to_euler()
        sc.render.filepath=str(P/(mode+str(i)+'.png'))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam,do_unlink=True)
if 'clay' in sys.argv:
    view('clay')
    sc.display.shading.color_type='MATERIAL'
    view('base')
    bpy.ops.wm.save_as_mainfile(filepath=str(P/'shape.blend'))
else:exec((P/'pack.py').read_text())





