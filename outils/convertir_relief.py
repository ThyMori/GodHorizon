# Convertit le relief de ThyHorizon (src/data/relief.bin, format « THRL ») en un fichier
# facile à lire par Godot (donnees/relief.bin, format « GHRL ») :
#   en-tête de 16 octets : « GHRL », largeur (u16), hauteur (u16), mètres par unité (u16), 6 octets à 0 ;
#   puis, compressés ensemble (zlib) : les altitudes (int16, en unités) ligne par ligne du nord au sud,
#   colonne 0 = longitude 0° vers l'est ; puis la rugosité (uint16, en mètres) de chaque case
#   (écart entre la plus haute et la plus basse des 9 cases voisines).
# Usage : python3 outils/convertir_relief.py chemin/vers/thyhorizon/src/data/relief.bin donnees/relief.bin
import struct, sys, zlib
import numpy as np                                     # calcul rapide sur des tableaux

source, cible = sys.argv[1], sys.argv[2]
octets = open(source, 'rb').read()                     # fichier d'origine
assert octets[:4] == b'THRL', 'ce n\'est pas un relief ThyHorizon'
largeur, hauteur, mpu = struct.unpack_from('<HHH', octets, 4)   # dimensions et précision
ecarts = np.frombuffer(zlib.decompress(octets[16:]), dtype='<i2').reshape(hauteur, largeur)  # différences
alt = np.cumsum(ecarts.astype(np.int32), axis=1).astype(np.int16)  # chaque case = case de gauche + différence
# Rugosité : max - min des 9 voisines (la longitude se referme, la latitude est bornée).
pad = np.pad(alt.astype(np.int32), ((1, 1), (0, 0)), mode='edge')
voisins = [np.roll(pad, di, axis=1)[1 + dj:1 + dj + hauteur] for dj in (-1, 0, 1) for di in (-1, 0, 1)]
rugosite = ((np.max(voisins, axis=0) - np.min(voisins, axis=0)) * mpu).clip(0, 65535).astype('<u2')
corps = zlib.compress(alt.astype('<i2').tobytes() + rugosite.tobytes(), 9)   # compression maximale
open(cible, 'wb').write(b'GHRL' + struct.pack('<HHH', largeur, hauteur, mpu) + b'\0' * 6 + corps)
print(f'{largeur} x {hauteur}, {mpu} m par unité, {len(corps) // 1024} Ko')
# Contrôle : altitude de la case la plus proche de Lannion (48,73 N ; 3,46 O).
case = 360 / largeur
print('Lannion :', alt[round((90 - 48.73) / case), round((-3.46 % 360) / case)] * mpu, 'm')
