# Réglages d'affichage (1.87.0) : détails graphiques choisis dans le menu Échap › Affichage.
# Logique pure et lecture/écriture du fichier ; rien n'est appliqué ici (c'est jeu/rendu.gd qui le fait).
# Les valeurs par défaut reproduisent exactement le jeu d'avant : adaptées à l'Intel Iris Xe de Thierry.
# Un réglage = un nom, un libellé, la liste de ses choix, l'indice du choix par défaut et, pour ceux qui
# valent un nombre, la liste des valeurs (même ordre que les choix).
extends RefCounted

## Fichier des réglages (à part de la sauvegarde du monde).
const FICHIER := "user://affichage.cfg"

## [nom, libellé, choix, valeurs, indice par défaut]
const REGLAGES := [
	["ombres", "Ombres du soleil", ["Coupées", "Basses", "Normales", "Hautes", "Très hautes"], [0, 2048, 4096, 8192, 16384], 2],
	["ombres_distance", "Distance des ombres", ["80 m", "150 m", "250 m", "400 m", "700 m"], [80.0, 150.0, 250.0, 400.0, 700.0], 1],
	["ombres_douces", "Bords des ombres", ["Durs", "Doux", "Très doux", "Ultra"], [0, 2, 4, 5], 1],
	["msaa", "Anticrénelage (MSAA)", ["Aucun", "2x", "4x", "8x"], [0, 1, 2, 3], 0],
	["fxaa", "Anticrénelage rapide (FXAA)", ["Non", "Oui"], [0, 1], 0],
	["resolution", "Résolution du rendu", ["50 %", "67 %", "75 %", "100 %", "125 %", "150 %"], [0.5, 0.67, 0.75, 1.0, 1.25, 1.5], 3],
	["ssao", "Ombres de contact (SSAO)", ["Non", "Oui"], [0, 1], 0],
	["lueur", "Halo lumineux (glow)", ["Non", "Oui"], [0, 1], 0],
	["arbres", "Distance des arbres", ["× 0,5", "× 0,75", "× 1", "× 1,5", "× 2"], [0.5, 0.75, 1.0, 1.5, 2.0], 2],
	["herbe", "Distance de l'herbe", ["× 0,5", "× 0,75", "× 1", "× 1,5", "× 2", "× 3"], [0.5, 0.75, 1.0, 1.5, 2.0, 3.0], 2],
	["batiments", "Distance des bâtiments et intérieurs", ["× 0,5", "× 0,75", "× 1", "× 1,5", "× 2"], [0.5, 0.75, 1.0, 1.5, 2.0], 2],
	["textures", "Distance des textures de détail", ["× 0,5", "× 1", "× 2", "× 3"], [0.5, 1.0, 2.0, 3.0], 1],
	["particules", "Particules (pluie, feu, fumée)", ["25 %", "50 %", "75 %", "100 %"], [0.25, 0.5, 0.75, 1.0], 3],
	["miroir", "Reflet des miroirs (largeur de l'image)", ["Non", "Basse (320)", "Moyenne (480)", "Haute (640)", "Très haute (960)"], [0, 320, 480, 640, 960], 1],
	["vsync", "Synchronisation verticale", ["Non", "Oui"], [0, 1], 1],
	["limite", "Limite d'images par seconde", ["Aucune", "30", "60", "120", "144", "240"], [0, 30, 60, 120, 144, 240], 0],
	["plein_ecran", "Plein écran (F11)", ["Non", "Oui"], [0, 1], 0],
]

## Préréglages : indices imposés ; ce qui n'est pas cité reste au défaut. Le plein écran n'est jamais touché.
const PREREGLAGES := {
	"Iris Xe (défaut)": {},
	"Économe": {"ombres": 1, "ombres_distance": 0, "ombres_douces": 0, "resolution": 2, "arbres": 1, "herbe": 1, "batiments": 1, "textures": 0, "particules": 1, "miroir": 0},
	"Élevé": {"ombres": 3, "ombres_distance": 2, "ombres_douces": 2, "msaa": 1, "fxaa": 1, "arbres": 3, "herbe": 3, "batiments": 3, "textures": 2, "miroir": 3},
	"Ultra": {"ombres": 4, "ombres_distance": 3, "ombres_douces": 3, "msaa": 2, "ssao": 1, "lueur": 1, "arbres": 4, "herbe": 5, "batiments": 4, "textures": 3, "miroir": 4},
}

## Groupe de réglage qui allonge ou raccourcit chaque distance du profil (noyau/profil.gd).
const GROUPES_PROFIL := {
	"arbres": "arbres", "arbres_detail": "arbres", "herbe": "herbe",
	"batiments": "batiments", "fenetres": "batiments", "interieurs": "batiments",
	"textures": "textures", "textures_sol": "textures", "textures_arbres": "textures", "textures_herbe": "textures",
}

## Indice choisi pour chaque réglage (nom → indice), valeurs par défaut au départ.
static var choix: Dictionary = defauts()


## Les indices par défaut de tous les réglages.
static func defauts() -> Dictionary:
	var d := {}
	for r: Array in REGLAGES:
		d[str(r[0])] = int(r[4])
	return d


## Ligne de définition d'un réglage (vide si le nom est inconnu).
static func definition(nom: String) -> Array:
	for r: Array in REGLAGES:
		if str(r[0]) == nom:
			return r
	return []


## Valeur numérique du réglage choisi (indice borné au nombre de choix).
static func valeur(nom: String) -> float:
	var r := definition(nom)
	if r.is_empty():
		return 0.0
	var valeurs: Array = r[3]
	var i := clampi(int(choix.get(nom, r[4])), 0, valeurs.size() - 1)
	return float(valeurs[i])


## Multiplicateur d'une distance du profil (1 si aucun réglage ne la concerne).
static func echelle_profil(nom_profil: String) -> float:
	if not GROUPES_PROFIL.has(nom_profil):
		return 1.0
	return valeur(str(GROUPES_PROFIL[nom_profil]))


## Part de particules à émettre (0,25 à 1), à multiplier par le taux voulu par le système.
static func particules() -> float:
	return valeur("particules")


## Fixe un réglage par son indice ; faux si le nom ou l'indice est inconnu.
static func fixer(nom: String, indice: int) -> bool:
	var r := definition(nom)
	if r.is_empty() or indice < 0 or indice >= (r[2] as Array).size():
		return false
	choix[nom] = indice
	return true


## Applique un préréglage (le plein écran reste comme il est) ; faux si le nom est inconnu.
static func appliquer_prereglage(nom: String) -> bool:
	if not PREREGLAGES.has(nom):
		return false
	var plein: int = int(choix.get("plein_ecran", 0))
	choix = defauts()
	var p: Dictionary = PREREGLAGES[nom]
	for k: String in p:
		fixer(k, int(p[k]))
	choix["plein_ecran"] = plein
	return true


## Lit le fichier des réglages (les absents restent au défaut).
static func lire() -> void:
	choix = defauts()
	var f := ConfigFile.new()
	if f.load(FICHIER) != OK:
		return
	for r: Array in REGLAGES:
		var nom := str(r[0])
		fixer(nom, int(f.get_value("affichage", nom, r[4])))


## Écrit les réglages.
static func ecrire() -> void:
	var f := ConfigFile.new()
	for nom: String in choix:
		f.set_value("affichage", nom, int(choix[nom]))
	f.save(FICHIER)
