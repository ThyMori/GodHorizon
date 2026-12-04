# Prépare donnees/hydro.bin : rivières et lacs du monde pour la carte (touche M), d'après
# Natural Earth 1:10 m (domaine public) : grands fleuves du monde, rivières d'Europe, lacs.
# Tracés simplifiés (Douglas-Peucker, environ 200 m) pour rester léger.
# Format (petit-boutiste) : nombre de tracés (uint32), puis pour chacun :
# genre (uint8 : 0 rivière, 1 lac), zoom minimal d'affichage (uint8), nombre de points (uint32),
# puis les points (longitude, latitude) en float32.
# Usage : python3 -I outils/preparer_hydro.py dossier_des_geojson donnees/hydro.bin
import json     # lecture des fichiers GeoJSON
import struct   # écriture binaire
import sys      # arguments

TOLERANCE = 0.002   # degrés (≈ 200 m) : écart toléré par la simplification


def distance_segment(p, a, b):
    """Distance du point p au segment a-b (en degrés, à plat)."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    if l2 == 0.0:
        return ((p[0] - ax) ** 2 + (p[1] - ay) ** 2) ** 0.5
    t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / l2))   # projection sur le segment
    return ((p[0] - ax - t * dx) ** 2 + (p[1] - ay - t * dy) ** 2) ** 0.5


def simplifier(points):
    """Douglas-Peucker sans récursion : garde les points qui s'écartent de plus de TOLERANCE."""
    if len(points) < 3:
        return points
    garder = [False] * len(points)
    garder[0] = garder[-1] = True
    pile = [(0, len(points) - 1)]
    while pile:
        i, j = pile.pop()
        loin, k = 0.0, -1
        for m in range(i + 1, j):
            d = distance_segment(points[m], points[i], points[j])
            if d > loin:
                loin, k = d, m
        if loin > TOLERANCE:
            garder[k] = True                       # point utile : on coupe en deux et on continue
            pile.append((i, k))
            pile.append((k, j))
    return [p for p, g in zip(points, garder) if g]


def lignes(geometrie):
    """Toutes les lignes (ou contours extérieurs) d'une géométrie GeoJSON."""
    if geometrie is None:
        return []
    t, c = geometrie["type"], geometrie["coordinates"]
    if t == "LineString":
        return [c]
    if t == "MultiLineString":
        return c
    if t == "Polygon":
        return [c[0]] if c else []                 # contour extérieur seulement (îles des lacs ignorées)
    if t == "MultiPolygon":
        return [p[0] for p in c if p]
    return []


traces = []
dossier = sys.argv[1]
for nom, genre, zoom_defaut in [("ne_10m_rivers_lake_centerlines", 0, None), ("ne_10m_rivers_europe", 0, 7),
                                ("ne_10m_lakes", 1, None), ("ne_10m_lakes_europe", 1, 8)]:
    donnees = json.load(open(f"{dossier}/{nom}.geojson"))
    for f in donnees["features"]:
        prop = f["properties"]
        zoom = zoom_defaut if zoom_defaut is not None else prop.get("min_zoom") or 4
        zoom = int(max(1, min(12, round(float(zoom)))))
        for ligne in lignes(f["geometry"]):
            pts = simplifier([(float(p[0]), float(p[1])) for p in ligne])
            if len(pts) >= 2 and not (genre == 1 and len(pts) < 4):
                traces.append((genre, zoom, pts))
with open(sys.argv[2], "wb") as sortie:
    sortie.write(struct.pack("<I", len(traces)))
    for genre, zoom, pts in traces:
        sortie.write(struct.pack("<BBI", genre, zoom, len(pts)))
        for lon, lat in pts:
            sortie.write(struct.pack("<ff", lon, lat))
print(len(traces), "tracés,", sum(len(t[2]) for t in traces), "points")
