# Charte graphique de l'interface du jeu (style A « Brume », choix de Thierry en 0.44.0) :
# panneaux sombres semi-transparents, texte crème, ambre pour la sélection.
# Polices libres (licence OFL, dossier polices/) : Barlow Condensed pour les titres en capitales,
# Barlow pour le texte, JetBrains Mono pour les chiffres (poids, quantités).
extends RefCounted

const FOND := Color(0.078, 0.086, 0.078, 0.88)      # panneau : presque noir, un peu transparent (#141614)
const VOILE := Color(0.0, 0.0, 0.0, 0.35)           # assombrit le jeu derrière l'inventaire ouvert
const BORD := Color(0.231, 0.251, 0.235)            # contour des panneaux (#3b403c)
const CASE := Color(0.102, 0.110, 0.102, 0.9)       # case vide d'une grille (#1a1c1a)
const LIGNE := Color(0.173, 0.188, 0.176)           # traits entre les cases (#2c302d)
const OBJET := Color(0.165, 0.180, 0.165, 0.95)     # fond d'un objet rangé (#2a2e2a)
const OBJET_BORD := Color(0.290, 0.314, 0.290)      # contour d'un objet (#4a504a)
const TEXTE := Color(0.863, 0.847, 0.800)           # texte principal, crème (#dcd8cc)
const DOUX := Color(0.604, 0.616, 0.584)            # texte secondaire, gris-vert (#9a9d95)
const AMBRE := Color(0.820, 0.647, 0.290)           # sélection et titres (#d1a54a)
const PERMIS := Color(0.45, 0.62, 0.38, 0.45)       # place libre sous l'objet qu'on glisse
const INTERDIT := Color(0.72, 0.26, 0.20, 0.45)     # place prise sous l'objet qu'on glisse
const ROUILLE := Color(0.722, 0.384, 0.184)         # objet abîmé (état bas)
# Repères personnels (1.44.0, jeu/reperes.gd) : fanion et nom dans le monde, point sur la carte.
const REPERE := Color(0.96, 0.70, 0.25)             # ambre vif : se distingue des noms de villes
const REPERE_MAT := Color(0.30, 0.25, 0.20)         # mât du piquet : bois sombre
# Plaques de numéro près des portes (1.48.0, monde/plaques.gd) : bleu et blanc des plaques françaises.
const PLAQUE_FOND := Color(0.13, 0.22, 0.42)        # bleu sombre, un peu passé
const PLAQUE_TEXTE := Color(0.92, 0.91, 0.86)       # chiffres blanc cassé
# Couleurs d'état, les mêmes partout dans le jeu.
const ETAT_EN_LIGNE := Color(0.42, 0.72, 0.38)      # vert : en ligne, tout est chargé
const ETAT_CHARGEMENT := Color(0.90, 0.62, 0.20)    # orange : chargement en cours
const ETAT_HORS_LIGNE := Color(0.82, 0.27, 0.22)    # rouge : hors ligne
const ETAT_MER_SIMULEE := Color(0.30, 0.55, 0.92)   # bleu : mer simulée (pas la vraie houle ni la vraie marée)
const ETAT_METEO_SIMULEE := Color(0.95, 0.95, 0.95) # blanc : météo simulée (pas la vraie météo)
# Jauges des besoins du corps (1.40.0, interface/jauges.gd) : la barre se remplit quand le besoin monte.
const JAUGE_FOND := Color(0.078, 0.086, 0.078, 0.55) # fond de la barre : presque noir, transparent
const JAUGE_CALME := Color(0.604, 0.616, 0.584)     # besoin faible : gris-vert (comme le texte secondaire)
const JAUGE_ALERTE := Color(0.820, 0.647, 0.290)    # besoin fort (dès 75 %) : ambre
const JAUGE_DANGER := Color(0.82, 0.27, 0.22)       # à bout (dès 90 %) : rouge
const JAUGE_SANTE := Color(0.56, 0.70, 0.52)        # (1.53.0) santé qui va : vert doux
const JAUGE_MOUILLE := Color(0.45, 0.62, 0.78)      # (1.55.0) mouillé : bleu pluie (trempé : JAUGE_ALERTE)
const SAC_PERDU := Color(0.36, 0.25, 0.15)          # (1.53.0) sac laissé à terre après une mort : toile brune
## (1.54.0) Couleur de chaque habit sur le personnage (sRGB) ; bonnet et gants ne se dessinent pas encore.
const HABITS := {
	"veste_toile": Color(0.24, 0.27, 0.22),          # veste de toile olive (celle du départ)
	"pantalon_toile": Color(0.17, 0.18, 0.21),       # pantalon sombre
	"chaussures_marche": Color(0.13, 0.11, 0.10),    # chaussures de marche brun-noir
	"pull_laine": Color(0.45, 0.40, 0.33),           # pull de laine écrue foncée
	"cire": Color(0.62, 0.50, 0.16),                 # ciré jaune moutarde
	"bonnet": Color(0.30, 0.15, 0.13),               # bonnet bordeaux
	"gants": Color(0.20, 0.17, 0.14),                # gants de cuir
	"manteau_laine": Color(0.22, 0.20, 0.19),        # (1.56.0) manteau de laine gris anthracite (trouvé dans les maisons)
	"cape_laine": Color(0.27, 0.22, 0.16),           # (1.56.0) cape de laine brune, à capuche (médiévale)
}
# (1.56.0) Meubles à fouiller dans les bâtiments (greybox) et paquets posés dessus tant qu'ils ne sont pas vidés.
const MEUBLE_BOIS := Color(0.36, 0.27, 0.19)         # buffet, commode, armoire : bois brun
const MEUBLE_PEINT := Color(0.52, 0.50, 0.44)        # meuble peint, écaillé : gris-vert passé
const MEUBLE_COFFRE := Color(0.29, 0.21, 0.14)       # coffre médiéval : chêne sombre
const MEUBLE_FER := Color(0.30, 0.28, 0.27)          # ferrures du coffre, casier de métal
const MEUBLE_ROUILLE := Color(0.40, 0.25, 0.16)      # caisse post-apo : métal rouillé
const MIROIR := Color(0.62, 0.72, 0.78)               # (1.79.0) glace d'un miroir mural : bleu-gris pâle
const MIROIR_CADRE := Color(0.20, 0.17, 0.14)         # cadre du miroir : bois sombre

# (1.79.0) Visage du personnage (noyau/visage.gd) : palettes proposées à l'écran du miroir. [nom, couleur sRGB].
const CHEVEUX_TEINTES := [
	["Noir", Color(0.05, 0.045, 0.045)], ["Brun foncé", Color(0.13, 0.08, 0.06)], ["Châtain", Color(0.25, 0.15, 0.09)],
	["Châtain clair", Color(0.38, 0.26, 0.15)], ["Blond foncé", Color(0.52, 0.39, 0.20)], ["Blond", Color(0.76, 0.62, 0.36)],
	["Roux", Color(0.50, 0.19, 0.08)], ["Gris", Color(0.50, 0.50, 0.50)], ["Blanc", Color(0.86, 0.86, 0.84)],
	["Bleu nuit", Color(0.10, 0.16, 0.42)], ["Vert mousse", Color(0.20, 0.42, 0.22)], ["Rose", Color(0.80, 0.36, 0.55)],
]
# Couleur de l'iris (le blanc et les cils de l'œil ne changent pas).
const YEUX_TEINTES := [
	["Marron", Color(0.33, 0.18, 0.07)], ["Noisette", Color(0.46, 0.32, 0.12)], ["Vert", Color(0.20, 0.42, 0.22)],
	["Bleu", Color(0.17, 0.35, 0.62)], ["Bleu clair", Color(0.42, 0.62, 0.80)], ["Gris", Color(0.42, 0.46, 0.48)],
	["Ambre", Color(0.65, 0.40, 0.08)], ["Noir", Color(0.04, 0.03, 0.03)],
]
# Teint : facteur appliqué à la couleur de la peau du modèle (rouge, vert, bleu ; 1 = couleur d'origine).
const PEAU_TEINTES := [
	["Très clair", Color(1.30, 1.22, 1.18)], ["Clair", Color(1.14, 1.08, 1.04)], ["Neutre", Color(1.0, 1.0, 1.0)],
	["Hâlé", Color(0.88, 0.80, 0.72)], ["Brun", Color(0.70, 0.58, 0.50)], ["Foncé", Color(0.50, 0.40, 0.35)],
	["Très foncé", Color(0.36, 0.29, 0.26)],
]
const PAQUET_NOURRITURE := Color(0.70, 0.55, 0.30)   # paquet de nourriture : carton, toile écrue
const PAQUET_HABIT := Color(0.38, 0.33, 0.40)        # habit plié : laine prune passée
const PAQUET_BOIS := Color(0.45, 0.33, 0.21)         # fagot de bois
const PAQUET_DIVERS := Color(0.62, 0.60, 0.55)       # chiffons, ficelle : toile grise
# (1.57.0) Abri de fortune.
const ABRI_BOIS := Color(0.33, 0.25, 0.17)           # poteaux, perche, branches : bois brut
const ABRI_TOIT := Color(0.27, 0.30, 0.19)           # toit de branchages : vert-brun de feuilles sèches
# (1.66.0) Couchages : paillasse (toile et paille), sac de couchage, oreiller.
const COUCHAGE_PAILLASSE := Color(0.50, 0.42, 0.26)  # paillasse : toile de jute bourrée de paille
const COUCHAGE_SAC := Color(0.20, 0.29, 0.22)        # sac de couchage : toile verte
const COUCHAGE_OREILLER := Color(0.60, 0.56, 0.46)   # roulé de chiffons sous la tête
# (1.68.0) Icônes des objets (interface/icones.gd) : objet → [forme, couleur]. Formes simples dessinées en code.
const ICONE_CONTOUR := Color(0.07, 0.075, 0.07)      # trait sombre autour des formes
const ICONE_CASE := Color(0.11, 0.12, 0.11, 0.9)     # fond d'une case d'objet
const ICONE_CASE_VIDE := Color(0.09, 0.10, 0.09, 0.6)   # fond d'un emplacement vide
const ICONES := {
	"mures": ["baies", Color(0.30, 0.14, 0.38)], "cerises": ["cerises", Color(0.70, 0.12, 0.14)],
	"raisin": ["grappe", Color(0.42, 0.50, 0.20)], "pomme": ["fruit", Color(0.72, 0.18, 0.15)],
	"pomme_cuite": ["fruit", Color(0.52, 0.28, 0.14)], "poire": ["fruit", Color(0.66, 0.68, 0.22)],
	"chataignes": ["chataigne", Color(0.45, 0.28, 0.14)], "chataignes_grillees": ["chataigne", Color(0.30, 0.17, 0.09)],
	"branche": ["branche", Color(0.42, 0.31, 0.20)], "baton": ["baton", Color(0.52, 0.40, 0.24)],
	"chiffon": ["chiffon", Color(0.62, 0.58, 0.48)], "cordage": ["corde", Color(0.66, 0.56, 0.36)],
	"eclat_verre": ["eclat", Color(0.62, 0.78, 0.84)], "miroir_poche": ["miroir", Color(0.66, 0.74, 0.80)],
	"torche": ["torche", Color(0.48, 0.34, 0.20)], "torche_entamee": ["torche", Color(0.38, 0.28, 0.18)], "sac_couchage": ["rouleau", Color(0.24, 0.36, 0.27)],
	"paillasse": ["paillasse", Color(0.60, 0.50, 0.30)], "abri": ["abri", Color(0.35, 0.40, 0.24)], "refuge": ["abri", Color(0.34, 0.27, 0.19)], "barricade": ["barricade", Color(0.40, 0.30, 0.20)],
	"conserve": ["conserve", Color(0.62, 0.62, 0.58)], "biscuits": ["paquet", Color(0.72, 0.56, 0.30)],
	"pain_dur": ["pain", Color(0.62, 0.45, 0.24)], "miel": ["pot", Color(0.80, 0.55, 0.12)],
	"fruits_secs": ["sachet", Color(0.55, 0.38, 0.20)], "bouteille_eau": ["bouteille", Color(0.40, 0.62, 0.78)],
	# (1.82.0) plantes médicinales
	"plantain": ["herbe", Color(0.35, 0.55, 0.22)],
	"achillee": ["fleur", Color(0.88, 0.86, 0.80)],
	"consoude": ["herbe", Color(0.30, 0.48, 0.25)],
	"millepertuis": ["fleur", Color(0.90, 0.76, 0.15)],
	"joubarbe": ["rosette", Color(0.45, 0.62, 0.40)],
	"camomille": ["fleur", Color(0.95, 0.92, 0.75)],
	"tilleul": ["fleur", Color(0.82, 0.80, 0.45)],
	"sureau": ["baies", Color(0.25, 0.15, 0.30)],
	"thym": ["herbe", Color(0.55, 0.42, 0.55)],
	"ortie": ["herbe", Color(0.25, 0.50, 0.20)],
	"menthe": ["herbe", Color(0.38, 0.62, 0.40)],
	"reine_des_pres": ["fleur", Color(0.92, 0.88, 0.78)],
	"ecorce_saule": ["ecorce", Color(0.62, 0.52, 0.36)],
	"mousse": ["rosette", Color(0.50, 0.58, 0.26)],
	"eglantier": ["baies", Color(0.80, 0.20, 0.12)],
	"resine": ["goutte", Color(0.80, 0.58, 0.20)],
	"aiguilles": ["herbe", Color(0.20, 0.40, 0.24)],
	# (1.84.0) remèdes
	"bandage_herbes": ["bandage", Color(0.70, 0.80, 0.55)],
	"cataplasme": ["rosette", Color(0.62, 0.70, 0.40)],
	"onguent": ["pot", Color(0.50, 0.58, 0.30)],
	"onguent_millepertuis": ["pot", Color(0.80, 0.50, 0.15)],
	"pommade": ["pot", Color(0.55, 0.75, 0.45)],
	"sirop_thym": ["pot", Color(0.60, 0.40, 0.55)],
	"casserole": ["conserve", Color(0.50, 0.52, 0.56)],   # (1.88.0)
	"tisane_camomille": ["tasse", Color(0.95, 0.92, 0.75)],
	"tisane_tilleul": ["tasse", Color(0.82, 0.80, 0.45)],
	"tisane_sureau": ["tasse", Color(0.45, 0.25, 0.50)],
	"tisane_saule": ["tasse", Color(0.62, 0.52, 0.36)],
	"tisane_eglantier": ["tasse", Color(0.80, 0.30, 0.15)],
	"tisane_menthe": ["tasse", Color(0.38, 0.65, 0.42)],
	"tisane_ortie": ["tasse", Color(0.25, 0.50, 0.20)],
	"tisane_aiguilles": ["tasse", Color(0.20, 0.42, 0.26)],
	"tisane_reine": ["tasse", Color(0.92, 0.88, 0.78)],
	"bandage": ["bandage", Color(0.86, 0.82, 0.72)],
	"gourde": ["gourde", Color(0.45, 0.38, 0.26)],
	"veste_toile": ["veste", Color(0.30, 0.38, 0.27)], "pantalon_toile": ["pantalon", Color(0.24, 0.27, 0.34)],
	"chaussures_marche": ["chaussure", Color(0.36, 0.26, 0.18)], "pull_laine": ["pull", Color(0.66, 0.60, 0.50)],
	"cire": ["manteau", Color(0.80, 0.68, 0.18)], "bonnet": ["bonnet", Color(0.60, 0.22, 0.20)],
	"gants": ["gant", Color(0.40, 0.30, 0.22)], "manteau_laine": ["manteau", Color(0.34, 0.30, 0.28)],
	"cape_laine": ["cape", Color(0.40, 0.18, 0.20)],
	"ferraille": ["lingot", Color(0.42, 0.34, 0.28)], "metal_brut": ["lingot", Color(0.58, 0.60, 0.64)],   # (1.75.0)
	"clous": ["lingot", Color(0.34, 0.34, 0.36)], "couteau": ["baton", Color(0.62, 0.64, 0.68)],
}
# Couleurs du sol réel en greybox (aplats, 1.17.0), les mêmes partout : terrain proche, horizon, plus tard la carte.
# Même ordre que les classes de noyau/sol_reel.gd. Désaturées, façon Road to Vostok.
const SOL_RIEN := Color(0.46, 0.46, 0.44)           # rien de connu : le gris d'avant
const SOL_CHAMP := Color(0.63, 0.58, 0.40)          # champ : paille
const SOL_PRAIRIE := Color(0.46, 0.55, 0.34)        # prairie, pelouse : vert tendre
const SOL_FORET := Color(0.22, 0.33, 0.20)          # forêt : vert sombre
const SOL_HUMIDE := Color(0.36, 0.46, 0.42)         # zone humide, marais : vert-bleu
const SOL_SABLE := Color(0.82, 0.76, 0.58)          # sable, plage, dune
const SOL_ROCHE := Color(0.56, 0.54, 0.51)          # roche, éboulis, carrière : gris clair
const SOL_GLACE := Color(0.88, 0.92, 0.95)          # glacier : blanc bleuté
const SOL_VILLE := Color(0.62, 0.58, 0.54)          # quartier d'habitation : beige grisé
const SOL_ACTIVITE := Color(0.56, 0.52, 0.57)       # commerces, industrie, gare : gris mauve
const SOL_EQUIPEMENT := Color(0.66, 0.55, 0.44)     # école, hôpital, stade, cimetière : ocre
const SOL_VERGER := Color(0.52, 0.56, 0.34)         # verger (1.27.0) : herbe sous les fruitiers, vert jaune
const SOL_VIGNE := Color(0.60, 0.52, 0.40)          # vigne (1.27.0) : terre claire entre les rangs
const SOL_LANDE := Color(0.47, 0.46, 0.33)          # lande, broussailles (1.27.0) : vert olive brun
const SOL_ROSELIERE := Color(0.42, 0.44, 0.33)     # roselière, marais (1.28.0) : vase et pieds de roseaux, vert brun
const SOL_MARECAGE := Color(0.28, 0.36, 0.30)      # marécage boisé (1.28.0) : sous-bois mouillé, vert sombre
const SOL_BATI := Color(0.45, 0.30, 0.27)           # bâtiment : brique sombre
const SOL_ROUTE := Color(0.24, 0.24, 0.25)          # route : asphalte
const SOL_CHEMIN := Color(0.55, 0.45, 0.32)         # chemin, piste : terre
const SOL_RAIL := Color(0.33, 0.27, 0.32)           # voie ferrée : ballast sombre
# Arbres en formes simples (1.22.0, monde/foret.gd) : désaturés, comme le reste du greybox.
const ARBRE_TRONC := Color(0.30, 0.25, 0.20)        # tronc : brun gris
const ARBRE_FEUILLU := Color(0.27, 0.36, 0.20)      # boule d'un feuillu : vert olive
const ARBRE_CONIFERE := Color(0.17, 0.26, 0.19)     # cône d'un conifère : vert sombre bleuté
const ARBRE_MORT := Color(0.42, 0.39, 0.35)         # arbre mort : bois gris délavé
# Herbe en formes simples (1.23.0, monde/herbe.gd) : prairies et champs laissés à eux-mêmes.
const HERBE_PRAIRIE := Color(0.42, 0.56, 0.24)      # herbe de prairie : vert moyen
const HERBE_CHAMP := Color(0.58, 0.60, 0.30)        # champ en herbes folles : paille verdie
const HERBE_SECHE := Color(0.62, 0.55, 0.34)        # plaques jaunies (mêlées par endroits)
# Sous-bois (1.24.0, monde/herbe.gd) : flore tempérée.
const SOUS_BOIS_HERBE := Color(0.36, 0.46, 0.24)    # herbes hautes des clairières : vert plus sombre
const SOUS_BOIS_FOUGERE := Color(0.33, 0.50, 0.22)  # fougère : vert franc
const SOUS_BOIS_RONCE := Color(0.24, 0.31, 0.18)    # ronce : vert sombre
# Vignes et landes (1.27.0, monde/herbe.gd).
const CEP_BOIS := Color(0.35, 0.27, 0.20)           # cep : bois brun
const CEP_FEUILLES := Color(0.38, 0.50, 0.22)       # feuilles de vigne : vert franc
const CEP_AUTOMNE := Color(0.70, 0.50, 0.18)        # feuilles de vigne en octobre : jaune-roux
const CEP_FIL := Color(0.52, 0.53, 0.55)            # fil de palissage : acier gris
const ROSEAU_VERT := Color(0.40, 0.52, 0.26)        # roseau en été (1.28.0) : vert franc un peu jaune
const ROSEAU_SEC := Color(0.66, 0.57, 0.38)         # roseau sec (automne, hiver : les tiges restent debout) : paille
const JONC := Color(0.26, 0.40, 0.20)               # jonc : vert sombre toute l'année
const LAICHE := Color(0.40, 0.48, 0.26)             # laîche (carex) : vert glauque, jaunit par plaques
const ROCHER := Color(0.40, 0.39, 0.37)             # rocher, caillou (1.29.0) : pierre grise plus sombre que le sol de roche (nuancée par bloc)
const BATI_MUR := Color(0.62, 0.60, 0.56)           # (1.32.0) bâtiments greybox : murs gris clair
const BATI_TOIT := Color(0.40, 0.38, 0.37)          # toits plats : gris plus sombre
const BATI_INTERIEUR := Color(0.78, 0.75, 0.69)     # (1.33.0) murs intérieurs : plâtre crème
const BATI_PLANCHER := Color(0.42, 0.33, 0.25)      # planchers et seuils : bois brun
const BATI_PLAFOND := Color(0.82, 0.80, 0.76)       # plafonds : blanc cassé
const BATI_CLOISON := Color(0.70, 0.66, 0.58)       # (1.34.0) cloisons entre les pièces : plâtre un peu plus sombre que les murs
const BATI_RAMPE := Color(0.50, 0.49, 0.47)         # (1.33.1) rampe devant la porte : béton gris
const BATI_ESCALIER := Color(0.48, 0.37, 0.27)      # (1.35.0) escalier intérieur : bois
const BATI_GARDE_CORPS := Color(0.30, 0.26, 0.22)   # (1.35.0) garde-corps autour de la trémie : bois sombre
const BATI_VITRE := Color(0.20, 0.25, 0.29, 0.35)   # (1.36.0) vitres de près : gris-bleu, transparentes
const BATI_VITRE_LOIN := Color(0.16, 0.18, 0.20)     # fenêtres de loin : aplat sombre sur le mur
const BATI_BALCON := Color(0.58, 0.56, 0.53)         # dalles de balcon : béton
const BATI_RAMBARDE := Color(0.27, 0.27, 0.28)       # garde-corps des balcons : métal sombre
const DECOR_BOIS := Color(0.40, 0.29, 0.19)          # (1.58.0) bancs, pupitres, tables : bois ciré
const DECOR_PIERRE := Color(0.66, 0.63, 0.57)        # autel : pierre claire
const DECOR_TABLEAU := Color(0.14, 0.22, 0.18)       # tableau noir des classes : vert ardoise
const BATI_CLOCHER_TOIT := Color(0.26, 0.28, 0.31)   # flèches des clochers, toits des tours : ardoise
const BATI_ABAT_SON := Color(0.12, 0.12, 0.13)       # baies du clocher : ombre
const RUINE_SALISSURE := Color(0.36, 0.38, 0.31)     # (1.59.0) murs des ruines : salis, verdis par la mousse
const RUINE_GRAVATS := Color(0.44, 0.41, 0.37)       # tas de gravats sous les trous du toit
const RUINE_PIERRE := Color(0.47, 0.44, 0.39)        # (1.60.0) moellons sous l'enduit tombé
const RUINE_JOINT := Color(0.30, 0.28, 0.25)         # joints entre les pierres
const RUINE_MOUSSE := Color(0.30, 0.36, 0.20)        # mousse verte
const RUINE_LIERRE := Color(0.17, 0.27, 0.13)        # lierre sombre
const RUINE_SUIE := Color(0.10, 0.09, 0.09)          # traces d'un vieil incendie
const RUINE_BOIS := Color(0.27, 0.20, 0.14)          # poutres brisées, planches
const PONT_TABLIER := Color(0.30, 0.30, 0.29)        # (1.73.0) dessus d'un pont de route : bitume vieilli
const PONT_BALLAST := Color(0.33, 0.31, 0.28)        # pont de voie ferrée : ballast
const PONT_PLANCHES := Color(0.38, 0.30, 0.22)       # passerelle : planches
const PONT_RAIL := Color(0.36, 0.25, 0.20)           # rails rouillés
const PONT_PIERRE := Color(0.50, 0.47, 0.42)         # flancs et dessous du tablier : béton, pierre
const PONT_GARDE := Color(0.54, 0.51, 0.46)          # garde-corps (muret)
const PONT_PILE := Color(0.46, 0.43, 0.39)           # piles
const TUNNEL_SOL := Color(0.27, 0.27, 0.26)          # (1.86.0) plancher d'un tunnel : bitume sombre
const TUNNEL_MUR := Color(0.43, 0.41, 0.38)          # murs et façades d'un tunnel : béton
const TUNNEL_TOIT := Color(0.38, 0.36, 0.33)         # toit d'un tunnel
## (1.52.0) Styles des bâtiments par région (noyau/styles_batiments.gd) : [couleurs des murs, couleurs des toits en
## pente, couleur des toits plats]. Une couleur de mur et une de toit tirées par bâtiment (doublons = plus fréquentes).
const STYLES_BATI := {
	"bretagne": [[Color(0.86, 0.85, 0.80), Color(0.60, 0.58, 0.55), Color(0.70, 0.67, 0.62), Color(0.88, 0.87, 0.83)],   # chaux, granit
		[Color(0.20, 0.21, 0.24)], Color(0.36, 0.36, 0.37)],                                                             # ardoise
	"nord_france": [[Color(0.88, 0.85, 0.78), Color(0.84, 0.78, 0.68), Color(0.80, 0.76, 0.70), Color(0.66, 0.40, 0.32)],   # crépi, pierre, brique
		[Color(0.48, 0.25, 0.18), Color(0.48, 0.25, 0.18), Color(0.22, 0.23, 0.26)], Color(0.38, 0.37, 0.36)],             # tuiles plates, ardoise
	"sud_france": [[Color(0.90, 0.82, 0.66), Color(0.86, 0.76, 0.60), Color(0.92, 0.88, 0.80), Color(0.88, 0.80, 0.70)],   # ocre, pierre blonde, blanc
		[Color(0.72, 0.40, 0.25), Color(0.66, 0.36, 0.24), Color(0.76, 0.48, 0.32)], Color(0.42, 0.40, 0.38)],             # tuiles canal
	"europe_nord": [[Color(0.62, 0.33, 0.26), Color(0.55, 0.30, 0.25), Color(0.86, 0.84, 0.78), Color(0.80, 0.76, 0.68)],   # brique, enduit
		[Color(0.55, 0.25, 0.18), Color(0.30, 0.28, 0.28), Color(0.50, 0.22, 0.17)], Color(0.36, 0.36, 0.37)],             # tuiles rouges, ardoise
	"mediterranee": [[Color(0.94, 0.92, 0.88), Color(0.92, 0.84, 0.68), Color(0.90, 0.78, 0.62), Color(0.95, 0.94, 0.90)],   # blanc, ocre
		[Color(0.74, 0.42, 0.26), Color(0.68, 0.38, 0.24)], Color(0.80, 0.76, 0.70)],                                       # tuiles canal, terrasses claires
	"froid": [[Color(0.56, 0.17, 0.13), Color(0.86, 0.74, 0.42), Color(0.88, 0.88, 0.84), Color(0.55, 0.58, 0.55)],   # rouge de Falun, jaune, blanc, gris
		[Color(0.20, 0.20, 0.23), Color(0.24, 0.26, 0.24)], Color(0.34, 0.34, 0.35)],                                  # tôle sombre
	"amerique_nord": [[Color(0.90, 0.90, 0.86), Color(0.80, 0.82, 0.80), Color(0.70, 0.75, 0.80), Color(0.86, 0.80, 0.66)],   # bardage clair
		[Color(0.27, 0.27, 0.29), Color(0.33, 0.30, 0.27)], Color(0.40, 0.40, 0.41)],                                        # bardeaux bitumés
	"latine": [[Color(0.92, 0.86, 0.72), Color(0.82, 0.88, 0.80), Color(0.90, 0.76, 0.70), Color(0.94, 0.92, 0.86)],   # pastels, blanc
		[Color(0.70, 0.40, 0.26), Color(0.62, 0.36, 0.24)], Color(0.62, 0.60, 0.56)],                                  # tuiles, terrasses
	"tropical": [[Color(0.92, 0.90, 0.82), Color(0.88, 0.80, 0.60), Color(0.76, 0.86, 0.80), Color(0.92, 0.82, 0.76)],   # pastels
		[Color(0.46, 0.48, 0.52), Color(0.55, 0.36, 0.28), Color(0.40, 0.46, 0.44)], Color(0.55, 0.55, 0.54)],           # tôle grise, rouillée, verte
	"aride": [[Color(0.80, 0.68, 0.50), Color(0.86, 0.76, 0.60), Color(0.74, 0.60, 0.44), Color(0.90, 0.86, 0.78)],   # terre crue, ocre
		[Color(0.66, 0.54, 0.40)], Color(0.76, 0.66, 0.52)],                                                          # terrasses de terre
	"steppe": [[Color(0.76, 0.68, 0.56), Color(0.84, 0.82, 0.76), Color(0.70, 0.72, 0.74)],   # terre, enduit, gris
		[Color(0.42, 0.46, 0.50), Color(0.32, 0.42, 0.40)], Color(0.58, 0.54, 0.48)],          # tôle grise ou verte
	"asie_est": [[Color(0.88, 0.88, 0.86), Color(0.76, 0.76, 0.74), Color(0.84, 0.78, 0.68)],   # enduit clair, béton, bois
		[Color(0.26, 0.28, 0.32), Color(0.30, 0.34, 0.40), Color(0.50, 0.30, 0.24)], Color(0.55, 0.55, 0.55)],   # tuiles grises, bleutées, rouges
	"oceanie": [[Color(0.66, 0.42, 0.34), Color(0.88, 0.86, 0.80), Color(0.80, 0.78, 0.70)],   # brique, bardage
		[Color(0.46, 0.48, 0.52), Color(0.36, 0.38, 0.36), Color(0.58, 0.30, 0.22)], Color(0.50, 0.50, 0.50)],   # tôle, tuiles
}
const HAIE := Color(0.22, 0.31, 0.16)               # (1.31.0) haies du bocage : buissons vert sombre
const BUISSON := Color(0.30, 0.38, 0.20)            # buissons des jardins abandonnés, friches
const HERBE_FISSURE := Color(0.45, 0.50, 0.30)      # herbes dans les fissures du goudron et du béton
const ALGUES := Color(0.20, 0.20, 0.13)             # laisse de mer (1.29.1) : algues sèches, brun vert très sombre
const COQUILLAGE := Color(0.86, 0.83, 0.76)         # coquillages : blanc cassé
const BOIS_FLOTTE := Color(0.64, 0.60, 0.54)        # bois flotté : gris argenté
const OYAT := Color(0.56, 0.62, 0.46)               # oyat des dunes (1.29.0) : vert glauque, pâle
# Saisons (1.46.0, noyau/saisons.gd) : feuillus, herbe, fougères et sol de loin au fil de l'année.
const FEUILLE_TENDRE := Color(0.45, 0.58, 0.25)     # jeunes feuilles d'avril-mai : vert tendre
const FEUILLE_JAUNE := Color(0.64, 0.56, 0.26)      # feuilles d'octobre : jaune d'or (bouleaux, peupliers, charmes)
const FEUILLE_ROUSSE := Color(0.54, 0.34, 0.19)     # feuilles d'octobre : roux (chênes, hêtres, châtaigniers)
const ARBRE_RAMURE := Color(0.36, 0.32, 0.30)       # branches nues de l'hiver : gris-brun violacé
const HERBE_TENDRE := Color(0.46, 0.66, 0.22)       # herbe qui pousse au printemps : vert vif
const HERBE_HIVER := Color(0.42, 0.42, 0.31)        # herbe d'hiver : vert éteint, grisé
const FOUGERE_ROUSSE := Color(0.46, 0.32, 0.20)     # fougère sèche (octobre à avril) : roux brun
const SOL_AUTOMNE := Color(0.50, 0.36, 0.20)        # forêts vues de loin en octobre : roux
const SOL_HIVER := Color(0.36, 0.33, 0.29)          # forêts vues de loin l'hiver : brun gris des bois nus
const PALMIER_TRONC := Color(0.45, 0.40, 0.33)      # (1.49.0) palmier : stipe gris-brun clair
const PALMIER_PALMES := Color(0.30, 0.40, 0.20)     # palmes : vert franc un peu jaune
const NEIGE := Color(0.90, 0.92, 0.95)              # (1.50.0) neige au sol, sur les arbres et l'herbe : blanc bleuté
# Cultures (1.51.0, noyau/cultures.gd) : [vert, mûr, fleurs] de chaque culture ; sèche : CULTURE_SECHE.
const CULTURES_COULEURS := {
	"ble": [Color(0.36, 0.50, 0.22), Color(0.74, 0.64, 0.36), Color(0.74, 0.64, 0.36)],        # blé : vert, doré
	"mais": [Color(0.30, 0.46, 0.20), Color(0.66, 0.58, 0.40), Color(0.72, 0.62, 0.38)],       # maïs : vert franc, beige ; panicules
	"colza": [Color(0.32, 0.44, 0.26), Color(0.50, 0.44, 0.28), Color(0.86, 0.78, 0.22)],      # colza : vert bleuté, fleurs jaunes
	"tournesol": [Color(0.32, 0.46, 0.20), Color(0.40, 0.32, 0.22), Color(0.88, 0.72, 0.18)],  # tournesol : capitules jaunes puis bruns
	"riz": [Color(0.38, 0.56, 0.22), Color(0.72, 0.62, 0.34), Color(0.72, 0.62, 0.34)],        # riz : vert vif, doré
	"riz_tropical": [Color(0.38, 0.56, 0.22), Color(0.72, 0.62, 0.34), Color(0.72, 0.62, 0.34)],
	"canne": [Color(0.34, 0.48, 0.24), Color(0.34, 0.48, 0.24), Color(0.34, 0.48, 0.24)],      # canne à sucre : toujours verte
	"sorgho": [Color(0.32, 0.46, 0.22), Color(0.58, 0.40, 0.26), Color(0.56, 0.34, 0.24)],     # sorgho : panicules rousses
	"coton": [Color(0.30, 0.42, 0.22), Color(0.40, 0.36, 0.26), Color(0.90, 0.89, 0.85)],      # coton : capsules blanches
	"soja": [Color(0.32, 0.46, 0.22), Color(0.62, 0.54, 0.32), Color(0.62, 0.54, 0.32)],       # soja : jaunit à l'automne
}
const CULTURE_SECHE := Color(0.50, 0.44, 0.34)      # cultures sèches sur pied, puis couchées : paille grise
const ARBRE_SAULE := Vector3(1.12, 1.08, 1.12)      # saule (1.28.0) : feuillu plus clair et argenté (× couleur du feuillu)
const ARBRE_AULNE := Vector3(0.78, 0.86, 0.80)      # aulne : feuillu plus sombre
const LANDE_BRUYERE := Color(0.30, 0.30, 0.20)      # bruyère : vert brun sombre, ras
const LANDE_GENET := Color(0.32, 0.45, 0.20)        # genêt : vert vif, haut
const LANDE_AJONC := Color(0.20, 0.30, 0.17)        # ajonc : vert très sombre, piquant
# Fleurs et fruits (1.26.0, noyau/fruits.gd) : [fleur, fruit à moitié mûr, fruit mûr] par espèce ;
# les fruits partent de FRUIT_VERT.
const FRUIT_VERT := Color(0.42, 0.56, 0.20)         # fruit vert (pas mûr)
## Feu de camp (1.43.0).
const FEU_FLAMME := Color(1.00, 0.55, 0.15)         # flamme orangée (émissive)
const FEU_BRAISE := Color(0.55, 0.12, 0.04)         # braises rougeoyantes (feu presque éteint)
const FEU_BUCHE := Color(0.30, 0.20, 0.12)          # bois du foyer
const FEU_CENDRE := Color(0.18, 0.17, 0.16)         # bois brûlé, feu éteint
const FEU_CHARBON := Color(0.07, 0.065, 0.06)       # (1.48.2) bûches carbonisées
const FEU_CENDRES := Color(0.58, 0.57, 0.55)        # (1.48.2) tas de cendres grises
const FEU_NOIRCI := Color(0.10, 0.095, 0.09)        # (1.48.2) sol noirci du foyer
const FEU_LUMIERE := Color(1.00, 0.62, 0.30)        # lumière du feu
const FEU_COEUR := Color(1.00, 0.92, 0.55)          # (1.79.0) cœur jaune clair de la flamme
const FEU_ROUGE := Color(0.85, 0.20, 0.05)          # (1.79.0) pointe rouge de la flamme, lumière qui rougit
const FEU_BRAISES := Color(1.00, 0.30, 0.06)        # (1.79.0) braises rougeoyantes sous les flammes
const FEU_FUMEE := Color(0.32, 0.31, 0.30)          # (1.79.0) fumée grise
const FEU_ETINCELLE := Color(1.00, 0.78, 0.35)      # (1.79.0) étincelles
const RODEUR_CORPS := Color(0.07, 0.075, 0.09)       # (1.70.0) rôdeur de la nuit : silhouette sombre
const RODEUR_YEUX := Color(0.78, 0.86, 0.95)        # (1.70.0) yeux pâles (émissifs)
const BARRICADE_TOLE := Color(0.46, 0.48, 0.50)        # (1.72.0) barricade de tôle
const BARRICADE_ABIMEE := Color(0.12, 0.09, 0.07)     # (1.72.0) barricade abîmée : teinte vers laquelle elle s'assombrit
const FRUITS_COULEURS := {
	"pommier": [Color(0.96, 0.86, 0.88), Color(0.66, 0.55, 0.18), Color(0.72, 0.20, 0.12)],     # fleurs rosées, pommes rouges
	"poirier": [Color(0.95, 0.94, 0.90), Color(0.60, 0.62, 0.22), Color(0.76, 0.66, 0.28)],     # fleurs blanches, poires jaunes
	"merisier": [Color(0.97, 0.96, 0.92), Color(0.75, 0.30, 0.15), Color(0.48, 0.04, 0.08)],    # fleurs blanches, cerises rouge sombre
	"chataignier": [Color(0.88, 0.82, 0.50), Color(0.50, 0.55, 0.20), Color(0.45, 0.32, 0.16)], # chatons crème, bogues vertes puis brunes
	"ronce": [Color(0.95, 0.85, 0.88), Color(0.62, 0.10, 0.10), Color(0.10, 0.04, 0.08)],      # fleurs rose pâle, mûres rouges puis noires
	"vigne": [Color(0.70, 0.72, 0.45), Color(0.40, 0.32, 0.30), Color(0.22, 0.10, 0.24)],      # fleurs vert pâle, raisin qui vire au noir violacé
	"genet": [Color(0.95, 0.80, 0.15), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0)],         # genêt : jaune vif (pas de fruits montrés)
	"ajonc": [Color(0.96, 0.76, 0.10), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0)],         # ajonc : jaune d'or
	"bruyere": [Color(0.62, 0.38, 0.62), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0)],       # bruyère : mauve
}
const PALETTE_SOL: Array[Color] = [SOL_RIEN, SOL_CHAMP, SOL_PRAIRIE, SOL_FORET, SOL_HUMIDE, SOL_SABLE, SOL_ROCHE, SOL_GLACE,
	SOL_VILLE, SOL_ACTIVITE, SOL_EQUIPEMENT, SOL_BATI, SOL_ROUTE, SOL_CHEMIN, SOL_RAIL, SOL_VERGER, SOL_VIGNE, SOL_LANDE, SOL_ROSELIERE, SOL_MARECAGE]   # une couleur par classe (32 au plus : shaders)

const DOSSIER := "res://polices/"                   # .gdignore : lues telles quelles, sans import Godot

static var _polices := {}                           # nom du fichier → police déjà chargée


## Police des titres (capitales condensées).
static func titre() -> Font:
	return _police("BarlowCondensed-SemiBold.ttf")


## Police du texte courant.
static func texte() -> Font:
	return _police("Barlow-Regular.ttf")


## Police du texte appuyé (noms d'objets).
static func texte_moyen() -> Font:
	return _police("Barlow-Medium.ttf")


## Police à chasse fixe pour les chiffres (les colonnes restent alignées).
static func chiffres() -> Font:
	return _police("JetBrainsMono.ttf")


# Charge une police une seule fois ; sans le fichier, on garde la police de Godot (jamais de plantage).
static func _police(nom: String) -> Font:
	if _polices.has(nom):
		return _polices[nom]
	var f := FontFile.new()
	var police: Font = ThemeDB.fallback_font                     # police de secours de Godot
	if f.load_dynamic_font(DOSSIER + nom) == OK:                 # lecture directe du fichier .ttf
		police = f
	else:
		push_warning("Police absente : " + DOSSIER + nom)
	_polices[nom] = police
	return police


## Écrit un nombre à la française : 12,4 (une décimale) ; 3 (sans décimale s'il est rond).
static func nombre(v: float, decimales := 1) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(roundi(v))                                    # nombre rond : pas de virgule
	return (("%." + str(decimales) + "f") % v).replace(".", ",")   # virgule décimale

# (1.72.0) Couleurs de l'artisanat, par nom (celles que les fichiers donnees/artisanat/*.json citent : « couleur »,
# icône) : bois neuf, bois sombre, bois gris (vieilli), pierre, fer.
const COULEURS_METIERS := {
	"bois_clair": Color(0.62, 0.48, 0.30), "bois_sombre": Color(0.34, 0.24, 0.15), "bois_gris": Color(0.46, 0.42, 0.36),
	"pierre": Color(0.55, 0.55, 0.52), "fer": Color(0.46, 0.50, 0.54), "terre": Color(0.40, 0.29, 0.19),
}

# (1.95.0) Couleurs du trafic aérien et maritime (monde/trafic.gd) : avions, coques de bateaux, feux de nuit.
const AVION_CORPS := Color(0.86, 0.87, 0.88)              # fuselage blanc cassé
const AVION_AILES := Color(0.70, 0.72, 0.75)              # ailes et dérive, gris clair
const AVION_FEU_BLANC := Color(1.0, 0.97, 0.88)           # feu à éclats blanc
const AVION_FEU_ROUGE := Color(1.0, 0.18, 0.12)           # feu anticollision rouge
const BATEAU_COQUES := [Color(0.16, 0.20, 0.30), Color(0.40, 0.14, 0.12), Color(0.20, 0.30, 0.24), Color(0.12, 0.12, 0.13)]   # bleu nuit, rouge brique, vert sapin, noir
const BATEAU_SUPERSTRUCTURE := Color(0.88, 0.88, 0.84)    # château et passerelle, blanc cassé
const BATEAU_FEU := Color(1.0, 0.95, 0.80)                # feu de tête de mât, blanc chaud

# (1.98.0) Formes des bateaux du trafic (monde/formes_bateaux.gd) : carène, ponts, conteneurs, cheminées, voiles.
const BATEAU_CARENE := Color(0.42, 0.13, 0.11)            # carène sous la flottaison : antifouling rouge brique
const BATEAU_PONT := Color(0.38, 0.40, 0.38)              # pont de cargo : gris
const BATEAU_PONT_BOIS := Color(0.55, 0.42, 0.28)         # pont de voilier : teck
const BATEAU_VITRES := Color(0.10, 0.13, 0.17)            # vitres sombres
const BATEAU_CHEMINEE := Color(0.70, 0.18, 0.12)          # cheminée rouge
const FERRY_CHEMINEE := Color(0.15, 0.25, 0.50)           # cheminée de ferry : bleu
const BATEAU_MAT := Color(0.70, 0.70, 0.68)               # mât et bôme : alu
const BATEAU_VOILE := Color(0.93, 0.92, 0.88)             # voiles blanc cassé
const PETROLIER_PONT := Color(0.45, 0.22, 0.17)           # pont de pétrolier : rouge rouille
const PETROLIER_TUYAU := Color(0.55, 0.52, 0.45)          # tuyauteries et écoutilles
const CONTENEURS := [Color(0.72, 0.18, 0.14), Color(0.16, 0.34, 0.62), Color(0.88, 0.60, 0.16), Color(0.22, 0.46, 0.30), Color(0.60, 0.60, 0.58), Color(0.35, 0.22, 0.45), Color(0.80, 0.78, 0.72)]
const BATEAU_TEINTES := [Color(0.16, 0.20, 0.30), Color(0.55, 0.16, 0.13), Color(0.20, 0.32, 0.25), Color(0.14, 0.14, 0.15), Color(0.62, 0.60, 0.55), Color(0.20, 0.30, 0.55)]   # teintes de coque, une par bateau
