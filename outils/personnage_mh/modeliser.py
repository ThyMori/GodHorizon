# Corps du joueur : humain masculin MakeHuman (CC0) mis en T et relié aux os de modeles/personnage/ (animations Quaternius).
# Prépare : MH_DIR=<dossier> python3 -I outils/personnage_mh/modeliser.py -- --out modeles/personnage_neuf  (pip install bpy pillow numpy)
# <dossier> doit contenir base.obj et les cibles caucasian-male-young.target, universal-male-young-maxmuscle-averageweight.target
# (github.com/makehumancommunity/makehuman, makehuman/data/3dobjs et data/targets/macrodetails ; assets CC0).
# Corps du joueur : humain MakeHuman (CC0) masculin, mis en T, relié aux 65 os et aux 42 animations du modèle Quaternius.
import sys, os, random
MH=os.environ.get('MH_DIR','.')
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from geometrie import *
from PIL import Image
sortie=sys.argv[sys.argv.index("--out")+1]
MUSCLE=0.45
rng=np.random.default_rng(11)
Q,UV,F,FT,body,J,JQ=corps_t(muscle=MUSCLE)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..","modeles","personnage","personnage.gltf"))
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
ancien=bpy.data.objects["SuperHero_Male"]; face=bpy.data.objects["Face"]
bpy.data.objects.remove(bpy.data.objects["Icosphere"])
arm.data.pose_position='REST'
rem={o:n for n,o in enumerate(body)}
me=bpy.data.meshes.new("Corps"); me.from_pydata([tuple(Q[i]) for i in body],[],[[rem[i] for i in f] for f in F]); me.update()
corps=bpy.data.objects.new("Corps",me); bpy.context.collection.objects.link(corps)
uvl=me.uv_layers.new(name="UVMap")
k=0
for pol,ft in zip(me.polygons,FT):
    for li,t in zip(pol.loop_indices,ft): uvl.data[li].uv=UV[t]
for p in me.polygons: p.use_smooth=True
bpy.context.view_layer.objects.active=corps
# --- poids : copie depuis l'ancien corps, puis lissage ---
for g in ancien.vertex_groups: corps.vertex_groups.new(name=g.name)
dt=corps.modifiers.new("poids","DATA_TRANSFER"); dt.object=ancien; dt.use_vert_data=True
dt.data_types_verts={'VGROUP_WEIGHTS'}; dt.vert_mapping='POLYINTERP_NEAREST'
dt.layers_vgroup_select_src='ALL'; dt.layers_vgroup_select_dst='NAME'
bpy.ops.object.modifier_apply(modifier="poids")
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL',limit=4)
bpy.ops.object.vertex_group_normalize_all(lock_active=False)

# --- doigts : poids refaits d'après les articulations MakeHuman (les os de Quaternius n'ont pas la même main) ---
def seg_dist(P_,A,B):
    ab=B-A; t=np.clip(((P_-A)@ab)/(ab@ab),0,1); return np.linalg.norm(P_-(A+t[:,None]*ab),axis=1)
Pco=np.array([v.co[:] for v in me.vertices])
names={g.name:g.index for g in corps.vertex_groups}
anciens=[{names_[g.group]:g.weight for g in v.groups} for v in me.vertices for names_ in [{g.index:g.name for g in corps.vertex_groups}]]
for cote,suf in ((1,"l"),(-1,"r")):
    def jq(n): return Vector(JQ["joint-l-"+n])
    segs=[]  # (os, A, B)
    poignet=Vector(JQ['joint-l-hand'])
    for fn,nom in ((2,"index"),(3,"middle"),(4,"ring"),(5,"pinky"),(1,"thumb")):
        pts=[jq(f"finger-{fn}-{k}") for k in (1,2,3,4)]
        for k in range(3): segs.append((f"{nom}_0{k+1}_{suf}",pts[k],pts[k+1]))
    mcp=sum((jq(f"finger-{fn}-1") for fn in (2,3,4,5)),Vector())/4
    segs.append((f"hand_{suf}",poignet,mcp))
    X=Pco.copy(); X[:,0]*=cote
    reg=X[:,0]>poignet.x*cote*0+ (poignet.x)-0.01
    h=np.clip((X[:,0]-(poignet.x-0.01))/0.04,0,1); h=h*h*(3-2*h)
    D=np.stack([seg_dist(X,np.array([a.x,a.y,a.z]),np.array([b.x,b.y,b.z])) for (_,a,b) in segs],1)
    W=1.0/(D+0.004)**4
    for i in np.where(h>0)[0]:
        w=W[i]; top=np.argsort(-w)[:4]; w=w[top]/w[top].sum()
        nw={}
        for t,wi in zip(top,w): nw[segs[t][0]]=nw.get(segs[t][0],0)+wi*h[i]
        for n_,wo in anciens[i].items():
            if (n_.endswith("_"+suf) and n_.startswith(("hand","index","middle","ring","pinky","thumb","lowerarm"))) or n_==f"lowerarm_{suf}":
                nw[n_]=nw.get(n_,0)+wo*(1-h[i])
        for g in corps.vertex_groups:
            if g.name.endswith("_"+suf) and g.name.startswith(("hand","index","middle","ring","pinky","thumb")):
                try: g.remove([int(i)])
                except RuntimeError: pass
        tot=sum(nw.values())
        for n_,wv in nw.items(): corps.vertex_groups[n_].add([int(i)],wv/tot if tot>0 else wv,'ADD')
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL',limit=4)
bpy.ops.object.vertex_group_normalize_all(lock_active=False)

# --- os : chaque os est déplacé (sans changer son orientation) sur l'articulation MakeHuman correspondante ---
def jqv(n,cote):
    j=Vector(JQ["joint-l-"+n]); j.x*=cote; return j
cible_os={}
for cote,suf in ((1,"l"),(-1,"r")):
    cible_os.update({f"thigh_{suf}":jqv("upper-leg",cote),f"calf_{suf}":jqv("knee",cote),f"foot_{suf}":jqv("ankle",cote),f"ball_{suf}":jqv("foot-1",cote),
        f"upperarm_{suf}":jqv("shoulder",cote),f"lowerarm_{suf}":jqv("elbow",cote),f"hand_{suf}":jqv("hand",cote)})
    for fn,nom in ((2,"index"),(3,"middle"),(4,"ring"),(5,"pinky"),(1,"thumb")):
        for k in (1,2,3): cible_os[f"{nom}_0{k}_{suf}"]=jqv(f"finger-{fn}-{k}",cote)
        cible_os[f"{nom}_04_leaf_{suf}"]=jqv(f"finger-{fn}-4",cote)
bpy.context.view_layer.objects.active=arm; bpy.ops.object.mode_set(mode='EDIT')
for eb in arm.data.edit_bones: eb.use_connect=False
for nom,t in cible_os.items():
    eb=arm.data.edit_bones.get(nom)
    if eb is None: continue
    d=t-eb.head; eb.head+=d; eb.tail+=d
bpy.ops.object.mode_set(mode='OBJECT'); bpy.context.view_layer.objects.active=corps
# --- yeux (billes neuves) et sourcils (ceux de l'ancien Face, aplatis sur l'arcade) ---
from mathutils.bvhtree import BVHTree
import bmesh as bm_
face_old=face
cm0=Vector(J['joint-l-eye']); cm1=cm0*Vector((-1,1,1))
# sourcils : sommets de la matière 1
brow_idx=set(v for p in face_old.data.polygons if p.material_index==1 for v in p.vertices)
eyes=[v for p in face_old.data.polygons if p.material_index==0 for v in p.vertices]
def centre_oeil(sg):
    pts=[face_old.data.vertices[v].co for v in set(eyes) if face_old.data.vertices[v].co.x*sg>0]; return sum(pts,Vector())/len(pts)
cq=(centre_oeil(1),centre_oeil(-1)); k=(cm0-cm1).length/(cq[0]-cq[1]).length
dg=bpy.context.evaluated_depsgraph_get(); ce=corps.evaluated_get(dg)
arbre=BVHTree.FromObject(corps,dg)
mid=(cm0+cm1)/2; qm=(cq[0]+cq[1])/2
ymaxb=max(face_old.data.vertices[v].co.y for v in brow_idx)
DZB=float(os.environ.get("DZB",-0.003)); ZS=float(os.environ.get("ZS",0.7))
bz=sum(face_old.data.vertices[v].co.z for v in brow_idx)/len(brow_idx)
for v in face_old.data.vertices:
    p=mid+k*(v.co-qm)
    if v.index in brow_idx:
        zc=mid.z+k*(bz-qm.z)
        p.z=zc+(p.z-zc)*ZS+DZB
        h=arbre.ray_cast(Vector((p.x,-0.4,p.z)),Vector((0,1,0)))
        if h[0] is not None: p.y=h[0].y-0.0012+(v.co.y-ymaxb)*0.45
    v.co=p
# on retire les anciens yeux du Face (faces de la matière 0) et on ajoute deux billes
bmf=bm_.new(); bmf.from_mesh(face_old.data)
bm_.ops.delete(bmf,geom=[f for f in bmf.faces if f.material_index==0],context='FACES')
bm_.ops.delete(bmf,geom=[v for v in bmf.verts if not v.link_faces],context='VERTS')
R=0.0113
uvf=bmf.loops.layers.uv.verify()
for c in (cm0,cm1):
    bs=bm_.ops.create_uvsphere(bmf,u_segments=20,v_segments=14,radius=R)
    for vt in bs['verts']:
        vt.co=vt.co+c+Vector((0,float(os.environ.get("EDY",-0.006)),0))
    for f in set(f for vt in bs['verts'] for f in vt.link_faces):
        f.material_index=0
        for lp in f.loops:
            q=lp.vert.co-c-Vector((0,float(os.environ.get("EDY",-0.006)),0))
            lp[uvf].uv=(0.5+(q.x/0.055)*(1.0 if True else 1), 0.5+(q.z/0.055))
bmf.to_mesh(face_old.data); bmf.free()
print("EYE ok", len(face_old.data.vertices))
# groupes de poids de Face : tout sur l'os de la tête
face_old.vertex_groups.clear(); gh=face_old.vertex_groups.new(name="Head"); gh.add(list(range(len(face_old.data.vertices))),1.0,'REPLACE')
# texture de l'oeil neuve
im=np.zeros((256,256,4),np.float32); yy,xx=np.mgrid[0:256,0:256]/256.0; d=np.hypot(xx-0.5,yy-0.5); ang=np.arctan2(yy-0.5,xx-0.5)
sclera=np.array([0.92,0.89,0.85])*(1-0.15*np.clip((d-0.12)/0.1,0,1))[...,None]
fib=0.5+0.5*np.sin(ang*40+rng.random()*6)*np.sin(ang*13)
iris=(np.array([0.55,0.32,0.14])[None,None,:]*(0.7+0.6*fib)[...,None])*np.clip(1.3-d/0.1,0.5,1.0)[...,None]
iris*=np.where(d>0.085,0.45,1.0)[...,None]
mi=np.where((d<0.1)[...,None],iris,sclera); mi=np.where((d<0.036)[...,None],0.01,mi)
hl=np.hypot(xx-0.465,yy-0.465)<0.013; mi[hl]=1.0
im[...,:3]=mi; im[...,3]=1
Image.fromarray((np.clip(im,0,1)*255).astype(np.uint8)).save(sortie+"/T_Eye_Brown.png")
em=face_old.data.materials[0]; 
for n in em.node_tree.nodes:
    if n.type=='TEX_IMAGE': n.image=bpy.data.images.load(sortie+"/T_Eye_Brown.png"); n.image.colorspace_settings.name='sRGB'
bpy.data.objects.remove(ancien)
bpy.data.materials.remove(bpy.data.materials['MI_Superhero_Male'])
# --- couleurs des points ---
noms={g.index:g.name for g in corps.vertex_groups}
def zone(n):
    if n.startswith(("spine","clavicle","upperarm","lowerarm")): return 0
    if n.startswith(("pelvis","thigh","calf")): return 1
    if n.startswith(("foot","ball")): return 2
    return -1
ca=me.color_attributes.new("Col","FLOAT_COLOR","POINT")
for vt in me.vertices:
    c=[0.0,0.0,0.0,1.0]
    for g in vt.groups:
        n=noms[g.group]; z=zone(n)
        if z>=0: c[z]+=g.weight
        if n=="Head": c[3]-=g.weight
    ca.data[vt.index].color=[min(max(x,0),1) for x in c]
me.color_attributes.active_color=ca; me.color_attributes.render_color_index=me.color_attributes.find("Col")
# --- texture de peau fabriquée sur les UV de MakeHuman ---
N=int(os.environ.get("TEX",2048))
rng=np.random.default_rng(11)
tris=[]
for pol in me.polygons:
    l=list(pol.loop_indices); vs=list(pol.vertices)
    for a in range(1,len(vs)-1): tris.append((l[0],l[a],l[a+1],vs[0],vs[a],vs[a+1]))
P=np.array([v.co for v in me.vertices]); Nm=np.array([v.normal for v in me.vertices])
uvl=me.uv_layers[0]; UVa=np.array([d.uv[:] for d in uvl.data])
img_pos=np.full((N,N,3),np.nan,np.float32)
for (l0,l1,l2,v0,v1,v2) in tris:
    uv=UVa[[l0,l1,l2]]*N; xs=uv[:,0]; ys=(1-UVa[[l0,l1,l2]][:,1])*N
    x0,x1=int(max(xs.min()-1,0)),int(min(xs.max()+2,N)); y0,y1=int(max(ys.min()-1,0)),int(min(ys.max()+2,N))
    if x1<=x0 or y1<=y0: continue
    gx,gy=np.meshgrid(np.arange(x0,x1)+0.5,np.arange(y0,y1)+0.5)
    d=(ys[1]-ys[2])*(xs[0]-xs[2])+(xs[2]-xs[1])*(ys[0]-ys[2])
    if abs(d)<1e-9: continue
    a=((ys[1]-ys[2])*(gx-xs[2])+(xs[2]-xs[1])*(gy-ys[2]))/d; b=((ys[2]-ys[0])*(gx-xs[2])+(xs[0]-xs[2])*(gy-ys[2]))/d; c=1-a-b
    m=(a>=-0.02)&(b>=-0.02)&(c>=-0.02)
    pos=a[...,None]*P[v0]+b[...,None]*P[v1]+c[...,None]*P[v2]
    sub=img_pos[y0:y1,x0:x1]; sub[m]=pos[m]
# dilatation : combler les bords (coutures)
vide=np.isnan(img_pos[:,:,0])
for _ in range(4):
    for sh in ((1,0),(-1,0),(0,1),(0,-1)):
        dec_=np.roll(img_pos,sh,(0,1)); mv=np.isnan(img_pos[:,:,0])&~np.isnan(dec_[:,:,0]); img_pos[mv]=dec_[mv]
pos=np.nan_to_num(img_pos,nan=0.0)
def bruit(echelle,amp):
    g=rng.random((N//echelle,N//echelle)).astype(np.float32)
    return (np.asarray(Image.fromarray((g*255).astype(np.uint8)).resize((N,N),Image.BICUBIC)).astype(np.float32)/255-0.5)*amp
hx,hy,hz=pos[...,0],pos[...,1],pos[...,2]
base=np.array([0.68,0.51,0.43]); col=np.ones((N,N,3),np.float32)*base
col*=(1+bruit(2,0.045)+bruit(12,0.05)+bruit(64,0.06))[...,None]
# rougeur (joues, nez, oreilles, articulations), pâleur du ventre, hâle des mains et du visage
tete=(hz>1.52)
col[...,1]*=1-0.07*np.exp(-((np.abs(hx)-0.045)**2+(hz-1.65)**2)/0.0012)*tete
col[...,2]*=1-0.06*np.exp(-((np.abs(hx)-0.045)**2+(hz-1.65)**2)/0.0012)*tete
mains=(np.abs(hx)>0.69)|((hz<0.12)&False); col[mains]*=np.array([1.0,0.97,0.96])
# lèvres : autour du centre de la bouche
bouche=Vector(0,0,0) if False else None
col=np.clip(col,0,1)
Image.fromarray((col*255).astype(np.uint8)).save(sortie+"/T_Corps_Couleur.jpg",quality=92)
Image.fromarray(np.stack([ (0.5+bruit(2,0.05)+bruit(8,0.03))*255, (0.5+bruit(2,0.05)+bruit(8,0.03))*255, np.full((N,N),255.)],-1).clip(0,255).astype(np.uint8)).resize((512,512)).save(sortie+"/T_Corps_Relief.png")
rug=np.clip(0.60+bruit(4,0.25),0,1)[:512,:512]
Image.fromarray((np.stack([np.ones((512,512)),rug,np.zeros((512,512))],-1)*255).astype(np.uint8)).save(sortie+"/T_Corps_Rugosite.png")
np.save(MH+"/pos.npy",pos)
mat=bpy.data.materials.new("MI_Superhero_Male"); mat.use_nodes=True; nt=mat.node_tree; b=nt.nodes["Principled BSDF"]
def img(nom,nc):
    t=nt.nodes.new("ShaderNodeTexImage"); t.image=bpy.data.images.load(sortie+"/"+nom); t.image.colorspace_settings.name="Non-Color" if nc else "sRGB"; return t
t=img("T_Corps_Couleur.jpg",False); nt.links.new(t.outputs[0],b.inputs["Base Color"])
r=img("T_Corps_Rugosite.png",True); sp=nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(r.outputs[0],sp.inputs[0]); nt.links.new(sp.outputs[1],b.inputs["Roughness"])
rl=img("T_Corps_Relief.png",True); nm=nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(rl.outputs[0],nm.inputs[1]); nt.links.new(nm.outputs[0],b.inputs["Normal"])
me.materials.append(mat)
mo=corps.modifiers.new("Armature","ARMATURE"); mo.object=arm; corps.parent=arm
arm.data.pose_position='POSE'
print("TRIS",sum(len(p.vertices)-2 for p in me.polygons))
if "--rendre" in sys.argv:
    arm.data.pose_position='REST'
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=24; sc.render.resolution_x=900; sc.render.resolution_y=900
    w=bpy.data.worlds.new("w"); w.use_nodes=True; w.node_tree.nodes["Background"].inputs[1].default_value=1.0; sc.world=w
    l=bpy.data.lights.new("s","SUN"); l.energy=3; lo=bpy.data.objects.new("s",l); bpy.context.collection.objects.link(lo); lo.rotation_euler=(0.9,0,-0.5)
    cam=bpy.data.cameras.new("c"); cam.type='ORTHO'; co=bpy.data.objects.new("c",cam); bpy.context.collection.objects.link(co); sc.camera=co
    for n,pos_,cible_,sz in (("m_face",(0,-5,0.95),(0,0,0.95),2.0),("m_tete",(-0.8,-3,1.68),(0,0,1.68),0.36),("m_tete3",(1.5,-3,1.68),(0,0,1.68),0.36),("m_mains",(0.6,-3,1.4),(0.6,0,1.4),0.5)):
        cam.ortho_scale=sz; co.location=pos_; co.rotation_euler=(Vector(cible_)-Vector(pos_)).to_track_quat('-Z','Y').to_euler()
        sc.render.filepath=MH+"/"+n+".png"; bpy.ops.render.render(write_still=True)
else:
    bpy.ops.export_scene.gltf(filepath=sortie+"/personnage.glb",export_format='GLB',export_animations=True,export_animation_mode='ACTIONS',
        export_force_sampling=True,export_skins=True,export_yup=True,export_active_vertex_color_when_no_material=True,export_vertex_color='ACTIVE',export_all_vertex_colors=True)
