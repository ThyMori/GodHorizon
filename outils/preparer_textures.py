# Prépare les textures de détail du jeu à partir de photos CC0 de Poly Haven
# (copies GitHub de zuujis-cc0/polyhaven-textures-*, cartes « diff » et « nor_gl » en 1K).
# Pour le sol et les bâtiments, on garde seulement le DÉTAIL de la photo : chaque point est
# divisé par la moyenne floue de son voisinage (rapport centré sur 0,5). Les grandes taches
# disparaissent (la répétition se voit beaucoup moins) et la couleur reste celle du jeu
# (saisons, régions, météo) : le shader multiplie sa couleur par 2 × détail.
# Usage : python outils/preparer_textures.py <dossier des photos> textures
import sys, os
import numpy as np
from PIL import Image, ImageFilter

source, sortie = sys.argv[1], sys.argv[2]
TAILLE = 1024

# nom dans le jeu → photo d'origine
SOL = {"herbe": "sparse_grass", "foret": "forest_floor", "terre": "farm_soil", "sable": "coast_sand_01",
       "roche": "rock_face", "bitume": "worn_asphalt", "gravier": "gravel_ground_01", "trottoir": "concrete_pavement"}
BATI = {"crepi": "white_plaster_rough_01", "tuiles_canal": "clay_roof_tiles", "tuiles_plates": "roof_tiles_14",
        "ardoise": "roof_slates_02"}
ECORCE = {"ecorce_feuillu": "bark_brown_02", "ecorce_sapin": "pine_bark"}
# Voilier (voilier.gd) : acier peint et rouillé de la coque, pont en lattes de teck, bois verni.
BATEAU = {"coque": "rusty_painted_metal", "pont": "wood_floor_deck", "bois": "teak_veneer"}

def flou_raccord(a, rayon):
    # Flou d'une image qui se répète : on la pose en 3 × 3 pour que les bords se raccordent.
    h, w = a.shape[:2]
    grand = np.tile(a, (3, 3, 1))
    im = Image.fromarray(np.clip(grand * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(rayon))
    return (np.asarray(im).astype(np.float32) / 255.0)[h:2 * h, w:2 * w]

def detail(nom_photo, part_couleur):
    a = np.asarray(Image.open(os.path.join(source, nom_photo + "_diff.jpg")).convert("RGB").resize((TAILLE, TAILLE), Image.LANCZOS)).astype(np.float32) / 255.0
    moyenne = flou_raccord(a, 48) + 0.02
    rapport = a / moyenne                                       # détail par canal (garde les nuances de couleur)
    lum = a.mean(axis=2, keepdims=True) / moyenne.mean(axis=2, keepdims=True)   # détail de clarté seulement
    r = lum * (1 - part_couleur) + rapport * part_couleur
    return Image.fromarray(np.clip(r * 0.5 * 255, 0, 255).astype(np.uint8))

def normale(nom_photo, taille):
    return Image.open(os.path.join(source, nom_photo + "_nor_gl.jpg")).convert("RGB").resize((taille, taille), Image.LANCZOS)

for nom, photo in SOL.items():
    detail(photo, 0.5).save(os.path.join(sortie, "sol_" + nom + ".jpg"), quality=88)
    normale(photo, 512).save(os.path.join(sortie, "sol_" + nom + "_normale.jpg"), quality=90)
for nom, photo in BATI.items():
    detail(photo, 0.3).save(os.path.join(sortie, "bati_" + nom + ".jpg"), quality=88)
for nom, photo in ECORCE.items():
    Image.open(os.path.join(source, photo + "_diff.jpg")).convert("RGB").resize((512, 512), Image.LANCZOS).save(os.path.join(sortie, nom + ".jpg"), quality=88)
    normale(photo, 512).save(os.path.join(sortie, nom + "_normale.jpg"), quality=90)
for nom, photo in BATEAU.items():
    part = 0.4 if nom == "coque" else 0.0                      # coulures de rouille teintées ; bois : clarté seule
    detail(photo, part).save(os.path.join(sortie, "bateau_" + nom + ".jpg"), quality=88)       # détail seul
    normale(photo, 512).save(os.path.join(sortie, "bateau_" + nom + "_normale.jpg"), quality=90)
print("textures prêtes")
