#!/usr/bin/env python3
"""Transforme des textures CC0 téléchargées (ambientCG, Poly Haven) en textures de détail du jeu (1.63.0).
Usage : python3 outils/importer_textures.py platre=<image> facade=<image> tuiles=<image> plancher=<image> [pivoter=plancher]
Chaque <image> : la carte de couleur (…_Color.jpg ou …_diff_1k.jpg), sans raccord. Le script la découpe au carré, la met
à 512 x 512, la passe en niveaux de gris, règle son contraste (écart-type ≈ 0,09) et la centre sur 0,67 (le shader la
multiplie par 1,5 sur la couleur de la face : la charte garde la teinte). Écrit monde/textures/<nom>.png.
« pivoter=nom » tourne la texture de 90° (les lames du plancher doivent courir dans le sens x)."""
import os
import sys
import numpy as np
from PIL import Image

sortie = os.path.join(os.path.dirname(__file__), "..", "monde", "textures")
pivoter = [a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("pivoter=")]
for arg in sys.argv[1:]:
    if "=" not in arg or arg.startswith("pivoter="):
        continue
    nom, fichier = arg.split("=", 1)
    im = Image.open(fichier).convert("L")
    c = min(im.size)
    im = im.crop(((im.width - c) // 2, (im.height - c) // 2, (im.width + c) // 2, (im.height + c) // 2)).resize((512, 512), Image.LANCZOS)
    if nom in pivoter:
        im = im.rotate(90)
    v = np.asarray(im, dtype=np.float64) / 255.0
    v = 0.67 + (v - v.mean()) / (v.std() + 1e-9) * 0.09
    rgb = np.stack([v, v * 0.985, v * 0.96], axis=-1)
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, nom + ".png"), optimize=True)
    print("écrit", nom)
