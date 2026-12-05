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
# Couleurs d'état, les mêmes partout dans le jeu.
const ETAT_EN_LIGNE := Color(0.42, 0.72, 0.38)      # vert : en ligne, tout est chargé
const ETAT_CHARGEMENT := Color(0.90, 0.62, 0.20)    # orange : chargement en cours
const ETAT_HORS_LIGNE := Color(0.82, 0.27, 0.22)    # rouge : hors ligne
const ETAT_MER_SIMULEE := Color(0.30, 0.55, 0.92)   # bleu : mer simulée (pas la vraie houle ni la vraie marée)
const ETAT_METEO_SIMULEE := Color(0.95, 0.95, 0.95) # blanc : météo simulée (pas la vraie météo)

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
