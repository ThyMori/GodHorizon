# Fabrique le voilier de type Joshua (Moitessier) pour GodHorizon : modeles/voilier/joshua.glb (coque, rouf creux, interieur, collision, reperes, lampes).
# Usage : pip install bpy ; python outils/fabriquer_voilier.py -- <dossier de sortie>   (ecrit joshua.glb, joshua.blend et des rendus de controle)
# Repere Blender : +Y = proue, +X = tribord, Z = haut, 1 unite = 1 m, flottaison z = 0 (dans Godot : -Z = avant du bateau).
import bpy, bmesh, math, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sortie = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

def matiere(nom, couleur, rug=0.6, metal=0.0, emet=0.0):
    m = bpy.data.materials.new(nom); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*couleur, 1)
    b.inputs["Roughness"].default_value = rug
    b.inputs["Metallic"].default_value = metal
    if emet:
        b.inputs["Emission Color"].default_value = (*couleur, 1); b.inputs["Emission Strength"].default_value = emet
    return m

M = {
 "coque": matiere("Coque_acier_peint", (0.80, 0.78, 0.70), 0.45),
 "bande": matiere("Bande_flottaison", (0.10, 0.18, 0.30), 0.5),
 "carene": matiere("Carene_antifouling", (0.35, 0.08, 0.06), 0.8),
 "pont": matiere("Pont_teck", (0.45, 0.30, 0.15), 0.8),
 "roof": matiere("Rouf_clair", (0.85, 0.82, 0.74), 0.5),
 "vitre": matiere("Vitres", (0.03, 0.05, 0.07), 0.15),
 "mat": matiere("Mats_alu", (0.62, 0.64, 0.66), 0.35, 0.8),
 "bois": matiere("Bois_vernis", (0.35, 0.18, 0.07), 0.5),
 "voile": matiere("Voiles_ferlees", (0.78, 0.68, 0.50), 0.9),
 "inox": matiere("Inox", (0.75, 0.76, 0.78), 0.25, 1.0),
 "gree": matiere("Greement", (0.12, 0.12, 0.12), 0.7),
 "sole": matiere("Plancher_teck_clair", (0.55, 0.40, 0.22), 0.7),
 "cloison": matiere("Cloisons_peintes", (0.88, 0.85, 0.76), 0.6),
 "matelas": matiere("Matelas_toile", (0.20, 0.28, 0.40), 0.95),
 "blanc": matiere("Blanc_carte", (0.92, 0.92, 0.88), 0.9),
 "noir": matiere("Noir_mat", (0.03, 0.03, 0.03), 0.6),
 "lampe": matiere("Lampe", (1.0, 0.82, 0.5), 0.5, 0.0, 2.0),
}
colliders, interieur = [], []      # objets de collision de marche / objets d'aménagement (pour les rendus)

def objet(nom, me, mat):
    o = bpy.data.objects.new(nom, me); bpy.context.collection.objects.link(o)
    me.materials.append(M[mat]); return o

def depuis_mailles(nom, sommets, faces, mat):
    me = bpy.data.meshes.new(nom); me.from_pydata(sommets, [], faces); me.update()
    return objet(nom, me, mat)

def appliquer(o, mod):
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier=mod.name)

def solide(nom, sommets, faces, mat, ep=0.04):
    """surface ouverte -> coque creuse d'épaisseur ep, orientée vers l'extérieur (Solidify vers l'intérieur)"""
    o = depuis_mailles(nom, sommets, faces, mat)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    c = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    n = sum(1 if f.normal.dot(f.calc_center_median() - c) > 0 else -1 for f in bm.faces)
    if n < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(o.data); bm.free()
    mod = o.modifiers.new("ep", "SOLIDIFY"); mod.thickness = ep; mod.offset = -1
    appliquer(o, mod); return o

def bx(nom, x0, x1, y0, y1, z0, z1, mat, col=True, inte=True):
    """boîte alignée sur les axes"""
    s = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    o = depuis_mailles(nom, s, f, mat)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    if col: colliders.append(o)
    if inte: interieur.append(o)
    return o

def cyl(nom, x, y, z0, z1, r, mat, col=False, seg=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r, depth=z1 - z0, location=(x, y, (z0 + z1) / 2))
    o = bpy.context.object; o.name = nom; o.data.materials.append(M[mat])
    if col: colliders.append(o)
    interieur.append(o); return o

def dalle_plan(nom, quads, z_haut, mat, ep=0.05, col=True, inte=True):
    """plaque horizontale : liste de quads (x0,x1,y0,y1), dessus à z_haut"""
    s, f = [], []
    for (x0, x1, y0, y1) in quads:
        k = len(s); s += [(x0, y0, z_haut), (x1, y0, z_haut), (x1, y1, z_haut), (x0, y1, z_haut)]; f.append((k, k + 1, k + 2, k + 3))
    o = depuis_mailles(nom, s, f, mat)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=ep)
    zmax = max(v.co.z for v in bm.verts)
    for v in bm.verts: v.co.z += z_haut - zmax
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data); bm.free()
    if col: colliders.append(o)
    if inte: interieur.append(o)
    return o

def dalle_bande(nom, stations, z_haut, mat, ep=0.05, col=True, inte=True):
    """plaque horizontale : stations [(y, x0, x1)] reliées par des sommets partagés"""
    sv_, sf_ = [], []
    for (y, x0, x1) in stations: sv_ += [(x0, y, z_haut), (x1, y, z_haut)]
    for i in range(len(stations) - 1): sf_.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
    o = depuis_mailles(nom, sv_, sf_, mat)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=ep)
    zmax = max(v.co.z for v in bm.verts)
    for v in bm.verts: v.co.z += z_haut - zmax
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    if col: colliders.append(o)
    if inte: interieur.append(o)
    return o

# ---------- COQUE (sections transversales) ----------
L, B = 12.1, 3.35
N, P = 41, 15
camber = 0.14
def gabarit(t):
    y = (t - 0.5) * L
    if t < 0.5: f = 0.40 + 0.60 * math.sin(t / 0.5 * math.pi / 2) ** 0.8
    else:       f = math.cos((t - 0.5) / 0.5 * math.pi / 2) ** 0.75
    demi = B / 2 * f
    sheer = 0.82 + 0.42 * ((abs(y) / (L / 2)) ** 2) * (1.0 if y > 0 else 0.5)
    fond = -0.62 * (1 - (abs(y) / (L / 2)) ** 3.2) - 0.05
    return y, max(demi, 0.0), sheer, fond

def section(t):
    y, demi, sheer, fond = gabarit(t)
    zmid = (sheer + fond) * 0.46
    pts = []
    for i in range(P):
        a = i / (P - 1) * math.pi / 2
        pts.append((demi * math.sin(a), zmid - (zmid - fond) * math.cos(a)))
    for k in (0.35, 0.7, 1.0):
        pts.append((demi * (1 - 0.06 * k), zmid + (sheer - zmid) * k))
    return y, pts

secs = [section(i / (N - 1)) for i in range(N)]
ys = [s[0] for s in secs]; dps = [s[1][-1][0] for s in secs]; zps = [s[1][-1][1] for s in secs]
def hauteur_pont(y):
    t = min(max(y / L + 0.5, 0), 1); return gabarit(t)[2] + camber
def zdeck(i, f): return zps[i] + camber * (1 - f * f)     # pont à la fraction f de la demi-largeur

FD = (0.25, 0.5, 0.62, 0.75)   # lignes de maillage du pont entre l'axe et le plat-bord
sommets, faces = [], []
for i, (y, pts) in enumerate(secs):
    dp, zp = pts[-1]
    prof = [(0.0, y, zp + camber)]
    prof += [(dp * f, y, zp + camber * (1 - f * f)) for f in FD]
    prof += [(x, y, z) for (x, z) in reversed(pts)]
    prof += [(-x, y, z) for (x, z) in pts[1:]]
    prof += [(-dp * f, y, zp + camber * (1 - f * f)) for f in reversed(FD)]
    sommets += prof
W = len(sommets) // N
for i in range(N - 1):
    for j in range(W):
        a = i * W + j; b = i * W + (j + 1) % W
        faces.append((a, b, b + W, a + W))
coque = depuis_mailles("Coque", sommets, faces, "coque")
bm = bmesh.new(); bm.from_mesh(coque.data); bm.verts.ensure_lookup_table()
for i in (0, N - 1): bm.faces.new([bm.verts[i * W + j] for j in range(W)])
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
cc = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
if sum(1 if f.normal.dot(f.calc_center_median() - cc) > 0 else -1 for f in bm.faces) < 0:
    bmesh.ops.reverse_faces(bm, faces=bm.faces)      # normales vers l'extérieur
bm.to_mesh(coque.data); bm.free()
# étrave inclinée, arrière à voûte : les points bas reculent / avancent, le pont ne bouge pas
for v in coque.data.vertices:
    tt = min(max(v.co.y / L + 0.5, 0), 1); sh = gabarit(tt)[2]
    prof = max(0.0, (sh - v.co.z)) / (sh + 0.75); s = abs(v.co.y) / (L / 2)
    if v.co.y > 0: v.co.y -= 1.9 * prof * s ** 2
    else: v.co.y += 0.9 * prof * s ** 2
for m in ("carene", "bande", "pont"): coque.data.materials.append(M[m])
for f in coque.data.polygons:
    zc_ = sum(coque.data.vertices[v].co.z for v in f.vertices) / len(f.vertices)
    f.material_index = 1 if zc_ < -0.02 else (2 if zc_ < 0.10 else 0)
    if f.normal.z > 0.7 and f.center.z > 0.8: f.material_index = 3
bpy.context.view_layer.update()
bvh = BVHTree.FromObject(coque, bpy.context.evaluated_depsgraph_get())   # pour mesurer la coque (avant percement)
def demi_larg(y, z):
    h = bvh.ray_cast(Vector((0, y, z)), Vector((1, 0, 0)))
    return h[3] if h[0] is not None else 0.0
def fond_en(y):
    h = bvh.ray_cast(Vector((0, y, 0.0)), Vector((0, 0, -1)))
    return h[0].z if h[0] is not None else None
def Wz(y0, y1, z0, z1, marge=0.01):
    return max(0.0, min(demi_larg(y0 + (y1 - y0) * a / 3, z0 + (z1 - z0) * b / 3) for a in range(4) for b in range(4)) - marge)
# demi-largeur de la flottaison (z = 0) tous les 0,3025 m : tableau collé dans monde/mer.gdshader (mer masquée dans la coque)
_wl = []
for _i in range(41):
    _y = -6.05 + _i * 0.3025
    _h = bvh.ray_cast(Vector((0, _y, 0.0)), Vector((0, 0, -1)))
    _wl.append(round(demi_larg(_y, 0.0) + 0.03, 3) if _h[0] is not None else 0.0)
print("FLOTTAISON =", _wl)
def Wm(y, z, marge=0.03): return max(0.0, demi_larg(y, z) - marge)

# ---------- POSITIONS DU ROUF ET DE LA DESCENTE (sur les stations) ----------
def idx(y): return min(range(N), key=lambda i: abs(ys[i] - y))
IA, IB, IC = idx(-1.9), idx(1.75), idx(-3.05)     # aft du rouf, avant du rouf, haut de la descente
FR, FC = 0.62, 0.5                               # fraction de largeur : rouf / descente
# percement du pont : sous le rouf (FR) et sous la descente (FC)
bm = bmesh.new(); bm.from_mesh(coque.data)
doomed = []
for f in bm.faces:
    if f.material_index != 3: continue
    c = f.calc_center_median(); i = int((c.y + L / 2) / (L / (N - 1)))
    if not (0 <= i < N - 1): continue
    r = abs(c.x) / max(dps[i], 1e-6)
    if IA <= i < IB and r < FR: doomed.append(f)
    elif IC <= i < IA and r < FC: doomed.append(f)
bmesh.ops.delete(bm, geom=doomed, context="FACES")
bm.to_mesh(coque.data); bm.free()
mod = coque.modifiers.new("ep", "SOLIDIFY"); mod.thickness = 0.04; mod.offset = -1
appliquer(coque, mod)
for p in coque.data.polygons:
    p.use_smooth = True
    c_ = p.center
    if p.normal.dot(c_ - Vector((0, c_.y, 0.2))) < 0: p.material_index = 0      # face intérieure : peinture claire
colliders.append(coque)

# ---------- QUILLE LONGUE + GOUVERNAIL SUR SKEG ----------
def prisme(nom, contour_yz, ep, mat):
    s, f = [], []; n = len(contour_yz)
    for (y, z) in contour_yz: s.append((-ep / 2, y, z))
    for (y, z) in contour_yz: s.append((ep / 2, y, z))
    f.append(tuple(range(n))[::-1]); f.append(tuple(range(n, 2 * n)))
    for i in range(n): f.append((i, (i + 1) % n, n + (i + 1) % n, n + i))
    return depuis_mailles(nom, s, f, mat)
prisme("Quille", [(-3.6, -0.55), (3.9, -0.5), (3.7, -1.05), (2.2, -1.65), (-2.4, -1.70), (-3.9, -1.0)], 0.16, "carene")
prisme("Skeg", [(-4.25, -0.45), (-3.6, -0.55), (-3.6, -1.0), (-4.25, -1.25)], 0.14, "carene")
prisme("Gouvernail", [(-4.30, -0.30), (-4.30, -1.25), (-4.95, -1.45), (-5.1, -0.35)], 0.10, "carene")

# ---------- PAVOIS, FILIÈRES ----------
def tube(nom, pts, rayon, mat, seg=8):
    c = bpy.data.curves.new(nom, "CURVE"); c.dimensions = "3D"
    c.bevel_depth = rayon; c.bevel_resolution = seg // 2; c.fill_mode = "FULL"
    sp = c.splines.new("POLY"); sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts): sp.points[i].co = (*p, 1)
    o = bpy.data.objects.new(nom, c); bpy.context.collection.objects.link(o)
    o.data.materials.append(M[mat]); return o
lt, lb = [], []
for (y, pts) in secs[1:-1]:
    x, z = pts[-1]; lt.append((x, y, z + 0.17)); lb.append((-x, y, z + 0.17))
tube("Pavois_tribord", lt, 0.04, "bois"); tube("Pavois_babord", lb, 0.04, "bois")
for nom, sg in (("Pavois_T", 1), ("Pavois_B", -1)):
    s, f = [], []
    pb = [(sg * (pts[-1][0] + 0.004), y, pts[-1][1]) for (y, pts) in secs[1:-1]]
    for (x, y, z) in pb: s.append((x, y, z)); s.append((x * 0.985, y, z + 0.17))
    for i in range(len(pb) - 1):
        f.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) if sg > 0 else (2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
    o = depuis_mailles(nom, s, f, "coque"); o.modifiers.new("ep", "SOLIDIFY").thickness = 0.03

# ---------- ROUF CREUX (suit la ligne du pont) ----------
zr = hauteur_pont(0.0)
ZTOP = zr + 1.00
sv, sf = [], []
def V(p): sv.append(p); return len(sv) - 1
Lb, Lt, Rb, Rt = {}, {}, {}, {}
for i in range(IA, IB + 1):
    x = FR * dps[i]; zb = zdeck(i, FR) - 0.04
    Lb[i] = V((-x, ys[i], zb)); Lt[i] = V((-x, ys[i], ZTOP)); Rb[i] = V((x, ys[i], zb)); Rt[i] = V((x, ys[i], ZTOP))
sv[Lt[IB]] = (sv[Lt[IB]][0], sv[Lt[IB]][1] - 0.25, ZTOP); sv[Rt[IB]] = (sv[Rt[IB]][0], sv[Rt[IB]][1] - 0.25, ZTOP)   # face avant inclinée
for i in range(IA, IB):
    sf += [(Lb[i], Lb[i + 1], Lt[i + 1], Lt[i]), (Rb[i], Rb[i + 1], Rt[i + 1], Rt[i]), (Lt[i], Rt[i], Rt[i + 1], Lt[i + 1])]
sf.append((Lb[IB], Rb[IB], Rt[IB], Lt[IB]))
# paroi arrière avec porte de 0.9 m (x de -0.45 à 0.45)
yA = ys[IA]; xw = FR * dps[IA]; zbA = zdeck(IA, FR) - 0.04
dlb = V((-0.45, yA, zbA)); drb = V((0.45, yA, zbA)); dlt = V((-0.45, yA, ZTOP)); drt = V((0.45, yA, ZTOP))
zlin = zr + 0.50
ll = V((-0.45, yA, zlin)); lr = V((0.45, yA, zlin))
sf += [(Lb[IA], dlb, dlt, Lt[IA]), (drb, Rb[IA], Rt[IA], drt)]      # porte sur toute la hauteur (on passe debout)
rouf = solide("Rouf", sv, sf, "roof", 0.05); colliders.append(rouf)
for p in rouf.data.polygons: p.use_smooth = False
# vitres du rouf (bandeaux sombres à plat sur les parois)
sv2, sf2 = [], []
for sg in (-1, 1):
    for i in range(IA + 2, IB - 1):
        for (a, b) in ((i, i + 1),):
            xa, xb = sg * (FR * dps[a] + 0.012), sg * (FR * dps[b] + 0.012)
            k = len(sv2); sv2 += [(xa, ys[a], zr + 0.55), (xb, ys[b], zr + 0.55), (xb, ys[b], zr + 0.88), (xa, ys[a], zr + 0.88)]
            sf2.append((k, k + 1, k + 2, k + 3) if sg > 0 else (k, k + 3, k + 2, k + 1))
k = len(sv2); xf = FR * dps[IB] * 0.8
sv2 += [(-xf, ys[IB] - 0.12, zr + 0.55), (xf, ys[IB] - 0.12, zr + 0.55), (xf, ys[IB] - 0.19, zr + 0.88), (-xf, ys[IB] - 0.19, zr + 0.88)]; sf2.append((k, k + 1, k + 2, k + 3))
depuis_mailles("Vitres_rouf", sv2, sf2, "vitre")
bx("Rouf_toit", -FR * dps[idx(0)] - 0.06, FR * dps[idx(0)] + 0.06, ys[IA] - 0.05, ys[IB] - 0.12, ZTOP + 0.0, ZTOP + 0.05, "bois", col=False, inte=False)

# ---------- DESCENTE : jouées de la descente, marches ----------
hw = FC * min(dps[IC:IA + 1]) - 0.06
for sg in (-1, 1):   # jouées (bordures) le long du trou
    s, f = [], []
    for i in range(IC, IA + 1):
        x = sg * FC * dps[i]; z = zdeck(i, FC); s += [(x, ys[i], z - 0.05), (x, ys[i], z + 0.28)]
    for i in range(IA - IC):
        f.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    o = solide("Jouee_descente", s, f, "bois", 0.04); colliders.append(o)
SOLE = -0.36
zh = hauteur_pont(-2.6)
n_m = 5; hm = (zh - 0.03 - SOLE) / n_m
yh0, yh1 = ys[IC], ys[IA] + 0.15
dy = (yh1 - yh0) / n_m
for k in range(n_m):
    bx(f"Marche_{k}", -hw, hw, yh0 + k * dy, yh0 + (k + 1) * dy + 0.02, SOLE, SOLE + hm * (n_m - k), "bois", col=False)
ZRAMPE = hauteur_pont(-2.6) - 0.03
rampe = prisme("Rampe_collision", [(yh0, ZRAMPE), (yh1, SOLE), (yh0, SOLE)], 2 * hw, "bois")   # marchable à ~50 deg
# plaque du cockpit (plancher de marche)
zc = hauteur_pont(-3.7)
bx("Cockpit_plancher", -0.9, 0.9, -5.0, ys[IC] + 0.02, zc - 0.02, zc + 0.06, "pont", inte=False)
bx("Banc_T", 0.55, 0.9, -4.95, ys[IC], zc + 0.06, zc + 0.30, "bois", inte=False)
bx("Banc_B", -0.9, -0.55, -4.95, ys[IC], zc + 0.06, zc + 0.30, "bois", inte=False)
bx("Capot_avant", -0.37, 0.37, 3.6, 4.35, hauteur_pont(3.9) - 0.02, hauteur_pont(3.9) + 0.12, "bois", col=False, inte=False)

# ---------- ROUE DE BARRE ----------
def roue(c):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.32, minor_radius=0.018, location=c, rotation=(math.pi / 2, 0, 0))   # axe de la roue = axe du bateau
    o = bpy.context.object; o.name = "Roue_jante"; o.data.materials.append(M["bois"])
    for k in range(8):
        a = k * math.pi / 4
        bpy.ops.mesh.primitive_cylinder_add(radius=0.012, depth=0.34, location=(c[0] + math.cos(a) * 0.17, c[1], c[2] + math.sin(a) * 0.17), rotation=(0, math.pi / 2 - a, 0))
        bpy.context.object.data.materials.append(M["bois"]); bpy.context.object.name = f"Rayon_{k}"
    bpy.ops.mesh.primitive_cylinder_add(radius=0.05, depth=0.10, location=c, rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(M["bois"]); bpy.context.object.name = "Moyeu_roue"
roue((0, -4.1, zc + 0.95))
bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=0.6, location=(0, -4.1, zc + 0.6)); bpy.context.object.data.materials.append(M["inox"]); bpy.context.object.name = "Colonne_barre"

# ---------- MÂTS, BÔMES, VOILES FERLÉES ----------
def conique(nom, base, haut, r0, r1, mat, seg=12):
    d = Vector(haut) - Vector(base)
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r0, radius2=r1, depth=d.length, location=(Vector(base) + Vector(haut)) / 2)
    o = bpy.context.object; o.name = nom
    o.rotation_mode = "QUATERNION"; o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    o.data.materials.append(M[mat]); return o
MY = 2.3     # position du grand-mât (devant le rouf, posé sur la quille)
zbg = hauteur_pont(MY)
conique("Grand_mat", (0, MY, SOLE), (0, MY, zbg + 13.3), 0.11, 0.05, "mat")
zma = hauteur_pont(-3.0)
conique("Artimon", (0, -3.0, zma - 0.1), (0, -3.0, zma + 8.2), 0.075, 0.035, "mat")
zb1 = zbg + 2.3      # (1.99.4) bôme à 2,3 m du pont : on marche debout dessous (elle était à hauteur de visage)
conique("Bome_grand", (0, MY + 0.15, zb1), (0, MY - 4.9, zb1 + 0.05), 0.05, 0.05, "mat")
conique("Grand_voile_ferlee", (0, MY + 0.1, zb1 + 0.12), (0, MY - 4.6, zb1 + 0.16), 0.13, 0.11, "voile", seg=16)
zb2 = max(zma, hauteur_pont(-5.0)) + 2.3   # (1.99.4) idem pour l'artimon, au-dessus du poste de barre
conique("Bome_artimon", (0, -3.1, zb2), (0, -5.9, zb2 + 0.03), 0.04, 0.04, "mat")
conique("Artimon_ferle", (0, -3.15, zb2 + 0.1), (0, -5.7, zb2 + 0.12), 0.1, 0.085, "voile", seg=16)

# ---------- BEAUPRÉ, ANCRE, GUINDEAU, FILIÈRES ----------
ze = hauteur_pont(5.9)
bx("Beaupre", -0.11, 0.11, 5.7, 7.0, ze + 0.0, ze + 0.12, "bois", col=False, inte=False)
bpy.ops.mesh.primitive_cylinder_add(radius=0.07, depth=0.26, location=(0, 6.85, ze + 0.17), rotation=(0, math.pi / 2, 0))
bpy.context.object.data.materials.append(M["inox"]); bpy.context.object.name = "Rouleau_ancre"
bpy.ops.mesh.primitive_cone_add(vertices=3, radius1=0.17, radius2=0.0, depth=0.5, location=(0, 6.85, ze + 0.02), rotation=(-math.pi / 2, 0, 0))
bpy.context.object.data.materials.append(M["inox"]); bpy.context.object.name = "Ancre"
bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=0.22, location=(0, 5.4, hauteur_pont(5.4) + 0.12)); bpy.context.object.data.materials.append(M["inox"]); bpy.context.object.name = "Guindeau"
for sg in (-1, 1):
    pts = []
    for (y, ps) in secs[4:-4:2]:
        x, z = ps[-1]; pts.append((sg * x * 0.96, y, z + 0.60))
    tube(f"Filiere_{sg}", pts, 0.012, "inox", 6)
    for (y, ps) in secs[4:-4:6]:
        x, z = ps[-1]
        bpy.ops.mesh.primitive_cylinder_add(radius=0.013, depth=0.60, location=(sg * x * 0.96, y, z + 0.30))
        bpy.context.object.data.materials.append(M["inox"]); bpy.context.object.name = "Chandelier"

# ---------- HAUBANS ----------
def hauban(nom, a, b):
    d = Vector(b) - Vector(a)
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.008, depth=d.length, location=(Vector(a) + Vector(b)) / 2)
    o = bpy.context.object; o.name = nom
    o.rotation_mode = "QUATERNION"; o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d); o.data.materials.append(M["gree"])
for sg in (-1, 1):
    hauban("Hauban_bas", (sg * 0.05, MY, zbg + 9.5), (sg * 1.38, MY - 0.1, hauteur_pont(MY) + 0.05))
    hauban("Hauban_av", (sg * 0.05, MY, zbg + 9.5), (sg * 1.30, MY + 0.8, hauteur_pont(MY + 0.8) + 0.05))
    hauban("Hauban_mizzen", (sg * 0.03, -3.0, zma + 6.0), (sg * 1.15, -3.0, zma + 0.05))
hauban("Etai", (0, MY, zbg + 12.9), (0, 6.6, ze + 0.1))
hauban("Pataras", (0, MY, zbg + 12.9), (0, -5.9, hauteur_pont(-5.9) + 0.1))
hauban("Etai_artimon", (0, -3.0, zma + 7.6), (0, 1.3, ZTOP))

# ---------- INTÉRIEUR ----------
# plancher : bande qui suit la coque tant que le fond est assez bas
st = []; y = -4.7
while y < 5.0:
    fa = fond_en(y)
    if fa is not None and fa < SOLE - 0.06:
        w = Wm(y, SOLE + 0.02)
        if w > 0.25: st.append((y, -w, w))
    y += 0.25
dalle_bande("Plancher", st, SOLE, "sole", 0.05)
quads = [(a_[1], a_[2], a_[0], a_[0] + 0.25) for a_ in st]
ymin_sole = min(q[2] for q in quads); ymax_sole = max(q[3] for q in quads)
print("plancher de", ymin_sole, "à", ymax_sole)

def cloison(nom, y, z0, xc, lp, hp, mat="cloison"):
    """cloison transversale qui épouse la coque, avec une porte (centre xc, largeur lp, hauteur hp)"""
    t = min(max(y / L + 0.5, 0), 1); sh = gabarit(t)[2] - 0.03
    n = 6; nivs = sorted(set([z0 + k * (sh - z0) / n for k in range(n + 1)] + [z0 + hp]))
    larg = {z: max(Wm(y, z, 0.07), abs(xc) + lp / 2 + 0.05) for z in nivs}
    s, f = [], []
    def Vv(p): s.append(p); return len(s) - 1
    xl, xr = xc - lp / 2, xc + lp / 2
    for a, b in zip(nivs[:-1], nivs[1:]):
        wa, wb = larg[a], larg[b]
        k = [Vv((-wa, y, a)), Vv((xl, y, a)), Vv((xl, y, b)), Vv((-wb, y, b))]; f.append(tuple(k))
        k = [Vv((xr, y, a)), Vv((wa, y, a)), Vv((wb, y, b)), Vv((xr, y, b))]; f.append(tuple(k))
        if b > z0 + hp + 1e-4:
            k = [Vv((xl, y, a)), Vv((xr, y, a)), Vv((xr, y, b)), Vv((xl, y, b))]; f.append(tuple(k))
    # dessus bombé jusqu'au milieu du pont
    dp = dps[idx(y)]; top = nivs[-1]; wt = larg[top]
    for (f0, f1) in ((1.0, 0.7), (0.7, 0.4), (0.4, 0.0)):
        a0, a1 = wt * f0, wt * f1; za, zb = top + camber * (1 - f0 ** 2), top + camber * (1 - f1 ** 2)
        k = [Vv((-a0, y, za)), Vv((-a1, y, zb)), Vv((a1, y, zb)), Vv((a0, y, za))]; f.append(tuple(k))
    o = depuis_mailles(nom, s, f, mat)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.04); bm.to_mesh(o.data); bm.free()
    colliders.append(o); interieur.append(o); return o

cloison("Cloison_aft", -3.40, SOLE, -0.65, 0.70, 1.25)
cloison("Cloison_carre", 1.90, SOLE, -0.50, 0.70, 1.25)
cloison("Cloison_avant", 2.95, SOLE, -0.10, 0.80, 1.25)

# bannettes : plaque + matelas qui épousent la coque (couchettes aft et avant)
def couchette(nom, y0, y1, ztop, xin, cote):
    st = []; y = y0
    while y <= y1 + 1e-6:
        w = Wz(y, y, ztop - 0.02, ztop + 0.2)
        if w > xin + 0.12: st.append((y, xin, w) if cote > 0 else (y, -w, -xin))
        y += 0.25
    if len(st) < 2: return
    dalle_bande(nom + "_bois", st, ztop, "bois", 0.05)
    dalle_bande(nom + "_matelas", st, ztop + 0.09, "matelas", 0.09, col=False)
couchette("Couchette_arriere_T", -4.75, -3.6, 0.00, 0.35, 1)          # une seule couchette arrière : la porte est à bâbord, on entre librement
for cote in (-1, 1):
    couchette("Couchette_avant" + ("T" if cote > 0 else "B"), 3.12, 5.3, -0.02, 0.40, cote)

# carré : cuisine bâbord, table à cartes tribord, banquettes, table
yb, ye = -0.45, 1.75
for cote in (-1, 1):
    wc = Wz(yb, ye, SOLE + 0.1, SOLE + 1.05)
    nom = "T" if cote > 0 else "B"
    a, b = (wc - 0.46, wc) if cote > 0 else (-wc, -wc + 0.46)
    bx("Banquette_" + nom, a, b, yb, ye, SOLE, SOLE + 0.43, "bois")
    bx("Coussin_assise_" + nom, a, b, yb, ye, SOLE + 0.43, SOLE + 0.53, "matelas", col=False)
    ar, br = (wc - 0.14, wc) if cote > 0 else (-wc, -wc + 0.14)
    bx("Coussin_dossier_" + nom, ar, br, yb, ye, SOLE + 0.53, SOLE + 1.05, "matelas", col=False)
wt_ = 0.18
bx("Table_pied", -0.06, 0.06, 0.15, 0.27, SOLE, SOLE + 0.74, "bois", col=False)
bx("Table_plateau", -wt_, wt_, -0.05, 0.9, SOLE + 0.74, SOLE + 0.78, "bois")
# cuisine (bâbord arrière)
yg0, yg1 = -1.75, -0.55; wg = Wz(yg0, yg1, SOLE + 0.1, SOLE + 1.0)
bx("Cuisine_meuble", -wg, -wg + 0.62, yg0, yg1, SOLE, SOLE + 0.88, "bois")
bx("Cuisine_plan", -wg, -wg + 0.62, yg0, yg1, SOLE + 0.88, SOLE + 0.92, "inox", col=False)
bx("Evier", -wg + 0.12, -wg + 0.48, yg0 + 0.12, yg0 + 0.52, SOLE + 0.90, SOLE + 0.93, "noir", col=False)
bx("Rechaud", -wg + 0.10, -wg + 0.50, yg1 - 0.50, yg1 - 0.12, SOLE + 0.92, SOLE + 1.00, "inox", col=False)
for (cx_, cy_) in ((-wg + 0.22, yg1 - 0.40), (-wg + 0.38, yg1 - 0.22)):
    cyl("Feu_rechaud", cx_, cy_, SOLE + 1.00, SOLE + 1.02, 0.05, "noir")
# table à cartes (tribord arrière) + tabouret
yn0, yn1 = -1.75, -0.85; wn = Wz(yn0, yn1, SOLE + 0.1, SOLE + 1.05)
bx("Table_a_cartes_meuble", wn - 0.70, wn, yn0, yn1, SOLE, SOLE + 0.78, "bois")
bx("Table_a_cartes_plateau", wn - 0.90, wn, yn0 - 0.04, yn1 + 0.04, SOLE + 0.78, SOLE + 0.83, "bois")
bx("Carte", wn - 0.80, wn - 0.20, yn0 + 0.08, yn1 - 0.08, SOLE + 0.83, SOLE + 0.835, "blanc", col=False)
bx("Instruments", wn - 0.18, wn - 0.02, yn0 + 0.2, yn0 + 0.5, SOLE + 0.83, SOLE + 1.05, "noir", col=False)
bx("Tabouret", wn - 1.20, wn - 0.90, yn0 + 0.30, yn0 + 0.60, SOLE, SOLE + 0.45, "bois")
# pied du grand-mât
cyl("Pied_de_mat", 0.0, MY, SOLE, hauteur_pont(MY), 0.10, "mat", col=True)
# toilettes : cabinet à tribord entre les cloisons
yt0, yt1 = 2.28, 2.90; wtl = Wz(2.28, 2.9, SOLE + 0.1, SOLE + 0.9)
bx("Cabinet_cloison", 0.38, 0.42, 2.20, 2.93, SOLE, hauteur_pont(2.5) - 0.06, "cloison")
bx("WC_cuvette", wtl - 0.46, wtl - 0.08, yt0 + 0.12, yt1 - 0.14, SOLE, SOLE + 0.38, "blanc")
bx("WC_reservoir", wtl - 0.16, wtl, yt0 + 0.12, yt1 - 0.14, SOLE + 0.38, SOLE + 0.85, "blanc", col=False)
bx("Lavabo", -0.9, -0.55, 2.15, 2.65, SOLE + 0.80, SOLE + 0.88, "blanc", col=False) if False else None
bx("Siege_visible", wn - 1.20, wn - 0.90, yn0 + 0.30, yn0 + 0.60, SOLE + 0.45, SOLE + 0.47, "matelas", col=False)   # coussin du tabouret
for nom, p in {"Point_siege": (wn - 1.05, yn0 + 0.45, SOLE + 0.47), "Point_table": (wn - 0.45, (yn0 + yn1) / 2, SOLE + 0.83)}.items():
    e = bpy.data.objects.new(nom, None); e.location = p; bpy.context.collection.objects.link(e)
# lampes : repères pour les lumières du jeu + petite lampe visible
lampes = {"Lampe_carre": (0, 0.25, ZTOP - 0.12), "Lampe_cuisine": (-0.7, -1.2, ZTOP - 0.12),
          "Lampe_toilettes": (-0.5, 2.45, hauteur_pont(2.45) - 0.12), "Lampe_cabine_avant": (0, 4.0, hauteur_pont(4.0) - 0.12),
          "Lampe_cabine_arriere": (0, -4.1, hauteur_pont(-4.1) - 0.12)}
for nom, (lx, ly, lz) in lampes.items():
    bx(nom + "_globe", lx - 0.06, lx + 0.06, ly - 0.06, ly + 0.06, lz - 0.06, lz + 0.06, "lampe", col=False)
    e = bpy.data.objects.new(nom, None); e.location = (lx, ly, lz - 0.1); bpy.context.collection.objects.link(e)
for nom, p in {"Point_apparition": (0, -3.7, zc + 0.1), "Point_roue": (0, -4.65, zc + 0.1),
               "Point_lit_arriere": (0.7, -4.0, 0.2), "Point_lit_avant": (0.7, 4.0, 0.2),
               "Point_descente_bas": (0, ys[IA], SOLE + 0.1)}.items():
    e = bpy.data.objects.new(nom, None); e.location = p; bpy.context.collection.objects.link(e)

ECHELLE = 1.0       # (1.98.0) taille réelle du Joshua (fiche : 12,07 m de coque, 3,68 m de large) ; le 1,25 de la 1.97.1 le portait à 15 m (même valeur dans jeu/voilier.gd et mer.gdshader)
# ---------- COLLISION (maillage fusionné, Godot : suffixe -colonly) ----------
cops = [rampe]
for o in colliders:
    c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); cops.append(c)
with bpy.context.temp_override(object=cops[0], active_object=cops[0], selected_editable_objects=cops, selected_objects=cops):
    bpy.ops.object.join()
col_o = cops[0]; col_o.name = "Collision-colonly"
col_o.data.materials.clear()

# ---------- ÉCHELLE (tout le modèle, collision et repères compris) ----------
from mathutils import Matrix
for o in list(bpy.context.scene.objects):
    if o.type in ("MESH", "CURVE"):
        o.data.transform(Matrix.Scale(ECHELLE, 4))
        if o.type == "CURVE": o.data.bevel_depth *= ECHELLE
    o.location = o.location * ECHELLE
bpy.context.view_layer.update()
# ---------- EXPORT ----------
for o in bpy.context.scene.objects:
    if o.type == "MESH" and o is not col_o:
        for p in o.data.polygons: pass
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = coque
bpy.ops.export_scene.gltf(filepath=f"{sortie}/joshua.glb", export_format="GLB", use_selection=True, export_apply=True)
bpy.ops.wm.save_as_mainfile(filepath=f"{sortie}/joshua.blend")

if '--sans-rendus' in sys.argv: sys.exit(0)
# ---------- RENDUS ----------
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.resolution_x, sc.render.resolution_y = 960, 540
w_ = bpy.data.worlds.new("m"); sc.world = w_; w_.use_nodes = True
w_.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.6, 0.75, 1); w_.node_tree.nodes["Background"].inputs[1].default_value = 1.0
col_o.hide_render = True
eau_m = bpy.data.meshes.new("eau"); bmx = bmesh.new(); bmesh.ops.create_grid(bmx, x_segments=2, y_segments=2, size=60); bmx.to_mesh(eau_m); bmx.free()
eau = bpy.data.objects.new("eau", eau_m); sc.collection.objects.link(eau); eau_m.materials.append(matiere("eau", (0.05, 0.22, 0.3), 0.05))
so_d = bpy.data.lights.new("s", "SUN"); so_d.energy = 4.0
so = bpy.data.objects.new("s", so_d); sc.collection.objects.link(so); so.rotation_euler = (0.9, 0.2, 0.6)
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
def prise(nom, pos, vise, lens=35, ortho=0, res=None):
    pos = Vector(pos) * ECHELLE; vise = Vector(vise) * ECHELLE; ortho = ortho * ECHELLE
    cam.lens = lens; cam.type = "ORTHO" if ortho else "PERSP"
    if ortho: cam.ortho_scale = ortho
    if res: sc.render.resolution_x, sc.render.resolution_y = res
    co.location = pos; co.rotation_euler = (Vector(vise) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{sortie}/{nom}.png"; bpy.ops.render.render(write_still=True)
prise("joshua-3quart", (13, 14, 4), (0, 0, 3.8), 32)
prise("joshua-profil", (22, 0.5, 4.2), (0, 0.5, 3.8), 40)
# vue en coupe : seul l'aménagement + la coque tranchée à z = 0.55
dup = coque.copy(); dup.data = coque.data.copy(); sc.collection.objects.link(dup)
bmc = bmesh.new(); bmc.from_mesh(dup.data)
bmesh.ops.bisect_plane(bmc, geom=bmc.verts[:] + bmc.edges[:] + bmc.faces[:], plane_co=(0, 0, 0.6 * ECHELLE), plane_no=(0, 0, 1), clear_outer=True)
bmc.to_mesh(dup.data); bmc.free()
garde = set(o.name for o in interieur) | {dup.name, "eau"}
for o in sc.objects:
    if o.type == "MESH" and o.name not in garde: o.hide_render = True
eau.hide_render = True
lamp = bpy.data.lights.new("l", "SUN"); lamp.energy = 3.5; lo = bpy.data.objects.new("l", lamp); sc.collection.objects.link(lo); lo.rotation_euler = (0.2, 0.1, 0.4)
sc.render.film_transparent = False
w_.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.78, 0.8, 1)
prise("joshua-interieur-plan", (0, 0, 20), (0, 0, 0), ortho=15, res=(520, 1080))
# vues intérieures : tout est réaffiché, lumière ponctuelle sous le rouf
dup.hide_render = True
for o in sc.objects:
    if o.type == "MESH" and o is not col_o and o is not eau and o is not dup: o.hide_render = False
sc.render.resolution_x, sc.render.resolution_y = 960, 540
lo.hide_render = True
for pos, e in (((0, 0.4, ZTOP - 0.25), 40), ((0, -4.0, 0.6), 8), ((0, 4.0, 0.6), 8)):
    pl = bpy.data.lights.new("p", "POINT"); pl.energy = e; po = bpy.data.objects.new("p", pl); sc.collection.objects.link(po); po.location = Vector(pos) * ECHELLE
sc.cycles.samples = 32
sc.view_settings.view_transform = 'Standard'
prise("joshua-interieur-carre-avant", (0.35, -1.7, SOLE + 1.35), (-0.3, 1.5, SOLE + 0.8), 17, res=(960, 540))
prise("joshua-interieur-carre-arriere", (0.0, 1.55, SOLE + 1.3), (0.2, -1.7, SOLE + 0.8), 17)
prise("joshua-interieur-cabine-avant", (0.0, 3.1, SOLE + 0.9), (0.0, 5.0, SOLE + 0.35), 14)
prise("joshua-interieur-cabine-arriere", (0.0, -3.6, SOLE + 0.85), (0.0, -4.8, SOLE + 0.3), 14)
