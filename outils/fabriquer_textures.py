#!/usr/bin/env python3
"""Fabrique les 4 textures de détail des bâtiments (1.62.0) dans monde/textures/ : platre, facade, tuiles, plancher.
512 x 512, sans raccord visible (bruit périodique), niveaux de gris autour de 0,67 : le shader les MULTIPLIE
(gain 1,5) par la couleur de la face, donc la charte et les styles (1.52.0) gardent la main sur la teinte.
Faites ici (aucun site de textures libres n'était joignable) ; remplaçables par n'importe quelles images CC0
512 x 512 (ambientCG, Poly Haven) du même nom, en niveaux de gris centrés sur 0,67.
Usage : python3 outils/fabriquer_textures.py"""
import os
import numpy as np
from PIL import Image

N = 512
GRAINE = 61
sortie = os.path.join(os.path.dirname(__file__), "..", "monde", "textures")
os.makedirs(sortie, exist_ok=True)


def bruit(rng, echelle, pente=1.0):
    """Bruit périodique : filtré dans l'espace de Fourier (fréquences coupées au-delà de `echelle` périodes)."""
    b = rng.standard_normal((N, N))
    f = np.fft.fft2(b)
    fx = np.fft.fftfreq(N) * N
    r = np.sqrt(fx[:, None] ** 2 + fx[None, :] ** 2) + 1e-6
    f = f * (1.0 / (1.0 + (r / echelle) ** (2.0 * pente)))
    f[0, 0] = 0
    o = np.real(np.fft.ifft2(f))
    return (o - o.mean()) / (o.std() + 1e-9)


def enregistrer(nom, v):
    """v : tableau 0..1 (centré vers 0,67) -> PNG RGB très légèrement chaud."""
    v = np.clip(v, 0.0, 1.0)
    rgb = np.stack([v, v * 0.985, v * 0.96], axis=-1)
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, nom + ".png"), optimize=True)


rng = np.random.default_rng(GRAINE)
yy, xx = np.mgrid[0:N, 0:N]

# Plâtre : grain fin et rares ondulations, très peu de contraste.
v = 0.67 + 0.035 * bruit(rng, 90) + 0.02 * bruit(rng, 12) + 0.012 * bruit(rng, 3)
enregistrer("platre", v)

# Façade : crépi grésé, taches douces, fines coulures verticales.
coulure = bruit(rng, 6)
coulure_v = np.real(np.fft.ifft2(np.fft.fft2(coulure) * np.fft.fft2(np.exp(-np.minimum(yy, N - yy) / 40.0) * (np.arange(N)[None, :] == 0))))
v = 0.67 + 0.05 * bruit(rng, 70) + 0.03 * bruit(rng, 16) + 0.025 * bruit(rng, 2.5) + 0.02 * np.tanh(coulure_v / (coulure_v.std() + 1e-9))
enregistrer("facade", v)

# Tuiles : 8 rangs de 8 tuiles, rangs décalés, chaque tuile un peu plus claire ou foncée, ombre sous la rangée.
rangs, par_rang = 8, 8
h, l = N // rangs, N // par_rang
rang = yy // h
dans_y = (yy % h) / h
decale = (xx + (rang % 2) * (l // 2)) % N
col = decale // l
dans_x = (decale % l) / l
teinte = rng.uniform(-1, 1, (rangs, par_rang))[rang, col % par_rang]
ombre = 0.20 * np.clip(1.0 - dans_y * 3.0, 0, 1)                 # sous le bord de la rangée du dessus
bord = 0.18 * (np.clip(1.0 - dans_x * 14.0, 0, 1) + np.clip((dans_x - 0.93) * 14.0, 0, 1))   # joint entre tuiles
courbe = 0.05 * np.sin(dans_x * np.pi) * (1 - dans_y)            # tuile légèrement bombée
v = 0.70 + 0.05 * teinte - ombre - bord + courbe + 0.03 * bruit(rng, 40) + 0.018 * bruit(rng, 4)
enregistrer("tuiles", v)

# Plancher : 8 lames de 64 px sur la largeur, joints en bout décalés, fil du bois dans la longueur (axe x).
lames = 8
hl = N // lames
lame = yy // hl
dans = (yy % hl) / hl
longueur = rng.integers(2, 4, lames)                              # nombre de planches bout à bout par lame
bout = (xx * longueur[lame] // N + rng.integers(0, 5, lames)[lame])
fil = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.fft.fft2(np.exp(-np.minimum(xx, N - xx) / 70.0) * (np.arange(N)[:, None] == 0))))
fil = fil / (fil.std() + 1e-9)
fil2 = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.fft.fft2(np.exp(-np.minimum(xx, N - xx) / 25.0) * (np.arange(N)[:, None] == 0))))
fil2 = fil2 / (fil2.std() + 1e-9)
teinte = rng.uniform(-1, 1, (lames, 8))[lame, bout % 8]
joint_l = 0.22 * (np.clip(1.0 - dans * 40.0, 0, 1) + np.clip((dans - 0.975) * 40.0, 0, 1))
dans_b = ((xx * longueur[lame]) % N) / N
joint_b = 0.20 * np.clip(1.0 - dans_b * 120.0, 0, 1)
v = 0.67 + 0.05 * teinte + 0.045 * fil + 0.025 * fil2 - joint_l - joint_b
enregistrer("plancher", v)
print("textures écrites dans", os.path.abspath(sortie))
