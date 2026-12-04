# Prépare donnees/etoiles.bin à partir du catalogue d'étoiles brillantes de Yale (BSC5, 9 110 étoiles,
# toutes celles visibles à l'œil nu). Source : dépôt GitHub brettonw/YaleBrightStarCatalog (bsc5-short.json).
# Format de sortie (petit-boutiste) : nombre d'étoiles (entier 32 bits), puis pour chaque étoile
# 4 nombres flottants 32 bits : ascension droite (radians), déclinaison (radians), magnitude, température (K).
# Usage : python outils/preparer_etoiles.py bsc5-short.json donnees/etoiles.bin
import json, math, re, struct, sys

def angle_ad(texte):
    # « 02h 31m 48.7s » → radians (24 h = 360°)
    h, m, s = [float(x) for x in re.findall(r"[\d.]+", texte)]
    return (h + m / 60 + s / 3600) * math.pi / 12

def angle_dec(texte):
    # « +89° 15′ 51″ » → radians
    d, m, s = [float(x) for x in re.findall(r"[\d.]+", texte)]
    signe = -1.0 if texte.strip().startswith("-") else 1.0
    return signe * (d + m / 60 + s / 3600) * math.pi / 180

etoiles = []
for e in json.load(open(sys.argv[1], encoding="utf-8")):
    if "V" not in e or "RA" not in e or "Dec" not in e:
        continue                                      # quelques entrées sans position ni éclat (novae)
    etoiles.append((angle_ad(e["RA"]), angle_dec(e["Dec"]), float(e["V"]), float(e.get("K", "6000") or 6000)))
with open(sys.argv[2], "wb") as f:
    f.write(struct.pack("<i", len(etoiles)))
    for e in etoiles:
        f.write(struct.pack("<4f", *e))
print(len(etoiles), "étoiles écrites")
