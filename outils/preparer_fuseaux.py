# Prépare donnees/fuseaux.bin : la carte des vrais fuseaux horaires du monde (terre et mer)
# et, pour chaque fuseau, ses changements d'heure (heure d'été / d'hiver) de 2024 à 2050.
# Le jeu lit ce fichier sans Internet (noyau/fuseaux.gd).
#
# Données d'entrée (à télécharger soi-même, dans un dossier à part) :
#   https://github.com/evansiroky/timezone-boundary-builder/releases/latest/download/timezones-with-oceans-now.geojson.zip
#   (dézippé : combined-with-oceans-now.json ; licence ODbL, voir donnees/FUSEAUX-LICENCE.txt)
# Règles des changements d'heure : base tz de l'IANA (domaine public), via zoneinfo de Python.
#
# Utilisation : python3 -I outils/preparer_fuseaux.py <combined-with-oceans-now.json> donnees/fuseaux.bin
#
# Format (petit-boutiste) :
#   "FUS1", u16 largeur, u16 hauteur, f32 pas (degrés), u16 nombre de fuseaux
#   par fuseau : u8 longueur du nom, nom UTF-8, i32 écart de départ (s),
#                u16 nombre de changements, puis (i64 instant unix, i32 nouvel écart) par changement
#   table des rangées : u32 position du début de chaque rangée (depuis le début des rangées)
#   par rangée (du nord au sud) : u16 nombre de plages, puis (u16 fuseau, u16 longueur) par plage
import json                                   # lecture du GeoJSON
import struct                                 # écriture binaire
import sys                                    # arguments
from datetime import datetime, timedelta, timezone   # calcul des instants
from zoneinfo import ZoneInfo                 # règles des fuseaux (base tz)

import numpy as np                            # carte en mémoire
from PIL import Image, ImageDraw              # dessin des polygones

PAS = 0.05                                    # taille d'une case de la carte, en degrés (≈ 5,5 km)
LARGEUR = round(360 / PAS)                    # 7 200 cases d'ouest en est
HAUTEUR = round(180 / PAS)                    # 3 600 cases du nord au sud
AN_DEBUT, AN_FIN = 2024, 2050                 # années couvertes par les changements d'heure


def vers_case(lon, lat):
    # Coordonnées d'image (colonne, rangée) d'un point en degrés.
    return ((lon + 180.0) / PAS, (90.0 - lat) / PAS)


def changements(nom):
    # Écart de départ et liste des changements d'heure (instant unix, nouvel écart en s).
    zone = ZoneInfo(nom)
    t = datetime(AN_DEBUT, 1, 1, tzinfo=timezone.utc)                 # 1er janvier de la 1re année
    fin = datetime(AN_FIN + 1, 1, 1, tzinfo=timezone.utc)
    ecart = lambda u: int(u.astimezone(zone).utcoffset().total_seconds())   # écart à un instant
    depart = ecart(t)
    liste = []
    actuel = depart
    while t < fin:
        suivant = t + timedelta(hours=6)                              # on avance par pas de 6 h
        e = ecart(suivant)
        if e != actuel:                                               # l'heure a changé entre t et suivant
            bas, haut = t, suivant
            while haut - bas > timedelta(minutes=1):                  # on cherche la minute exacte
                milieu = bas + (haut - bas) / 2
                if ecart(milieu) == actuel:
                    bas = milieu
                else:
                    haut = milieu
            instant = int(haut.timestamp()) // 60 * 60                # arrondi à la minute
            liste.append((instant, e))
            actuel = e
        t = suivant
    return depart, liste


def polygones(geometrie):
    # Liste des polygones (chacun : contour extérieur + trous) d'une géométrie GeoJSON.
    if geometrie["type"] == "Polygon":
        return [geometrie["coordinates"]]
    return geometrie["coordinates"]                                   # MultiPolygon


def main():
    entree, sortie = sys.argv[1], sys.argv[2]
    donnees = json.load(open(entree, encoding="utf-8"))
    fuseaux = donnees["features"]
    noms = [f["properties"]["tzid"] for f in fuseaux]
    # Surface approximative de chaque fuseau (boîte englobante) : on dessine les grands d'abord,
    # pour que les enclaves (dessinées après) restent visibles dans les trous des grands.
    def surface(f):
        xs = [p[0] for poly in polygones(f["geometry"]) for p in poly[0]]
        ys = [p[1] for poly in polygones(f["geometry"]) for p in poly[0]]
        return (max(xs) - min(xs)) * (max(ys) - min(ys))
    ordre = sorted(range(len(fuseaux)), key=lambda i: -surface(fuseaux[i]))
    image = Image.new("I", (LARGEUR, HAUTEUR), 65535)                 # 65535 = aucun fuseau
    dessin = ImageDraw.Draw(image)
    for i in ordre:
        for poly in polygones(fuseaux[i]["geometry"]):
            dessin.polygon([vers_case(x, y) for x, y in poly[0]], fill=i)          # contour extérieur
    carte = np.array(image, dtype=np.int64)
    vides = int((carte == 65535).sum())
    print("cases sans fuseau :", vides)
    # Cases sans fuseau (bords de polygones) : on prend la valeur de la case à gauche, sinon au-dessus.
    for r in range(HAUTEUR):
        for c in np.nonzero(carte[r] == 65535)[0]:
            carte[r, c] = carte[r, c - 1] if c > 0 and carte[r, c - 1] != 65535 else (carte[r - 1, c] if r > 0 else 0)
    with open(sortie, "wb") as f:
        f.write(b"FUS1")
        f.write(struct.pack("<HHfH", LARGEUR, HAUTEUR, PAS, len(noms)))
        for nom in noms:
            depart, liste = changements(nom)
            octets = nom.encode("utf-8")
            f.write(struct.pack("<B", len(octets)) + octets)
            f.write(struct.pack("<iH", depart, len(liste)))
            for instant, e in liste:
                f.write(struct.pack("<qi", instant, e))
        rangees = []
        for r in range(HAUTEUR):                                      # plages de cases identiques
            ligne = carte[r]
            coupures = np.nonzero(np.diff(ligne))[0] + 1
            debuts = np.concatenate(([0], coupures))
            longueurs = np.diff(np.concatenate((debuts, [LARGEUR])))
            octets = struct.pack("<H", len(debuts)) + b"".join(
                struct.pack("<HH", int(ligne[d]), int(n)) for d, n in zip(debuts, longueurs))
            rangees.append(octets)
        position = 0
        for octets in rangees:                                        # table des débuts de rangées
            f.write(struct.pack("<I", position))
            position += len(octets)
        for octets in rangees:
            f.write(octets)
    print(len(noms), "fuseaux écrits dans", sortie)


main()
