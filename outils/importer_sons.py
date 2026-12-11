# Fabrique la banque de sons de GodHorizon (dossier sons/) à partir d'enregistrements Freesound sous licence CC0.
# Pour chaque entrée de SONS : télécharge l'aperçu qualité haute (ogg) depuis cdn.freesound.org, vérifie sur la page
# du son que la licence est bien CC0 (sinon : refus), découpe (pas isolés, coups) ou reboucle (fondu enchaîné),
# encode en Ogg Vorbis mono (musiques : stéréo) et écrit sons/PROVENANCE.md (auteur, titre, lien, licence).
# Usage : python3 outils/importer_sons.py [nom ...]   (sans nom : tout) ; cache des téléchargements : /tmp/sons_cache
import html, os, re, subprocess, sys
import numpy as np

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))      # racine du dépôt
SORTIE = os.path.join(RACINE, "sons")                                     # dossier des sons du jeu
CACHE = "/tmp/sons_cache"                                                 # téléchargements gardés
HZ = 32000                                                                # fréquence des sons de fond (mono)

# (nom, id Freesound, mode, options). Modes : boucle (durée, début), coups (n, fenêtre en s), une (début, durée), musique (début, durée).
SONS = [
    ("vent", 444921, "boucle", {"duree": 40, "debut": 5}),
    ("vent_fort", 459981, "boucle", {"duree": 30, "debut": 5}),
    ("pluie", 177479, "boucle", {"duree": 40, "debut": 5}),
    ("pluie_toit", 242889, "boucle", {"duree": 40, "debut": 0}),
    ("mer", 578524, "boucle", {"duree": 50, "debut": 20}),
    ("riviere", 548373, "boucle", {"duree": 25, "debut": 2}),
    ("foret_jour", 613995, "boucle", {"duree": 50, "debut": 60}),
    ("oiseaux_matin", 275989, "boucle", {"duree": 40, "debut": 5}),
    ("grillons", 637083, "boucle", {"duree": 40, "debut": 5}),
    ("feu", 729395, "boucle", {"duree": 35, "debut": 10}),
    ("interieur", 542130, "boucle", {"duree": 35, "debut": 10}),
    ("scie", 658878, "boucle", {"duree": 8, "debut": 6}),
    ("tonnerre_1", 778374, "une", {"debut": 0, "duree": 18}),
    ("tonnerre_2", 744722, "une", {"debut": 0, "duree": 8}),
    ("tonnerre_3", 195436, "une", {"debut": 0, "duree": 10}),
    ("chouette", 559100, "coups", {"n": 3, "fenetre": 3.5}),
    ("loup", 500646, "coups", {"n": 2, "fenetre": 9.0}),
    ("toux", 650914, "coups", {"n": 4, "fenetre": 1.4}),
    ("porte_1", 455324, "une", {"debut": 0, "duree": 3}),
    ("porte_2", 125957, "une", {"debut": 0, "duree": 3.5}),
    ("hache", 753925, "coups", {"n": 4, "fenetre": 1.0}),
    ("arbre_chute", 494071, "une", {"debut": 0, "duree": 8}),
    ("marteau", 337816, "coups", {"n": 4, "fenetre": 0.5}),
    ("fouille", 365532, "une", {"debut": 0, "duree": 6}),
    ("manger", 628259, "une", {"debut": 0, "duree": 5}),
    ("boire", 369293, "une", {"debut": 0, "duree": 4}),
    ("pas_herbe", 521587, "coups", {"n": 5, "fenetre": 0.45}),
    ("pas_gravier", 521588, "coups", {"n": 5, "fenetre": 0.45}),
    ("pas_dur", 521590, "coups", {"n": 5, "fenetre": 0.45}),
    ("pas_bois", 505832, "coups", {"n": 5, "fenetre": 0.5}),
    ("pas_neige", 613849, "coups", {"n": 5, "fenetre": 0.55}),
    ("pas_boue", 548384, "coups", {"n": 5, "fenetre": 0.55}),
    ("pas_sable", 777609, "coups", {"n": 5, "fenetre": 0.5}),
    ("pas_eau", 861369, "coups", {"n": 4, "fenetre": 0.6}),
    ("musique_jour", 455855, "musique", {"debut": 0, "duree": 120}),
    ("musique_calme", 679738, "musique", {"debut": 0, "duree": 100}),
    ("musique_nuit", 448216, "musique", {"debut": 0, "duree": 99}),
    ("musique_danger", 368146, "musique", {"debut": 0, "duree": 110}),
    ("musique_froid", 572447, "musique", {"debut": 0, "duree": 125}),
    ("musique_feu", 634118, "musique", {"debut": 0, "duree": 75}),
]


def ex(cmd):
    """Lance une commande et renvoie sa sortie binaire."""
    return subprocess.run(cmd, capture_output=True, check=True).stdout


def page(ident):
    """Page Freesound d'un son : renvoie (titre, auteur, licence CC0 vraie ou fausse, adresse de l'aperçu)."""
    h = ex(["curl", "-sL", "-m", "30", "https://freesound.org/s/%d/" % ident]).decode("utf8", "ignore")
    titre = html.unescape(re.search(r"<title>Freesound - (.*?) by (.*?)</title>", h, re.S).group(1)).strip()
    auteur = html.unescape(re.search(r"<title>Freesound - (.*?) by (.*?)</title>", h, re.S).group(2)).strip()
    cc0 = "creativecommons.org/publicdomain/zero/1.0" in h                  # licence CC0 annoncée par la page
    m = re.search(r"https://cdn\.freesound\.org/previews/\d+/%d_\d+-(?:lq|hq)\.ogg" % ident, h)
    url = m.group(0).replace("-lq.ogg", "-hq.ogg") if m else None
    return titre, auteur, cc0, url


def telecharger(ident):
    """Télécharge (ou relit du cache) l'aperçu d'un son ; renvoie (chemin, titre, auteur)."""
    os.makedirs(CACHE, exist_ok=True)
    meta = os.path.join(CACHE, "%d.txt" % ident)
    fic = os.path.join(CACHE, "%d.ogg" % ident)
    if os.path.exists(meta) and os.path.exists(fic):
        t, a = open(meta, encoding="utf8").read().split("\n")[:2]
        return fic, t, a
    titre, auteur, cc0, url = page(ident)
    if not cc0 or not url:
        raise SystemExit("REFUS : le son %d n'est pas CC0 ou sans aperçu" % ident)
    open(fic, "wb").write(ex(["curl", "-s", "-m", "120", url]))
    open(meta, "w", encoding="utf8").write(titre + "\n" + auteur)
    return fic, titre, auteur


def lire(fic, stereo=False, hz=HZ):
    """Décode en tableau float (n,) mono ou (n,2) stéréo."""
    c = 2 if stereo else 1
    brut = ex(["ffmpeg", "-v", "error", "-i", fic, "-ac", str(c), "-ar", str(hz), "-f", "f32le", "-"])
    a = np.frombuffer(brut, dtype="<f4").astype(np.float64)
    return a.reshape(-1, 2) if stereo else a


def ecrire(a, chemin, hz=HZ, qualite=3):
    """Encode un tableau en Ogg Vorbis."""
    stereo = a.ndim == 2
    a = np.clip(a, -1, 1).astype("<f4")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(hz), "-ac", "2" if stereo else "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(qualite), chemin], input=a.tobytes(), check=True)


def normaliser(a, crete=0.89):
    """Ramène la crête à `crete` (tous les sons ont la même crête ; le volume se règle dans le jeu)."""
    m = np.max(np.abs(a))
    return a * (crete / m) if m > 0 else a


def boucler(a, hz, duree, debut):
    """Prend `duree` s à partir de `debut` et fond la fin dans le début (fondu enchaîné à puissance constante)."""
    i = int(debut * hz)
    n = int(duree * hz)
    seg = a[i:i + n]
    x = min(int(2.0 * hz), len(seg) // 3)                                  # fondu de 2 s au plus
    t = np.linspace(0, np.pi / 2, x)
    entree, sortie = np.sin(t), np.cos(t)                                  # courbes à puissance constante
    if seg.ndim == 2:
        entree, sortie = entree[:, None], sortie[:, None]
    mixte = seg[:x] * entree + seg[len(seg) - x:] * sortie                 # début mêlé à la fin
    return np.concatenate([mixte, seg[x:len(seg) - x]])


def coups(a, hz, n, fenetre):
    """Découpe n sons isolés (pas, cris…) : les débuts d'événement les plus nets (précédés d'un calme), espacés d'au moins `fenetre` s."""
    pas = int(0.005 * hz)
    lisse = int(0.015 * hz)
    env = np.sqrt(np.convolve(a * a, np.ones(lisse) / lisse, mode="same"))[::pas]   # enveloppe d'énergie, un point par 5 ms
    seuil = max(env.max() * 0.25, float(np.median(env)) * 3.0)
    calme = int(0.08 / 0.005)                                              # le son doit être précédé de 80 ms plus faibles
    fen = int(fenetre / 0.005)
    cand = []
    for i in range(calme, len(env) - 1):
        if env[i] >= seuil > env[i - 1] and env[i - calme:i].max() < seuil * 0.7:
            cand.append((float(env[i:i + fen].max()), i))
    if len(cand) < n:                                                      # fond bruyant (chouette, loup) : on prend les passages les plus forts
        for i in range(0, len(env) - fen, fen // 4):
            fenetre_env = env[i:i + fen // 2]
            pic = int(i + np.argmax(fenetre_env))
            debut = pic
            while debut > max(0, pic - int(1.5 / 0.005)) and env[debut - 1] > env[pic] * 0.3:
                debut -= 1                                                 # remonte au début du cri
            cand.append((float(env[pic]), debut))
    cand.sort(reverse=True)
    choisis = []
    for pic, d in cand:                                                    # les plus forts d'abord, espacés de `fenetre`
        if all(abs(d - c) >= fen * 0.8 for c in choisis):
            choisis.append(d)
        if len(choisis) >= n:
            break
    sorties = []
    for d in sorted(choisis):
        s = a[max(0, d * pas - int(0.02 * hz)):d * pas + int(fenetre * hz)].copy()
        f = int(0.12 * hz)
        s[-f:] *= np.linspace(1, 0, f)                                     # fin adoucie
        sorties.append(s)
    return sorties


def une(a, hz, debut, duree):
    """Un seul son : extrait, entrée et sortie adoucies."""
    s = a[int(debut * hz):int((debut + duree) * hz)].copy()
    f = min(int(0.15 * hz), len(s) // 4)
    s[:f] *= np.linspace(0, 1, f) if s.ndim == 1 else np.linspace(0, 1, f)[:, None]
    s[-f:] *= np.linspace(1, 0, f) if s.ndim == 1 else np.linspace(1, 0, f)[:, None]
    return s


def fabriquer(nom, ident, mode, o, notes):
    """Fabrique un son de la banque et ajoute sa ligne de provenance."""
    fic, titre, auteur = telecharger(ident)
    stereo = mode == "musique"
    hz = 32000
    a = lire(fic, stereo, hz)
    if mode == "boucle":
        s = boucler(a, hz, o["duree"], o["debut"])
        ecrire(normaliser(s, 0.85), os.path.join(SORTIE, nom + ".ogg"), hz, 2)
    elif mode == "musique":
        s = boucler(a, hz, o["duree"], o["debut"]) if False else une(a, hz, o["debut"], o["duree"])
        ecrire(normaliser(s, 0.85), os.path.join(SORTIE, nom + ".ogg"), hz, 1)
    elif mode == "une":
        ecrire(normaliser(une(a, hz, o["debut"], o["duree"])), os.path.join(SORTIE, nom + ".ogg"), hz, 3)
    else:
        morceaux = coups(a, hz, o["n"], o["fenetre"])
        if not morceaux:
            print("  !! aucun coup trouvé pour", nom)
        for k, s in enumerate(morceaux, 1):
            ecrire(normaliser(s), os.path.join(SORTIE, "%s_%d.ogg" % (nom, k)), hz, 3)
        print("  %s : %d coups" % (nom, len(morceaux)))
    notes.append("| `%s` | %s | %s | [freesound.org/s/%d](https://freesound.org/s/%d/) | CC0 |" % (nom, titre.replace("|", "/"), auteur, ident, ident))


if __name__ == "__main__":
    os.makedirs(SORTIE, exist_ok=True)
    voulus = set(sys.argv[1:])
    notes = []
    for nom, ident, mode, o in SONS:
        if voulus and nom not in voulus:
            continue
        print(nom, ident, mode)
        fabriquer(nom, ident, mode, o, notes)
    if not voulus:                                                         # provenance complète seulement pour un passage entier
        with open(os.path.join(SORTIE, "PROVENANCE.md"), "w", encoding="utf8") as f:
            f.write("# D'où viennent les sons\n\nTous enregistrés (non synthétisés), licence CC0 (domaine public), vérifiée sur la page de chaque son par `outils/importer_sons.py`.\n\n"
                    "| Fichier(s) | Titre | Auteur | Source | Licence |\n|---|---|---|---|---|\n" + "\n".join(notes) + "\n\n"
                    "Transformations : mono 32 kHz (musiques : stéréo), Ogg Vorbis, crête normalisée, boucles fondues 2 s (fin dans le début), pas et coups découpés un par fichier (`_1`, `_2`…).\n")
