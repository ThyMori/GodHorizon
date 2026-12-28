# Corps du joueur modélisé dans Blender (bpy 5.3) : squelette de peau + subdivision + bosses, relié aux 65 os et aux 42 animations
# de modeles/personnage/ (mêmes noms d os, donc rien à recibler). Zones d habits dans COLOR_0 (R veste, V pantalon, B chaussures,
# A = 1 - part de la tête). Le maillage Face (yeux, sourcils) de l ancien modèle est gardé.
# Usage : pip install bpy ; python3 outils/modeliser_personnage.py -- --out <dossier>  (écrit personnage.glb + textures)
# Corps neuf du joueur : squelette de peau (Skin) + subdivision, déformé à la main (bosses), relié aux 65 os.
# Repère Blender : -Y = devant du personnage, +X = sa gauche, Z = haut. Pose en T comme le squelette.
import bpy, bmesh, math, sys, os
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "modeles", "personnage", "personnage.gltf"))
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
ancien=bpy.data.objects["SuperHero_Male"]
bpy.data.objects.remove(bpy.data.objects["Icosphere"])
arm.data.pose_position='REST'
def tete_os(n): return arm.data.bones[n].head_local.copy()

# --- 1. squelette de peau ---
S=[]; A=[]            # sommets (position, rx, ry) et arêtes
def v(p,rx,ry=None):
    S.append((Vector(p),rx,ry if ry is not None else rx)); return len(S)-1
def ar(a,b): A.append((a,b))
bassin=v((0,0.03,0.96),0.185,0.125)
taille=v((0,0.02,1.10),0.155,0.105); ar(bassin,taille)
ventre=v((0,0.01,1.22),0.165,0.110); ar(taille,ventre)
poitrine=v((0,0.00,1.36),0.200,0.128); ar(ventre,poitrine)
epaules=v((0,0.015,1.46),0.190,0.110); ar(poitrine,epaules)
cou=v((0,0.028,1.565),0.064,0.066); ar(epaules,cou)
base_tete=v((0,0.015,1.64),0.060,0.065); ar(cou,base_tete)
for c in (1,-1):                       # c = +1 gauche (x>0), -1 droite
    def L(n): p=tete_os(n+("_l" if c>0 else "_r")); return p
    clav=v((c*0.125,0.0,1.49),0.055); ar(epaules,clav)
    ep=L("upperarm"); epa=v(ep,0.062); ar(clav,epa)
    mid=(ep+L("lowerarm"))/2; ar_haut=v(mid,0.052); ar(epa,ar_haut)
    co=v(L("lowerarm"),0.044); ar(ar_haut,co)
    mid2=(L("lowerarm")+L("hand"))/2; av=v(mid2,0.040); ar(co,av)
    po=v(L("hand"),0.032,0.026); ar(av,po)
    pa=v(L("hand")+Vector((c*0.040,0.0,0.0)),0.012,0.012); ar(po,pa)     # paume
    for doigt,rr in (("index",0.0095),("middle",0.0100),("ring",0.0095),("pinky",0.0085)):
        a=pa
        for k in (1,2,3):
            q=L(f"{doigt}_0{k}"); w=v(q,rr); ar(a,w); a=w
        w=v(L(f"{doigt}_04_leaf"),rr*0.8); ar(a,w)
    a=po
    for k in (1,2,3):
        q=L(f"thumb_0{k}"); w=v(q,0.0115); ar(a,w); a=w
    w=v(L("thumb_04_leaf"),0.0095); ar(a,w)
    # jambe
    ha=v(L("thigh")+Vector((-c*0.010,0,0.0)),0.108); ar(bassin,ha)
    mc=(L("thigh")+L("calf"))/2+Vector((0,-0.005,0)); cu=v(mc,0.090); ar(ha,cu)
    ge=v(L("calf"),0.066); ar(cu,ge)
    mol=(L("calf")+L("foot"))/2+Vector((0,0.02,0)); mo=v(mol,0.056); ar(ge,mo)
    che=v(L("foot")+Vector((0,0.015,-0.035)),0.050); ar(mo,che)

me=bpy.data.meshes.new("CorpsNeuf")
me.from_pydata([s[0] for s in S],A,[]); me.update()
corps=bpy.data.objects.new("Corps",me); bpy.context.collection.objects.link(corps)
bpy.context.view_layer.objects.active=corps
sk=corps.modifiers.new("peau","SKIN"); sk.use_smooth_shade=True; sk.branch_smoothing=0.7
bpy.ops.object.mode_set(mode='OBJECT')
me.skin_vertices.new() if False else None
sv=me.skin_vertices[0].data
for i,(p,rx,ry) in enumerate(S):
    sv[i].radius=(rx,ry); sv[i].use_root=(i==bassin)
sub=corps.modifiers.new("sub","SUBSURF"); sub.levels=2; sub.render_levels=2
bpy.ops.object.modifier_apply(modifier="peau"); bpy.ops.object.modifier_apply(modifier="sub")
bpy.ops.object.shade_smooth()
print("corps",len(me.vertices),"sommets",len(me.polygons),"faces")


def ellips(c,r,seg=24,an=16):
    b=bmesh.new(); bmesh.ops.create_uvsphere(b,u_segments=seg,v_segments=an,radius=1.0)
    for vt in b.verts: vt.co=Vector((vt.co.x*r[0],vt.co.y*r[1],vt.co.z*r[2]))+Vector(c)
    return b
bm=bmesh.new(); bm.from_mesh(me)
def fusion(b):
    tmp=bpy.data.meshes.new("t"); b.to_mesh(tmp); bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
fusion(ellips((0,0.0,1.69),(0.096,0.108,0.122)))              # crâne
for c in (1,-1):
    fusion(ellips((c*0.772,0.055,1.447),(0.062,0.050,0.021),16,10))   # paume
    fusion(ellips((c*0.123,-0.030,0.058),(0.054,0.135,0.050),20,12))   # pied (chaussure)
bm.to_mesh(me); bm.free(); me.update()
# --- 2. bosses (déformations douces) ---
def bosse(c,r,d,sym=True):
    for s in ((1,-1) if sym else (1,)):
        cc=Vector((c[0]*s,c[1],c[2])); dd=Vector((d[0]*s,d[1],d[2]))
        for vt in me.vertices:
            k=(vt.co-cc).length/r
            if k<1: vt.co+=dd*((1-k*k)**2)
bosse((0.08,-0.095,1.37),0.095,(0,-0.030,0.0))            # pectoraux
bosse((0.045,-0.11,1.27),0.05,(0,-0.010,0.0))              # abdominaux
bosse((0.045,-0.11,1.20),0.05,(0,-0.010,0.0))
bosse((0.17,0.0,1.40),0.07,(0.010,0,0))                    # dorsaux, flancs
bosse((0.40,0.07,1.45),0.06,(0,0,0.008))                   # avant-bras
bosse((0.07,0.085,1.38),0.10,(0,0.02,0.0))                 # omoplates
bosse((0.0,-0.10,1.18),0.08,(0,-0.012,0))                  # ventre plat
bosse((0.085,0.10,0.97),0.095,(0,0.03,0.0))                # fessiers
bosse((0.09,0.01,1.52),0.11,(0.0,0,0.035))                  # trapèzes
bosse((0.19,0.065,1.47),0.07,(0.012,0,0.012))               # deltoïdes
bosse((0.05,-0.07,1.55),0.05,(0,-0.012,0))                # clavicules
bosse((0.04,0.04,1.55),0.05,(0,0.02,0.0))                 # base du cou
bosse((0.0,-0.106,1.668),0.034,(0,-0.026,-0.002))
bosse((0.0,-0.112,1.648),0.022,(0,-0.014,-0.004))
bosse((0.0,-0.100,1.616),0.026,(0,-0.012,0.0))
bosse((0.075,-0.03,1.605),0.05,(0.014,0.0,0.012))
bosse((0.0,-0.085,1.583),0.034,(0,-0.016,0.0))          # nez : arête
bosse((0.0,-0.06,1.60),0.06,(0,0.0,-0.012))             # mâchoire
bosse((0.07,-0.095,1.72),0.045,(0,-0.008,0.0))             # arcades
bosse((0.0,-0.108,1.652),0.018,(0,-0.009,0.0))             # nez : bout
bosse((0.032,-0.106,1.700),0.036,(0,0.034,0.0))            # orbites creusées (les yeux dépassent)
bosse((0.07,-0.09,1.62),0.05,(0,-0.006,0.0))               # joues
bosse((0.0,-0.09,1.595),0.04,(0,-0.010,0.0))             # menton
bosse((0.094,0.01,1.695),0.030,(0.012,0,0))                # oreilles
bosse((0.14,0.06,1.455),0.06,(0,0,0.0))
bosse((0.075,0.03,0.78),0.085,(0,0.02,0.0))                # cuisses arrière
bosse((0.12,0.03,0.43),0.07,(0,0.022,0.0))                 # mollets
bosse((0.0,0.0,0.15),0.0001,(0,0,0))
for p in me.polygons: p.use_smooth=True
me.update()
bpy.ops.object.shade_smooth()

# --- 3. poids : copie depuis l'ancien corps (le plus proche, interpolé) ---
for g in ancien.vertex_groups: corps.vertex_groups.new(name=g.name)
dt=corps.modifiers.new("poids","DATA_TRANSFER"); dt.object=ancien; dt.use_vert_data=True
dt.data_types_verts={'VGROUP_WEIGHTS'}; dt.vert_mapping='POLYINTERP_NEAREST'
dt.layers_vgroup_select_src='ALL'; dt.layers_vgroup_select_dst='NAME'
bpy.context.view_layer.objects.active=corps
bpy.ops.object.modifier_apply(modifier="poids")
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL',lock_active=False) if False else None
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL',limit=4)
bpy.ops.object.vertex_group_normalize_all(lock_active=False)
mo=corps.modifiers.new("Armature","ARMATURE"); mo.object=arm
corps.parent=arm
# --- 4. rendu de contrôle ---
ancien.hide_render=True; ancien.hide_viewport=True
bpy.data.objects["Face"].hide_render=False
sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=24; sc.cycles.device='CPU'; sc.render.resolution_x=900; sc.render.resolution_y=900
m=bpy.data.materials.new("p"); m.use_nodes=True; m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(0.62,0.42,0.33,1); m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=0.6
corps.data.materials.append(m)
w=bpy.data.worlds.new("w"); w.use_nodes=True; w.node_tree.nodes["Background"].inputs[1].default_value=1.2; sc.world=w
l=bpy.data.lights.new("s","SUN"); l.energy=3; lo=bpy.data.objects.new("s",l); bpy.context.collection.objects.link(lo); lo.rotation_euler=(math.radians(50),0,math.radians(-30))
cam=bpy.data.cameras.new("c"); co=bpy.data.objects.new("c",cam); bpy.context.collection.objects.link(co); sc.camera=co
def rendre(nom,pos,cible,ortho=2.0):
    cam.type='ORTHO'; cam.ortho_scale=ortho
    co.location=pos; d=Vector(cible)-Vector(pos); co.rotation_euler=d.to_track_quat('-Z','Y').to_euler()
    sc.render.filepath="/tmp/perso/"+nom; bpy.ops.render.render(write_still=True)
if "--" in sys.argv and "rendre" in sys.argv:
    rendre("face.png",(0,-5,0.9),(0,0,0.9)); rendre("profil.png",(5,0,0.9),(0,0,0.9))
    rendre("tete.png",(-1.5,-3,1.7),(0,0,1.65),0.45); rendre("tete3.png",(2,-3,1.7),(0,0,1.65),0.45); rendre("tetep.png",(3,0,1.7),(0,0,1.65),0.45); rendre("main.png",(0.8,-1.5,1.9),(0.8,0,1.44),0.35)


# ====== 5. finition : matière, UV, couleurs des points, textures, export ======
import random, numpy as np
from PIL import Image
sortie=sys.argv[sys.argv.index("--out")+1] if "--out" in sys.argv else None
if sortie:
    arm.data.pose_position='POSE'
    bpy.data.objects.remove(ancien); bpy.data.materials.remove(bpy.data.materials['MI_Superhero_Male'])
    dm=corps.modifiers.new('dec','DECIMATE'); dm.ratio=0.6; bpy.context.view_layer.objects.active=corps; bpy.ops.object.modifier_apply(modifier='dec')
    print('TRIS',sum(len(p.vertices)-2 for p in me.polygons))
    corps.name="Corps"; corps.data.name="Corps"
    # UV : projection intelligente
    bpy.context.view_layer.objects.active=corps
    for o in bpy.data.objects: o.select_set(o==corps)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=0.012)
    bpy.ops.object.mode_set(mode='OBJECT')
    # couleurs des points : R veste, V pantalon, B chaussures, A = 1 - part de la tête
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
    # textures de peau fabriquées (bruit fin : pores, rougeurs légères)
    rng=np.random.default_rng(7); N=1024
    def bruit(echelle,amp):
        g=rng.random((N//echelle,N//echelle)).astype(np.float32)
        im=Image.fromarray((g*255).astype(np.uint8)).resize((N,N),Image.BICUBIC)
        return (np.asarray(im).astype(np.float32)/255-0.5)*amp
    n=bruit(2,0.03)+bruit(16,0.025)+bruit(64,0.03)
    peau=np.array([0.66,0.47,0.37])
    col=np.clip(peau[None,None,:]*(1+n[:,:,None])+np.stack([bruit(64,0.04)]*1,-1)*np.array([0.5,0,0]),0,1)
    Image.fromarray((col*255).astype(np.uint8)).save(sortie+"/T_Corps_Couleur.png")
    rel=np.zeros((N,N,3),np.float32); rel[:,:,0]=0.5+bruit(2,0.06)+bruit(8,0.03); rel[:,:,1]=0.5+bruit(2,0.06)+bruit(8,0.03); rel[:,:,2]=1.0
    Image.fromarray((np.clip(rel,0,1)*255).astype(np.uint8)).save(sortie+"/T_Corps_Relief.png")
    rug=np.clip(0.62+bruit(4,0.3),0,1); Image.fromarray((np.stack([np.ones_like(rug),rug,np.zeros_like(rug)],-1)*255).astype(np.uint8)).save(sortie+"/T_Corps_Rugosite.png")
    mat=bpy.data.materials.new("MI_Superhero_Male"); mat.use_nodes=True; nt=mat.node_tree; b=nt.nodes["Principled BSDF"]
    def img(nom,nc):
        t=nt.nodes.new("ShaderNodeTexImage"); t.image=bpy.data.images.load(sortie+"/"+nom); t.image.colorspace_settings.name="sRGB" if not nc else "Non-Color"; return t
    t=img("T_Corps_Couleur.png",False); nt.links.new(t.outputs[0],b.inputs["Base Color"])
    r=img("T_Corps_Rugosite.png",True); sp=nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(r.outputs[0],sp.inputs[0]); nt.links.new(sp.outputs[1],b.inputs["Roughness"])
    rl=img("T_Corps_Relief.png",True); nm=nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(rl.outputs[0],nm.inputs[1]); nt.links.new(nm.outputs[0],b.inputs["Normal"])
    corps.data.materials.clear(); corps.data.materials.append(mat)
    bpy.ops.export_scene.gltf(filepath=sortie+"/personnage.glb",export_format='GLB',export_animations=True,export_animation_mode='ACTIONS',
        export_force_sampling=True,export_skins=True,export_yup=True,export_apply=False,export_image_format='AUTO',export_active_vertex_color_when_no_material=True,export_vertex_color='ACTIVE',export_all_vertex_colors=True)
