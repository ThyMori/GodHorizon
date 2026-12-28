# Cheveux du joueur : cartes de mèches (rubans à texture de brins) modélisées sur le crâne du corps MakeHuman.
# Un fichier glb par coiffure dans modeles/cheveux/. Repère Blender : -Y devant, Z haut (export glTF Y haut).
import sys, os, math, random
MH=os.environ.get('MH_DIR','.')
sys.path.insert(0,os.environ.get('GEO_DIR','/home/user/godhorizon/outils/personnage_mh'))
from geometrie import *
from mathutils.bvhtree import BVHTree
from PIL import Image
sortie=sys.argv[sys.argv.index("--out")+1]
styles=sys.argv[sys.argv.index("--styles")+1].split(",") if "--styles" in sys.argv else ["courte","mi_longue","longue","queue","crete","frisee"]
rendre="--rendre" in sys.argv
Q,UV,F,FT,body,J,JQ=corps_t(muscle=0.45)
rem={o:n for n,o in enumerate(body)}
verts=[tuple(Q[i]) for i in body]; polys=[[rem[i] for i in f] for f in F]
arbre=BVHTree.FromPolygons(verts,polys)
C=Vector((0,-0.052,1.715))              # centre du crâne
def dirv(phi,theta): return Vector((math.sin(phi)*math.cos(theta),-math.cos(phi)*math.cos(theta),math.sin(theta)))
def peau(phi,theta,h=0.0):
    d=dirv(phi,theta); h_=arbre.ray_cast(C+d*0.4,-d)
    if h_[0] is None: return None
    return h_[0]+h_[1]*h, h_[1]
HAIRLINE={ 'courte':[36,30,22,2], 'mi_longue':[42,28,-2,-26], 'longue':[42,30,8,-30], 'queue':[38,30,22,6], 'frisee':[16,18,10,-4], 'crete':[34,26,16,4]}
def ligne(bord,phi):
    a=abs(math.degrees(((phi+math.pi)%(2*math.pi))-math.pi)); pts=[0,60,100,180]
    for i in range(3):
        if a<=pts[i+1]:
            t=(a-pts[i])/(pts[i+1]-pts[i]); t=t*t*(3-2*t); return math.radians(bord[i]+(bord[i+1]-bord[i])*t)
    return math.radians(bord[3])
rng=random.Random(5)
class Carte: pass
def ruban(pts,largeurs,nrm,cote_ref,rv,rv2=1.0):
    """pts : points de la mèche ; largeurs par point ; nrm : normales ; renvoie (sommets, uv, couleurs, faces)."""
    V=[];U=[];Cc=[];Fa=[]
    n=len(pts)
    for k,p in enumerate(pts):
        t=(pts[min(k+1,n-1)]-pts[max(k-1,0)]).normalized()
        s=t.cross(nrm[k]); 
        if s.length<1e-6: s=Vector((1,0,0))
        s.normalize()
        w=largeurs[k]/2
        v=k/(n-1)
        V+= [p-s*w, p+s*w]; U+=[(0,1-v),(1,1-v)]
        g=(0.50+0.50*v)*rv
        Cc+=[(g,g,g,1),(g,g,g,1)]
    for k in range(n-1): Fa.append((2*k,2*k+1,2*k+3,2*k+2))
    return V,U,Cc,Fa
def construire(nom):
    random.seed(7); cartes=[]
    bord=HAIRLINE[nom]
    nb={'courte':420,'mi_longue':520,'longue':560,'queue':420,'frisee':620,'crete':160}[nom]
    long_={'courte':0.050,'mi_longue':0.115,'longue':0.30,'queue':0.05,'frisee':0.060,'crete':0.060}[nom]
    larg={'courte':0.022,'mi_longue':0.026,'longue':0.030,'queue':0.022,'frisee':0.030,'crete':0.020}[nom]
    for i in range(nb):
        phi=rng.uniform(-math.pi,math.pi)
        if nom=='crete': phi=rng.choice([0,math.pi])+rng.uniform(-0.18,0.18)
        th_h=ligne(bord,phi)
        if nom=='crete': th=rng.uniform(math.radians(5),math.radians(80))
        else: th=rng.uniform(th_h-math.radians(4),math.radians(86))
        h=rng.uniform(0.003,0.011)
        h0=peau(phi,th,h)
        if h0 is None: continue
        L=long_*rng.uniform(0.8,1.25)
        devant=abs(math.degrees(((phi+math.pi)%(2*math.pi))-math.pi))<75
        if devant and nom in('mi_longue','longue'): L=0.05*rng.uniform(0.8,1.2)
        lw_=1.0
        if devant and nom in('courte','mi_longue','longue','queue'): L=long_*rng.uniform(0.9,1.0) if nom in('courte','queue') else L; lw_=1.5
        pts=[];nr=[]
        N=9
        ph=phi; t_=th; extra=0.0; dep=h0[0]
        gather=Vector((0,0.075,1.725))
        for k in range(N):
            f=k/(N-1)
            if nom=='crete':
                p0,n0=peau(phi,th,0.0)
                up=Vector((0,0.15,1)).normalized()
                dd=(n0*(1-f*0.5)+up*(f*0.5+0.2)).normalized()
                pt=p0+dd*(0.060*f*rng.uniform(0.9,1.1))*(1.0 if k else 0.1)+Vector((0,0.018*f*f,0))
                pts.append(pt); nr.append(Vector((1,0,0))); continue
            if nom=='frisee':
                p0,n0=peau(phi,th,0.0)
                a=f*math.pi*2.2+i
                tang=n0.cross(Vector((0,0,1))); 
                if tang.length<1e-4: tang=Vector((1,0,0))
                tang.normalize(); bit=n0.cross(tang)
                pt=p0+n0*(0.004+0.050*f)+ (tang*math.cos(a)+bit*math.sin(a))*0.014*f
                pts.append(pt); nr.append(n0); continue
            if nom=='queue':
                # sur le crâne : vers le point de rassemblement ; puis la queue pend
                pass
            ds=L/(N-1)
            if nom=='queue':
                pass
            # avance le long du méridien (vers le bas), en suivant la surface tant qu'elle existe
            if extra==0.0:
                tn=t_-ds/0.105
                ph=phi+0.35*math.sin(phi)*(th-tn)*0.5 if nom in('courte','mi_longue','longue') else phi
                if tn<math.radians(-6) and nom in('mi_longue','longue') and not devant:
                    extra=1.0
                else:
                    t_=tn
                    q=peau(ph,t_,h*(0.7+0.6*f))
                    if q is None: extra=1.0
                    else:
                        pts.append(q[0]); nr.append(q[1]); dep=q[0]; continue
            # chute libre : verticale, légèrement écartée
            if not pts: break
            last=pts[-1]; 
            out=Vector((last.x,last.y+0.052,0)).normalized()
            pt=last+Vector((0,0,-ds))+out*ds*0.10
            # reste hors du cou et des épaules
            if pt.z<1.56: pt=Vector((pt.x*1.0,max(pt.y,0.052) if last.y>0.0 else pt.y,pt.z))
            pts.append(pt); nr.append(out)
        if len(pts)<3: continue
        # point de départ inclus
        if nom=='crete' or nom=='frisee': pass
        lg=[larg*lw_*(1-0.55*(k/(len(pts)-1))**1.5)*rng.uniform(0.9,1.1) if True else 0 for k in range(len(pts))]
        cartes.append(ruban(pts,lg,nr,None,rng.uniform(0.85,1.1)))
    if nom=='queue':
        for i in range(70):
            a=rng.uniform(0,2*math.pi); r=rng.uniform(0,0.022)
            p0=Vector((math.cos(a)*r,0.050+math.sin(a)*r*0.6,1.742+rng.uniform(-0.01,0.015)))
            Lq=rng.uniform(0.17,0.25); pts=[];nr=[]
            for k in range(9):
                f=k/8
                pts.append(p0+Vector((math.cos(a)*0.012*f,0.022*f*(1-0.6*f)+0.01*math.sin(f*3+a),-Lq*f)))
                nr.append(Vector((0,1,0.2)).normalized())
            lg=[0.026*(1-0.5*(k/8)**1.4) for k in range(9)]
            cartes.append(ruban(pts,lg,nr,None,rng.uniform(0.85,1.1)))
    return cartes
def sous_calotte(nom):
    """Coque opaque sombre sous les mèches (le cuir chevelu ne doit pas se voir entre elles)."""
    bord=HAIRLINE[nom]; V=[];Cc=[];Fa=[]
    NP=48; NT=12
    for a in range(NP):
        phi=-math.pi+2*math.pi*a/NP
        th_h=ligne(bord,phi)+math.radians(2)
        for b in range(NT+1):
            th=th_h+(math.radians(88)-th_h)*b/NT
            if nom=='crete' and not (abs(phi)<0.22 or abs(abs(phi)-math.pi)<0.22): th=math.radians(89)  # replié au sommet : invisible
            q=peau(phi,th,0.0025)
            V.append(q[0] if q else Vector((0,0,0))); Cc.append((0.38,0.38,0.38,1))
    for a in range(NP):
        for b in range(NT):
            a2=(a+1)%NP; Fa.append((a*(NT+1)+b,a2*(NT+1)+b,a2*(NT+1)+b+1,a*(NT+1)+b+1))
    return V,Cc,Fa
def texture_brins(chemin):
    W,H=256,512; rg=np.random.default_rng(3); a=np.zeros((H,W),np.float32)
    for c in range(9):
        x0=rg.uniform(0,W); lw=rg.uniform(10,22)
        for s in range(14):
            x=x0+rg.normal(0,lw*0.35); 
            for y in range(H):
                v=y/H; xx=x+8*math.sin(v*6+c)+rg.normal(0,0.2)
                w=max(0.8,2.2*(1-v)**0.7+0.5)
                lo,hi=int(xx-w),int(xx+w)+1
                for xi in range(lo,hi):
                    if 0<=xi<W: a[y,xi]=max(a[y,xi],1.0 if v<0.97 else 0)
    mask=np.clip(a,0,1)
    # enveloppe : la mèche s'effile vers la pointe
    yy=np.arange(H)[:,None]/H; xx=np.arange(W)[None,:]/W
    env=np.clip((1-np.abs(xx-0.5)*2)/np.clip(1.0-0.55*yy,0.35,1.0),0,1)>0.0
    alpha=(mask*env).astype(np.float32)
    lum=0.85+0.15*rg.random((H,W)).astype(np.float32)
    img=np.zeros((H,W,4),np.uint8); img[...,0]=img[...,1]=img[...,2]=(lum*255).astype(np.uint8); img[...,3]=(alpha*255).astype(np.uint8)
    Image.fromarray(img,'RGBA').save(chemin)
tex=sortie+"/T_Cheveux_Brins.png"
if not os.path.exists(tex): texture_brins(tex)
def exporter(nom):
    cartes=construire(nom)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # mèches
    Vs=[];Us=[];Cs=[];Fs=[]
    for (V,U,Cc,Fa) in cartes:
        o=len(Vs); Vs+=V; Us+=U; Cs+=Cc; Fs+=[tuple(i+o for i in f) for f in Fa]
    me=bpy.data.meshes.new("Meches"); me.from_pydata([tuple(v) for v in Vs],[],Fs); me.update()
    uv=me.uv_layers.new(name="UVMap")
    for pol in me.polygons:
        for li,vi in zip(pol.loop_indices,pol.vertices): uv.data[li].uv=Us[vi]
    ca=me.color_attributes.new("Col","FLOAT_COLOR","POINT")
    for i,c in enumerate(Cs): ca.data[i].color=c
    me.color_attributes.active_color=ca
    for p in me.polygons: p.use_smooth=True
    o1=bpy.data.objects.new("Meches",me); bpy.context.collection.objects.link(o1)
    m1=bpy.data.materials.new("MI_Cheveux"); m1.use_nodes=True; nt=m1.node_tree; b=nt.nodes["Principled BSDF"]
    t=nt.nodes.new("ShaderNodeTexImage"); t.image=bpy.data.images.load(tex); t.image.colorspace_settings.name="sRGB"
    cm=nt.nodes.new("ShaderNodeVertexColor"); cm.layer_name="Col"
    mul=nt.nodes.new("ShaderNodeMix"); mul.data_type='RGBA'; mul.blend_type='MULTIPLY'; mul.inputs[0].default_value=1.0
    nt.links.new(t.outputs[0],mul.inputs[6]); nt.links.new(cm.outputs[0],mul.inputs[7]); nt.links.new(mul.outputs[2],b.inputs["Base Color"])
    nt.links.new(t.outputs[1],b.inputs["Alpha"]); b.inputs["Roughness"].default_value=0.55
    try: m1.blend_method='CLIP'; m1.alpha_threshold=0.5
    except Exception: pass
    try: m1.surface_render_method='DITHERED'
    except Exception: pass
    me.materials.append(m1)
    # sous-calotte
    V,Cc,Fa=sous_calotte(nom)
    me2=bpy.data.meshes.new("Calotte"); me2.from_pydata([tuple(v) for v in V],[],Fa); me2.update()
    ca2=me2.color_attributes.new("Col","FLOAT_COLOR","POINT")
    for i,c in enumerate(Cc): ca2.data[i].color=c
    me2.color_attributes.active_color=ca2
    for p in me2.polygons: p.use_smooth=True
    o2=bpy.data.objects.new("Calotte",me2); bpy.context.collection.objects.link(o2)
    m2=bpy.data.materials.new("MI_Calotte"); m2.use_nodes=True; b2=m2.node_tree.nodes["Principled BSDF"]
    cm2=m2.node_tree.nodes.new("ShaderNodeVertexColor"); cm2.layer_name="Col"; m2.node_tree.links.new(cm2.outputs[0],b2.inputs["Base Color"]); b2.inputs["Roughness"].default_value=0.7
    me2.materials.append(m2)
    print(nom,"cartes",len(cartes),"tris",len(me.polygons)*2+len(me2.polygons)*2)
    if rendre:
        sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=24; sc.render.resolution_x=700; sc.render.resolution_y=700
        # tête de contexte
        me3=bpy.data.meshes.new("T"); me3.from_pydata(verts,[],polys); me3.update(); o3=bpy.data.objects.new("T",me3); bpy.context.collection.objects.link(o3)
        mt=bpy.data.materials.new("p"); mt.use_nodes=True; mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(0.55,0.38,0.30,1); me3.materials.append(mt)
        for p in me3.polygons: p.use_smooth=True
        w=bpy.data.worlds.new("w"); w.use_nodes=True; w.node_tree.nodes["Background"].inputs[1].default_value=1.0; sc.world=w
        l=bpy.data.lights.new("s","SUN"); l.energy=3; lo=bpy.data.objects.new("s",l); bpy.context.collection.objects.link(lo); lo.rotation_euler=(0.9,0,-0.5)
        cam=bpy.data.cameras.new("c"); cam.type='ORTHO'; co=bpy.data.objects.new("c",cam); bpy.context.collection.objects.link(co); sc.camera=co
        for n,pos,cib,sz in (("face",(0,-3,1.62),(0,0,1.62),0.7),("trois",(1.6,-2.4,1.66),(0,0,1.62),0.7),("dos",(0,3,1.62),(0,0,1.62),0.7),("profil",(3,0,1.62),(0,0,1.62),0.7)):
            cam.ortho_scale=sz; co.location=pos; co.rotation_euler=(Vector(cib)-Vector(pos)).to_track_quat('-Z','Y').to_euler()
            sc.render.filepath=f"/tmp/hair/{nom}_{n}.png"; bpy.ops.render.render(write_still=True)
    else:
        bpy.ops.export_scene.gltf(filepath=f"{sortie}/{nom}.glb",export_format='GLB',export_yup=True,export_apply=False,export_active_vertex_color_when_no_material=True,export_vertex_color='ACTIVE',export_all_vertex_colors=True)
for nom in styles: exporter(nom)
