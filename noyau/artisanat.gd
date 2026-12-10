# Artisanat en données (1.72.0, logique pure) : les objets, recettes, compétences et objets à poser de l'artisanat
# sont dans des fichiers JSON de donnees/artisanat/ (objets.json, recettes.json, competences.json, poses.json) :
# ajouter une recette, un outil ou un meuble = ajouter une entrée, sans toucher au code (phases suivantes :
# argile, poterie, forge, cuisine, tonneaux, chariot... voir README « Feuille de route »).
# Lecture au premier appel de `charger()` (petits fichiers, une seule fois). Tout le reste est en fonctions
# `static` sans accès au jeu, pour pouvoir les essayer seules.
extends RefCounted

const DOSSIER := "res://donnees/artisanat/"

## Effet maximal d'une compétence (niveau 100) : un travail dure cette part en moins.
const BONUS_MAX := 0.5

## Objets de l'artisanat (nom → définition telle que dans objets.json, avec faim et soif à 0).
static var objets := {}
## Recettes (identifiant → définition de recettes.json, avec « donne » toujours rempli).
static var recettes := {}
## Compétences (identifiant → {nom, desc}).
static var competences := {}
## Objets à poser (identifiant → définition de poses.json).
static var poses := {}

static var _charge := false


## Lit les fichiers de données (une seule fois).
static func charger() -> void:
	if _charge:
		return
	_charge = true
	var o := _lire("objets.json", "objets")
	for nom: String in o:
		var d: Dictionary = (o[nom] as Dictionary).duplicate(true)
		d["faim"] = 0.0                                   # un objet d'artisanat ne se mange pas
		d["soif"] = 0.0
		objets[nom] = d
	recettes = _lire("recettes.json", "recettes")
	competences = _lire("competences.json", "competences")
	poses = _lire("poses.json", "poses")


# Lit un fichier JSON et rend son dictionnaire « cle » (vide, avec un avertissement, si le fichier est faux).
static func _lire(fichier: String, cle: String) -> Dictionary:
	var texte := FileAccess.get_file_as_string(DOSSIER + fichier)
	var json: Variant = JSON.parse_string(texte)
	if not (json is Dictionary) or not ((json as Dictionary).get(cle) is Dictionary):
		push_warning("Artisanat : %s illisible (clé « %s »)." % [fichier, cle])
		return {}
	return (json as Dictionary)[cle]


## Logique pure : durée (s) d'un travail de base « base » à ce niveau de compétence (0 à 100) et avec cet outil
## (efficacité 1 = outil normal, 0,5 = deux fois plus lent ; 1 sans outil).
static func duree(base: float, niveau: float, efficacite: float = 1.0) -> float:
	return base * (1.0 - BONUS_MAX * clampf(niveau, 0.0, 100.0) / 100.0) / clampf(efficacite, 0.2, 3.0)


## Logique pure : points de compétence gagnés par un travail de difficulté « difficulte » (niveau à partir duquel
## il est facile) à ce niveau : on progresse vite en apprenant, de moins en moins en maîtrisant.
static func gain(niveau: float, difficulte: float) -> float:
	var ecart := clampf(1.0 - (niveau - difficulte) / 60.0, 0.1, 1.0)   # trop facile : presque rien
	return 0.5 * ecart * clampf(1.0 - niveau / 100.0, 0.05, 1.0)


## Logique pure : ce qui manque dans un contenu (objet → nombre) pour une liste « faut » (objet → nombre).
static func manque(contenu: Dictionary, faut: Dictionary) -> Dictionary:
	var r := {}
	for o: String in faut:
		var n := int(faut[o]) - int(contenu.get(o, 0))
		if n > 0:
			r[o] = n
	return r


## Logique pure : type d'outil d'un objet (« hache », « scie »…), « » si ce n'est pas un outil.
static func type_outil(objet: String, defs: Dictionary) -> String:
	if not defs.has(objet):
		return ""
	var o: Dictionary = defs[objet]
	return str((o["outil"] as Dictionary)["type"]) if o.get("outil") is Dictionary else ""


## Logique pure : meilleur outil d'un type dans un contenu : [objet, efficacité], ["", 0] s'il n'y en a pas.
static func meilleur_outil(contenu: Dictionary, defs: Dictionary, type: String) -> Array:
	var meilleur := ""
	var eff := 0.0
	for o: String in contenu:
		if int(contenu[o]) > 0 and type_outil(o, defs) == type:
			var e := float((defs[o]["outil"] as Dictionary)["efficacite"])
			if e > eff:
				eff = e
				meilleur = o
	return [meilleur, eff]


## Logique pure : usure restante (usages) du premier exemplaire d'un outil après un usage ; l'exemplaire est
## cassé quand ça atteint 0. `reste` : usages restants avant (0 ou moins : exemplaire neuf).
static func apres_usage(reste: float, usages: float) -> float:
	var r := usages if reste <= 0.0 else reste
	return r - 1.0


## Logique pure : nombre de rondins que donne un tronc (hauteur et rayon du pied en m) : un rondin de 2 m
## par tranche de tronc utile (60 % de la hauteur), moins pour un tout petit arbre.
static func rondins_de(hauteur: float, rayon: float) -> int:
	if hauteur < 3.0 or rayon < 0.06:
		return 0
	return clampi(floori(hauteur * 0.6 / 2.0), 1, 8)


## Logique pure : branches que donne l'élagage d'un tronc de cette hauteur.
static func branches_de(hauteur: float) -> int:
	return clampi(roundi(hauteur * 0.35), 1, 8)


## Logique pure : durée de base (s) pour abattre un arbre de ce rayon de pied (m) avec une hache d'efficacité 1.
static func duree_abattage(rayon: float) -> float:
	return clampf(8.0 + rayon * 70.0, 8.0, 90.0)
