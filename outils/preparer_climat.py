# Prépare donnees/climat.bin à partir de la carte mondiale des climats de Köppen-Geiger
# (Rubel et al. 2016, 100 secondes d'arc ≈ 3 km, image entière fournie par le paquet kgcpy, licence BSD).
# Format (petit-boutiste) : largeur (uint16), hauteur (uint16), puis une adresse de début (uint32)
# par ligne, puis chaque ligne codée en plages : nombre de points (uint16) et numéro de zone (uint8).
# Numéros : 1 Af … 31 ET, 32 océan (voir scripts/climat.gd).
# Usage : python3 -I outils/preparer_climat.py chemin/kmz_int_reshape.png donnees/climat.bin
import struct   # écriture des nombres en binaire
import sys      # arguments de la ligne de commande

from PIL import Image   # lecture de l'image

Image.MAX_IMAGE_PIXELS = None                         # image de 84 millions de points : pas une attaque
image = Image.open(sys.argv[1])                       # carte des zones (un octet par point)
largeur, hauteur = image.size                         # 12 960 × 6 480
points = image.tobytes()                              # tous les points, ligne par ligne
lignes = []                                           # chaque ligne codée en plages
for y in range(hauteur):
    ligne = points[y * largeur:(y + 1) * largeur]     # points de cette ligne
    code = bytearray()
    x = 0
    while x < largeur:
        valeur = ligne[x]                             # zone au début de la plage
        n = 1
        while x + n < largeur and ligne[x + n] == valeur:
            n += 1                                    # la plage continue tant que la zone ne change pas
        code += struct.pack("<HB", n, valeur)         # longueur de la plage puis zone
        x += n
    lignes.append(bytes(code))
debut = 4 + 4 * hauteur                               # les lignes commencent après l'en-tête et les adresses
adresses = []
for ligne in lignes:
    adresses.append(debut)                            # adresse de cette ligne dans le fichier
    debut += len(ligne)
with open(sys.argv[2], "wb") as f:
    f.write(struct.pack("<HH", largeur, hauteur))     # en-tête
    f.write(struct.pack("<%dI" % hauteur, *adresses)) # adresses des lignes
    for ligne in lignes:
        f.write(ligne)                                # lignes codées
print(sys.argv[2], debut, "octets")
