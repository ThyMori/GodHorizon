"""Prépare les données du trafic aérien et maritime (1.95.0) : routes habituelles, pas de temps réel.

Sources (rien n'est rechargé pendant le jeu) :
- aéroports et routes : OpenFlights (jpatokal/openflights, base ODbL), fichiers airports.dat et routes.dat ;
- routes maritimes : « Global Shipping Lanes » (newzealandpaul/Shipping-Lanes, CC BY 4.0, d'après la carte de la CIA).

Usage : python outils/preparer_trafic.py <airports.dat> <routes.dat> <Shipping_Lanes_v1.geojson>
Sorties dans donnees/ :
- trafic_aeroports.txt : « indice;latitude;longitude;nombre de routes » (l'indice = numéro de ligne, depuis 0) ;
- trafic_routes.txt : « aéroport A;aéroport B;vols par jour dans chaque sens » (une ligne par paire) ;
- trafic_mer.txt : « classe;espace en m entre deux bateaux;lat,lon lat,lon … » (classe 0 majeure, 1 moyenne, 2 mineure, 3 couloir ajouté
  à la main, 4 ligne de ferry et 5 pêche ou plaisance, faites à la main et parcourues en boucle), une ligne par tronçon.
"""
import csv  # lecture des .dat (CSV avec guillemets)
import json  # lecture du GeoJSON
import math  # distances et racines
import sys  # chemins donnés en argument
from collections import defaultdict  # compteurs
from pathlib import Path  # dossier de sortie

SORTIE = Path(__file__).resolve().parent.parent / "donnees"  # dossier donnees/ du jeu
FREQ_MAX = 20  # vols par jour et par sens, au plus, sur une paire
DIST_MIN_KM = 60.0  # en dessous, trop court pour être vu en altitude de croisière
ESPACE = {0: 90000, 1: 180000, 2: 350000}  # mètres entre deux bateaux selon la classe des routes du jeu de données
# Routes ajoutées à la main (les routes de la CIA ignorent les couloirs d'entrée de port, la Manche et les ferries).
# Positions approximées de mémoire, à corriger sur le terrain : (nom, classe, espace en m, [(lat, lon), …]).
# Classe 3 : couloir à parcourir dans les deux sens (le bateau qui sort par un bout réapparaît à l'autre) ;
# classe 4 : ligne de ferry, classe 5 : pêche et plaisance (voiliers, chalutiers) ; pour ces deux classes le tracé est complété du retour
# pour que les bateaux tournent en boucle.
AJOUTS = [
    ("Rail de la Manche (Ouessant - Douvres - mer du Nord)", 3, 12000, [(48.9, -6.3), (49.45, -4.5), (49.9, -2.9), (50.3, -1.0), (50.55, 0.3), (50.85, 1.2), (51.1, 1.75), (51.6, 2.6)]),
    ("Ferry Roscoff - Plymouth", 4, 90000, [(48.74, -3.98), (48.9, -3.97), (49.6, -4.2), (50.3, -4.1), (50.34, -4.14)]),
    ("Ferry Saint-Malo - Jersey", 4, 40000, [(48.66, -2.03), (48.8, -2.2), (49.05, -2.15), (49.17, -2.1)]),
    ("Ferry Douvres - Calais", 4, 25000, [(51.12, 1.33), (51.0, 1.55), (50.98, 1.83)]),
    ("Ferry Portsmouth - Le Havre", 4, 120000, [(50.77, -1.08), (50.4, -0.4), (49.6, 0.0), (49.49, 0.1)]),
    ("Pêche et plaisance du Trégor (Ploumanac'h - Bréhat)", 5, 14000, [(48.84, -3.47), (48.95, -3.5), (48.98, -3.2), (48.94, -3.0)]),
]
PAS_DEGRE = 0.05  # simplification des routes maritimes : on garde un point au moins tous les 0,05°


def distance_km(a, b):
    """Distance du grand cercle entre deux (lat, lon) en degrés."""
    p1, p2 = math.radians(a[0]), math.radians(b[0])  # latitudes
    dl = math.radians(b[1] - a[1])  # écart de longitude
    c = math.sin(p1) * math.sin(p2) + math.cos(p1) * math.cos(p2) * math.cos(dl)  # cosinus de l'angle
    return 6371.0 * math.acos(max(-1.0, min(1.0, c)))  # arc en km


def aeroports_et_routes(chemin_aeroports, chemin_routes):
    """Aéroports (indice → lat, lon) et routes (paire → nombre de compagnies)."""
    par_id = {}  # identifiant OpenFlights → (lat, lon)
    for ligne in csv.reader(open(chemin_aeroports, encoding="utf-8")):  # id,nom,ville,pays,IATA,ICAO,lat,lon…
        try:
            par_id[ligne[0]] = (float(ligne[6]), float(ligne[7]))  # position de l'aéroport
        except (ValueError, IndexError):
            continue  # ligne abîmée : on passe
    paires = defaultdict(set)  # (id_a, id_b) trié → compagnies
    for ligne in csv.reader(open(chemin_routes, encoding="utf-8")):  # compagnie,id,src,srcid,dst,dstid,…
        a, b = ligne[3], ligne[5]  # identifiants des deux aéroports
        if a not in par_id or b not in par_id or a == b:
            continue  # aéroport inconnu (\N) ou boucle
        if distance_km(par_id[a], par_id[b]) < DIST_MIN_KM:
            continue  # trop court
        paires[tuple(sorted((a, b)))].add(ligne[0])  # une compagnie de plus sur cette paire
    return par_id, paires


def ecrire_air(par_id, paires):
    """Écrit trafic_aeroports.txt et trafic_routes.txt."""
    degre = defaultdict(int)  # nombre de routes par aéroport
    for a, b in paires:
        degre[a] += 1
        degre[b] += 1
    utiles = sorted(degre, key=lambda i: int(i))  # seuls les aéroports reliés, dans l'ordre d'OpenFlights
    indice = {ident: n for n, ident in enumerate(utiles)}  # identifiant → numéro de ligne
    with open(SORTIE / "trafic_aeroports.txt", "w", encoding="utf-8") as f:
        for ident in utiles:
            lat, lon = par_id[ident]
            f.write("%d;%.3f;%.3f;%d\n" % (indice[ident], lat, lon, degre[ident]))
    total = 0  # vols par jour, tous sens confondus
    with open(SORTIE / "trafic_routes.txt", "w", encoding="utf-8") as f:
        for (a, b), compagnies in sorted(paires.items()):
            grosseur = math.sqrt(degre[a] * degre[b])  # une paire entre deux grandes plaques tournantes vole plus
            freq = int(round(0.3 + 0.8 * len(compagnies) + 0.02 * grosseur))  # vols par jour et par sens
            freq = max(1, min(FREQ_MAX, freq))
            total += 2 * freq
            f.write("%d;%d;%d\n" % (indice[a], indice[b], freq))
    print(len(utiles), "aéroports,", len(paires), "routes,", total, "vols par jour (le monde réel : environ 100 000)")


def ligne_mer(classe, espace, pts):
    """Une ligne de trafic_mer.txt ; les lignes de ferry (classe 4) sont complétées du retour."""
    if classe in (4, 5):
        pts = pts + pts[-2::-1]  # aller puis retour sans répéter le point d'arrivée
    return "%d;%d;%s\n" % (classe, espace, " ".join("%.3f,%.3f" % p for p in pts))


def ecrire_mer(chemin):
    """Écrit trafic_mer.txt : chaque tronçon des routes maritimes, simplifié."""
    classes = {"Major": 0, "Middle": 1, "Minor": 2}  # importance → numéro
    nombre, points = 0, 0
    with open(SORTIE / "trafic_mer.txt", "w", encoding="utf-8") as f:
        for ft in json.load(open(chemin, encoding="utf-8"))["features"]:
            classe = classes[ft["properties"]["Type"]]
            geo = ft["geometry"]
            lignes = geo["coordinates"] if geo["type"] == "MultiLineString" else [geo["coordinates"]]
            morceaux = []  # lignes coupées là où elles passent la ligne de changement de date (saut de plus de 180° en longitude)
            for ligne in lignes:  # [lon, lat]
                courant = [ligne[0]]
                for p in ligne[1:]:
                    if abs(p[0] - courant[-1][0]) > 180.0:
                        morceaux.append(courant)
                        courant = []
                    courant.append(p)
                morceaux.append(courant)
            for ligne in morceaux:
                if len(ligne) < 2:
                    continue
                gardes = [ligne[0]]  # on garde le premier point…
                for p in ligne[1:-1]:  # …puis ceux qui s'éloignent assez du dernier gardé…
                    if abs(p[0] - gardes[-1][0]) + abs(p[1] - gardes[-1][1]) >= PAS_DEGRE:
                        gardes.append(p)
                gardes.append(ligne[-1])  # …et le dernier
                if len(gardes) < 2:
                    continue
                f.write(ligne_mer(classe, ESPACE[classe], [(p[1], p[0]) for p in gardes]))  # (lat, lon)
                nombre += 1
                points += len(gardes)
        for nom, classe, espace, pts in AJOUTS:  # les routes faites à la main
            f.write(ligne_mer(classe, espace, pts))
            nombre += 1
            points += len(pts)
    print(nombre, "tronçons maritimes,", points, "points")


par_id, paires = aeroports_et_routes(sys.argv[1], sys.argv[2])  # aéroports et routes
ecrire_air(par_id, paires)
ecrire_mer(sys.argv[3])
