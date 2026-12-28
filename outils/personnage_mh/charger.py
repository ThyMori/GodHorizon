import os
MH=os.environ.get('MH_DIR','.')   # dossier avec base.obj et les .target de MakeHuman
import bpy, numpy as np, math, sys
from mathutils import Vector
def charger_mh(chemin=MH+"/base.obj"):
    V=[];UV=[];F=[];FT=[];g=None
    for l in open(chemin):
        if l.startswith('v '): V.append(list(map(float,l.split()[1:4])))
        elif l.startswith('vt '): UV.append(list(map(float,l.split()[1:3])))
        elif l.startswith('g '): g=l.split()[1]
        elif l.startswith('f ') and g=='body':
            t=[x.split('/') for x in l.split()[1:]]
            F.append([int(a[0])-1 for a in t]); FT.append([int(a[1])-1 for a in t])
    return np.array(V),np.array(UV),F,FT
def cible(f):
    d={}
    for l in open(f):
        if l.startswith('#') or not l.strip(): continue
        p=l.split(); d[int(p[0])]=(float(p[1]),float(p[2]),float(p[3]))
    return d
def homme(V,muscle=0.45):
    V=V.copy()
    for f,w in ((MH+"/caucasian-male-young.target",1.0),(MH+"/universal-male-young-maxmuscle-averageweight.target",muscle)):
        for i,(a,b,c) in cible(f).items(): V[i]+=w*np.array((a,b,c))
    return V
