# Géométrie : corps MakeHuman masculin, mis à l'échelle et en T (repère Blender : -Y devant, +X gauche, Z haut).
import os
MH=os.environ.get('MH_DIR','.')
import sys; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from charger import *
def lisser(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def rot_vers(u,d):
    """Matrice de rotation envoyant u sur d."""
    u=u/np.linalg.norm(u); d=d/np.linalg.norm(d); v=np.cross(u,d); c=float(np.dot(u,d)); s=np.linalg.norm(v)
    if s<1e-9: return np.eye(3)
    k=v/s; K=np.array([[0,-k[2],k[1]],[k[2],0,-k[0]],[-k[1],k[0],0]]); a=math.atan2(s,c)
    return np.eye(3)+math.sin(a)*K+(1-math.cos(a))*K@K
def rot_axe(k,a):
    k=k/np.linalg.norm(k); K=np.array([[0,-k[2],k[1]],[k[2],0,-k[0]],[-k[1],k[0],0]])
    return np.eye(3)+math.sin(a)*K+(1-math.cos(a))*K@K
def dist_segment(P,A,B):
    ab=B-A; t=np.clip(((P-A)@ab)/(ab@ab),0,1); return np.linalg.norm(P-(A+t[:,None]*ab),axis=1)
def corps_t(muscle=0.45,hauteur=1.81,debug=False):
    V,UV,F,FT=charger_mh(); V=homme(V,muscle)
    grp={};g=None
    for l in open(MH+'/base.obj'):
        if l.startswith('g '): g=l.split()[1]
        elif l.startswith('f '): grp.setdefault(g,set()).update(int(t.split('/')[0])-1 for t in l.split()[1:])
    def centre(n): return V[list(grp[n])].mean(0)
    J={n:centre(n) for n in grp if n.startswith('joint-l-') and not 'toe' in n}
    body=sorted(set(i for f in F for i in f))
    zmin=V[body][:,1].min(); zmax=V[body][:,1].max(); s=hauteur/(zmax-zmin)
    def M(p): p=np.atleast_2d(p); return np.stack([p[:,0],-p[:,2],p[:,1]-zmin],1)*s
    P=M(V); J={k:M(v)[0] for k,v in J.items()}
    S=J['joint-l-shoulder']; E=J['joint-l-elbow']; W=J['joint-l-hand']
    th1=(J.get('joint-l-finger-1-1'),J.get('joint-l-finger-5-1'))
    if debug: print("S,E,W",S.round(3),E.round(3),W.round(3),"long",np.linalg.norm(E-S).round(3),np.linalg.norm(W-E).round(3))
    # bras gauche vers le T (le droit par symétrie en x)
    Q=P.copy()
    for cote in (1,-1):
        S_=S; E_=E; W_=W
        d=np.array([1.0,0,0])
        R1=rot_vers(E_-S_,d)
        E1=S_+R1@(E_-S_); W1=S_+R1@(W_-S_)
        R2=rot_vers(R1@(W_-E_),d)       # l'avant-bras aussi à l'horizontale
        # roll : pouce vers l'avant-bas
        pouce=(th1[0]-th1[1])
        pv=R2@R1@pouce
        cur=np.array([pv[1],pv[2]]); tgt=np.array([-1.0,-0.3])
        roll=math.atan2(tgt[1],tgt[0])-math.atan2(cur[1],cur[0])
        roll+=math.radians(float(os.environ.get("ROLLADD",0)))
        Rr=rot_axe(np.array([1.0,0,0]),roll)
        if debug: print("roulis deg",math.degrees(roll))
        X=P.copy(); X[:,0]*=cote
        uw=(W_-E_)/np.linalg.norm(W_-E_); da=np.minimum(dist_segment(X,S_,E_),dist_segment(X,E_,W_+0.30*uw))
        proj=(X-S_)@(E_-S_)/np.linalg.norm(E_-S_)
        d1=dist_segment(X,S_,E_); d2=dist_segment(X,E_,W_+0.30*uw)
        a=np.maximum((1-lisser(0.06,0.13,d1))*lisser(-0.03,0.05,proj),(1-lisser(0.10,0.18,d2))*lisser(-0.02,0.04,(X-E_)@uw))
        a=np.maximum(a,(1-lisser(0.20,0.28,np.linalg.norm(X-W_,axis=1)))*(X[:,0]>W_[0]-0.12))
        # coude : 0 en haut, 1 en bas
        u2=(W_-E_)/np.linalg.norm(W_-E_)
        pe=(X-E_)@u2; we=lisser(-0.04,0.05,pe)
        # roulis progressif sur l'avant-bras
        pr=lisser(0.0,1.0,(X-E_)@u2/np.linalg.norm(W_-E_))
        up=S_+(X-S_)@R1.T
        low=E1+((X-E_)@R1.T)@R2.T
        # roulis autour de l'axe de l'avant-bras (horizontal en E1)
        def avec_roulis(pt,w):
            r=pt-E1; Rw=rot_axe(np.array([1.0,0,0]),roll*w); return E1+r@Rw.T
        low=np.array([avec_roulis(low[i],pr[i]) for i in range(len(low))]) if False else low
        # roulis vectorisé
        ang=roll*pr*float(os.environ.get("RK",0)); c=np.cos(ang); sn=np.sin(ang); r=low-E1
        low=E1+np.stack([r[:,0],r[:,1]*c-r[:,2]*sn,r[:,1]*sn+r[:,2]*c],1)
        arm=up*(1-we[:,None])+low*we[:,None]
        Xn=X+(arm-X)*a[:,None]; Xn[:,0]*=cote
        mask=(X[:,0]>0.0) if True else None
        idx=(P[:,0]*cote>0.0)
        Q[idx]=np.where(idx[:,None],Xn,Q)[idx]
    JQ={n:Q[list(grp[n])].mean(0) for n in grp if n.startswith('joint-')}
    return Q,UV,F,FT,body,J,JQ
