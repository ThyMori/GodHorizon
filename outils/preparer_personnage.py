# Prépare modeles/personnage/ : le corps humain texturé « Superhero_Male » des Universal Base
# Characters de Quaternius (CC0) animé par les 43 animations de la Universal Animation Library
# (Quaternius, CC0, version « Unreal-Godot » : mêmes noms d'os que le corps).
# Les os des deux fichiers n'ont pas tout à fait la même pose de repos (longueurs, angles) :
# chaque rotation animée est « reciblée » (on garde l'écart à la pose de repos de l'animation
# et on l'applique à la pose de repos du corps). Seul le bassin garde son déplacement.
# On ajoute aussi au corps une couleur par point (COLOR_0) qui dit quelle part du point est
# couverte par la veste (rouge), le pantalon (vert) ou les chaussures (bleu) : le shader du jeu
# s'en sert pour dessiner les habits par-dessus la peau. L'alpha vaut 1 moins la part de la tête :
# en 1re personne, le shader efface ce qui est surtout porté par l'os de la tête.
# Usage : python3 -I outils/preparer_personnage.py Superhero_Male.gltf UAL1_Standard.glb modeles/personnage
import json      # lecture et écriture du glTF
import os        # chemins
import shutil    # copie des textures
import struct    # lecture de l'en-tête .glb
import sys       # arguments

import numpy as np          # calculs sur les tableaux
from PIL import Image       # réduction des textures

TYPES = {5126: "<f4", 5121: "<u1", 5123: "<u2", 5125: "<u4"}   # types des composantes glTF
TAILLES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}   # nombre de composantes


def lire_glb(chemin):
    """Lit un .glb : renvoie (json, données binaires)."""
    d = open(chemin, "rb").read()
    lj = struct.unpack("<I", d[12:16])[0]          # longueur du morceau JSON
    j = json.loads(d[20:20 + lj])
    lb = struct.unpack("<I", d[20 + lj:24 + lj])[0]   # longueur du morceau binaire
    return j, d[28 + lj:28 + lj + lb]


def lire_acces(g, b, i):
    """Renvoie le contenu de l'accesseur i sous forme de tableau numpy (n, composantes)."""
    a = g["accessors"][i]
    vue = g["bufferViews"][a["bufferView"]]
    n = TAILLES[a["type"]]
    t = np.dtype(TYPES[a["componentType"]])
    debut = vue.get("byteOffset", 0) + a.get("byteOffset", 0)
    pas = vue.get("byteStride", 0) or t.itemsize * n          # octets d'un élément au suivant
    brut = np.frombuffer(b, dtype=np.uint8, count=pas * (a["count"] - 1) + t.itemsize * n, offset=debut)
    lignes = np.lib.stride_tricks.as_strided(brut, (a["count"], t.itemsize * n), (pas, 1))
    v = np.ascontiguousarray(lignes).view(t).reshape(a["count"], n).astype(np.float64)
    if a.get("normalized"):
        v /= np.iinfo(t).max                         # entiers normalisés ramenés entre 0 et 1
    return v


# --- Quaternions (x, y, z, w), par lignes ---
def q_mul(a, b):
    """Produit de quaternions a × b (tableaux (n, 4) ou (4,))."""
    ax, ay, az, aw = np.moveaxis(np.atleast_2d(a), -1, 0)
    bx, by, bz, bw = np.moveaxis(np.atleast_2d(b), -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by,
                     aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw,
                     aw * bw - ax * bx - ay * by - az * bz], -1)


def q_inv(q):
    """Inverse d'un quaternion unitaire (conjugué)."""
    return np.array([-q[0], -q[1], -q[2], q[3]])


def repos(n):
    """Pose de repos d'un nœud : (translation, rotation)."""
    return np.array(n.get("translation", [0, 0, 0]), float), np.array(n.get("rotation", [0, 0, 0, 1]), float)


def main():
    corps_chemin, anim_chemin, sortie = sys.argv[1], sys.argv[2], sys.argv[3]
    dossier = os.path.dirname(corps_chemin)
    g = json.load(open(corps_chemin))                       # corps (glTF + .bin à côté)
    b = open(os.path.join(dossier, g["buffers"][0]["uri"]), "rb").read()
    a, ab = lire_glb(anim_chemin)                           # animations (.glb)
    noeuds = {n["name"]: i for i, n in enumerate(g["nodes"])}   # nom d'os → nœud du corps
    neuf = bytearray(b)                                     # nouveau fichier binaire (corps + ajouts)

    def ajouter(tableau, type_, cible=None):
        """Ajoute un tableau float32 au binaire et crée sa vue et son accesseur ; renvoie l'accesseur."""
        while len(neuf) % 4:
            neuf.append(0)                                  # alignement sur 4 octets
        donnees = np.ascontiguousarray(tableau, dtype="<f4")
        vue = {"buffer": 0, "byteOffset": len(neuf), "byteLength": donnees.nbytes}
        if cible:
            vue["target"] = cible
        neuf.extend(donnees.tobytes())
        g["bufferViews"].append(vue)
        acc = {"bufferView": len(g["bufferViews"]) - 1, "componentType": 5126,
               "count": len(donnees), "type": type_}
        if type_ == "SCALAR":
            acc["min"] = [float(donnees.min())]            # bornes exigées pour les temps
            acc["max"] = [float(donnees.max())]
        g["accessors"].append(acc)
        return len(g["accessors"]) - 1

    # 1. Habits : part de veste / pantalon / chaussures de chaque point du corps, d'après ses os.
    os_noms = [g["nodes"][j]["name"] for j in g["skins"][0]["joints"]]

    def zone(nom):
        if nom.startswith(("spine", "clavicle", "upperarm", "lowerarm")):
            return 0                                        # veste (buste et bras jusqu'au poignet)
        if nom.startswith(("pelvis", "thigh", "calf")):
            return 1                                        # pantalon
        if nom.startswith(("foot", "ball")):
            return 2                                        # chaussures
        return -1                                           # peau : mains, cou, tête
    zones = np.array([zone(n) for n in os_noms])
    for m in g["meshes"]:
        for p in m["primitives"]:
            if g["materials"][p["material"]]["name"] != "MI_Superhero_Male":
                continue                                    # yeux et cheveux : pas d'habits
            jo = lire_acces(g, b, p["attributes"]["JOINTS_0"]).astype(int)
            po = lire_acces(g, b, p["attributes"]["WEIGHTS_0"])
            couleur = np.zeros((len(jo), 4))
            couleur[:, 3] = 1.0
            tete = os_noms.index("Head")                    # os de la tête
            for k in range(4):                              # quatre os par point
                couleur[:, 3] -= np.where(jo[:, k] == tete, po[:, k], 0.0)   # part de la tête retirée
                z = zones[jo[:, k]]
                for c in range(3):
                    couleur[:, c] += np.where(z == c, po[:, k], 0.0)
            p["attributes"]["COLOR_0"] = ajouter(np.clip(couleur, 0, 1), "VEC4", 34962)

    # 2. Animations reciblées sur les os du corps.
    g["animations"] = []
    temps_vus = {}                                          # accesseur de temps d'origine → nouveau
    for anim in a["animations"]:
        if anim["name"] == "A_TPose":
            continue                                        # pose de référence, inutile en jeu
        canaux, echant = [], []
        for c in anim["channels"]:
            nom = a["nodes"][c["target"]["node"]]["name"]
            chemin = c["target"]["path"]
            if nom not in noeuds or chemin == "scale":
                continue                                    # os absent du corps, ou échelle (inutile)
            if chemin == "translation" and nom not in ("pelvis", "root"):
                continue                                    # les longueurs d'os restent celles du corps
            s = anim["samplers"][c["sampler"]]
            valeurs = lire_acces(a, ab, s["output"])
            ta, ra = repos(a["nodes"][c["target"]["node"]])     # repos dans l'animation
            tb, rb = repos(g["nodes"][noeuds[nom]])               # repos du corps
            if chemin == "rotation":
                ecart = q_mul(q_inv(ra), valeurs)           # écart à la pose de repos de l'animation
                valeurs = q_mul(rb, ecart)                  # appliqué à la pose de repos du corps
                valeurs /= np.linalg.norm(valeurs, axis=1, keepdims=True)
                type_ = "VEC4"
            else:
                valeurs = tb + (valeurs - ta)               # déplacement du bassin autour de son repos
                type_ = "VEC3"
            if s["input"] not in temps_vus:
                temps_vus[s["input"]] = ajouter(lire_acces(a, ab, s["input"])[:, 0], "SCALAR")
            echant.append({"input": temps_vus[s["input"]], "output": ajouter(valeurs, type_),
                           "interpolation": s.get("interpolation", "LINEAR")})
            canaux.append({"sampler": len(echant) - 1, "target": {"node": noeuds[nom], "path": chemin}})
        g["animations"].append({"name": anim["name"], "channels": canaux, "samplers": echant})

    # 3. Textures : copiées, les grandes cartes secondaires réduites à 1024 pour alléger le dépôt.
    os.makedirs(sortie, exist_ok=True)
    for im in g["images"]:
        source = os.path.join(dossier, im["uri"])
        cible = os.path.join(sortie, im["uri"])
        if "Roughness" in im["uri"] or "Hair" in im["uri"]:
            Image.open(source).resize((1024, 1024), Image.LANCZOS).save(cible, optimize=True)
        else:
            shutil.copyfile(source, cible)
    g["buffers"] = [{"uri": "personnage.bin", "byteLength": len(neuf)}]
    open(os.path.join(sortie, "personnage.bin"), "wb").write(neuf)
    json.dump(g, open(os.path.join(sortie, "personnage.gltf"), "w"), separators=(",", ":"))
    print(len(g["animations"]), "animations,", len(neuf) // 1024, "Ko")


main()
