# Prépare donnees/communes.txt : une ligne par commune de France, « nom;latitude;longitude;population »,
# de la plus peuplée à la moins peuplée. Le point est le centre de la surface de la commune.
# Sources (Licence ouverte) :
#   - contours : https://github.com/gregoiredavid/france-geojson (communes-version-simplifiee.geojson, IGN Admin Express)
#   - populations : paquet npm @etalab/decoupage-administratif (data/communes.json, INSEE)
# Usage : python3 -I outils/preparer_communes.py contours.geojson communes_etalab.json donnees/communes.txt
import json, sys

def centre(anneau):
    # Centre de gravité d'un polygone (formule de la surface signée).
    a = cx = cy = 0.0
    for (x0, y0), (x1, y1) in zip(anneau, anneau[1:] + anneau[:1]):
        f = x0 * y1 - x1 * y0
        a += f
        cx += (x0 + x1) * f
        cy += (y0 + y1) * f
    if abs(a) < 1e-12:
        return sum(p[0] for p in anneau) / len(anneau), sum(p[1] for p in anneau) / len(anneau), 0.0
    return cx / (3 * a), cy / (3 * a), abs(a) / 2

contours, etalab, sortie = sys.argv[1:4]
infos = {c["code"]: c for c in json.load(open(etalab))}                # nom officiel actuel et population
lignes = []
for f in json.load(open(contours))["features"]:
    geo = f["geometry"]
    if not geo:
        continue                                                   # commune sans contour : ignorée
    polys = geo["coordinates"] if geo["type"] == "MultiPolygon" else [geo["coordinates"]]
    meilleur = max((centre(p[0]) for p in polys), key=lambda c: c[2])   # le plus grand morceau
    p = f["properties"]
    info = infos.get(p["code"], {})
    nom = info.get("nom", p["nom"])                                  # nom officiel (avec l'article : « Le Castellet »)
    lignes.append((info.get("population", 0), nom.replace(";", ","), meilleur[1], meilleur[0]))
lignes.sort(key=lambda l: -l[0])
with open(sortie, "w", encoding="utf-8") as s:
    for n, nom, lat, lon in lignes:
        s.write(f"{nom};{lat:.5f};{lon:.5f};{n}\n")
print(len(lignes), "communes")
