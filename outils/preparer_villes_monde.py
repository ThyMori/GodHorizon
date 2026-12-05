"""Prépare donnees/villes_monde.txt pour la carte : toutes les villes du monde de Natural Earth
(environ 7 300, des capitales aux petites villes), avec leur
nom en français. Celles de France (dernière colonne à 1) ne servent qu'en vue large : de près,
les communes (IGN / INSEE) prennent le relais.

Source : Natural Earth « populated places » 10 m (domaine public),
https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_populated_places.geojson

Usage : python outils/preparer_villes_monde.py <ne_10m_populated_places.geojson>
Sortie : « nom;latitude;longitude;population;capitale(0/1);france(0/1) », plus peuplées d'abord.
"""
import json  # lecture du GeoJSON
import sys  # chemin du fichier source donné en argument
from pathlib import Path  # chemin du fichier de sortie

POPULATION_MIN = 0  # toutes les villes (1.12.0) : la carte choisit selon le zoom (plus petites = plus près)

source = json.load(open(sys.argv[1], encoding="utf-8"))  # GeoJSON complet de Natural Earth
villes = []  # [nom, latitude, longitude, population, capitale]
for f in source["features"]:  # chaque lieu peuplé
    p = f["properties"]  # ses attributs
    france = 1 if p["ADM0_A3"] == "FRA" else 0  # en France : seulement en vue large
    capitale = 1 if p.get("ADM0CAP") == 1 else 0  # capitale d'un pays ?
    pop = int(p["POP_MAX"] or 0)  # population de l'agglomération
    if pop < POPULATION_MIN and not capitale:  # …ou capitale d'un pays, même petite
        continue
    nom = (p.get("NAME_FR") or p["NAME"]).replace(";", ",")  # nom français s'il existe
    villes.append([nom, round(p["LATITUDE"], 4), round(p["LONGITUDE"], 4), pop, capitale, france])
villes.sort(key=lambda v: -v[3])  # plus peuplées d'abord (la carte s'arrête dès qu'il y a trop de noms)
sortie = Path(__file__).resolve().parent.parent / "donnees" / "villes_monde.txt"  # fichier lu par le jeu
sortie.write_text("".join("%s;%s;%s;%d;%d;%d\n" % tuple(v) for v in villes), encoding="utf-8")  # une ville par ligne
print(len(villes), "villes écrites dans", sortie)  # compte rendu
