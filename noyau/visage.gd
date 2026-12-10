# Visage du personnage (1.74.0) : les choix qu'on fait devant un miroir (cheveux, barbe, yeux, teint, carrure).
# Un visage est un dictionnaire de nombres entiers (rang dans chaque liste), sauvegardé tel quel ([visage]).
# Ici : logique pure, sans accès au jeu. Les palettes de couleurs sont dans interface/charte.gd ;
# le dessin est dans joueur/apparence.gd ; l'écran de choix dans interface/ecran_visage.gd.
extends RefCounted

const CHARTE := preload("res://interface/charte.gd")      # palettes de couleurs

## Coiffures (le modèle d'origine est chauve) et barbes proposées, dans l'ordre de l'écran.
const COIFFURES: Array[String] = ["Chauve", "Rasée", "Courte", "Mi-longue", "Longue", "Queue de cheval", "Crête", "Frisée"]
const BARBES: Array[String] = ["Rasé", "Trois jours", "Moustache", "Bouc", "Bouc et moustache", "Courte", "Pleine", "Longue"]
## Carrure : 1 = normale ; facteur appliqué à la largeur et à l'épaisseur du corps (la taille ne change pas).
const CARRURES: Array[String] = ["Très fine", "Fine", "Normale", "Large", "Très large"]
const FACTEURS_CARRURE: Array[float] = [0.90, 0.95, 1.0, 1.05, 1.10]

## Les réglages, dans l'ordre de l'écran : clé, libellé, nombre de choix.
const CHAMPS: Array = [
	["coiffure", "Coiffure"], ["cheveux", "Couleur des cheveux"], ["barbe", "Barbe"], ["yeux", "Yeux"],
	["peau", "Teint"], ["carrure", "Carrure"],
]


## Visage du départ : cheveux courts châtain foncé, pas de barbe (comme l'ancien personnage chauve aux sourcils châtains).
static func defaut() -> Dictionary:
	return {"coiffure": 2, "cheveux": 2, "barbe": 0, "yeux": 0, "peau": 2, "carrure": 2}


## Nombre de choix d'un réglage.
static func nombre(cle: String) -> int:
	match cle:
		"coiffure": return COIFFURES.size()
		"cheveux": return CHARTE.CHEVEUX_TEINTES.size()
		"barbe": return BARBES.size()
		"yeux": return CHARTE.YEUX_TEINTES.size()
		"peau": return CHARTE.PEAU_TEINTES.size()
		"carrure": return CARRURES.size()
	return 1


## Nom du choix courant d'un réglage (« Châtain », « Bouc »…).
static func nom(cle: String, rang: int) -> String:
	rang = clampi(rang, 0, nombre(cle) - 1)
	match cle:
		"coiffure": return COIFFURES[rang]
		"cheveux": return str((CHARTE.CHEVEUX_TEINTES[rang] as Array)[0])
		"barbe": return BARBES[rang]
		"yeux": return str((CHARTE.YEUX_TEINTES[rang] as Array)[0])
		"peau": return str((CHARTE.PEAU_TEINTES[rang] as Array)[0])
		"carrure": return CARRURES[rang]
	return ""


## Visage valide : toutes les clés présentes, chaque rang ramené dans sa liste (une sauvegarde abîmée ne casse rien).
static func nettoyer(v: Dictionary) -> Dictionary:
	var r := defaut()
	for c: Array in CHAMPS:
		var cle: String = c[0]
		if v.has(cle):
			r[cle] = clampi(int(v[cle]), 0, nombre(cle) - 1)
	return r


## Même visage ? (compare les rangs, pas les références).
static func identiques(a: Dictionary, b: Dictionary) -> bool:
	var x := nettoyer(a)
	var y := nettoyer(b)
	for c: Array in CHAMPS:
		if x[c[0]] != y[c[0]]:
			return false
	return true


## Passe au choix suivant (sens +1) ou précédent (sens −1) d'un réglage, en bouclant.
static func tourner(v: Dictionary, cle: String, sens: int) -> Dictionary:
	var r := nettoyer(v)
	r[cle] = posmod(int(r[cle]) + sens, nombre(cle))
	return r


## Visage tiré au sort (bouton « Au hasard », commande de test).
static func hasard(rng: RandomNumberGenerator) -> Dictionary:
	var r := {}
	for c: Array in CHAMPS:
		var cle: String = c[0]
		r[cle] = rng.randi_range(0, nombre(cle) - 1)
	return r


## Couleur des cheveux et de la barbe (sRGB).
static func couleur_cheveux(v: Dictionary) -> Color:
	return (CHARTE.CHEVEUX_TEINTES[int(nettoyer(v)["cheveux"])] as Array)[1]


## Couleur de l'iris (sRGB).
static func couleur_yeux(v: Dictionary) -> Color:
	return (CHARTE.YEUX_TEINTES[int(nettoyer(v)["yeux"])] as Array)[1]


## Facteur de teint (rouge, vert, bleu) appliqué à la peau.
static func teint(v: Dictionary) -> Color:
	return (CHARTE.PEAU_TEINTES[int(nettoyer(v)["peau"])] as Array)[1]


## Facteur de largeur et d'épaisseur du corps.
static func facteur_carrure(v: Dictionary) -> float:
	return FACTEURS_CARRURE[int(nettoyer(v)["carrure"])]


## Texte d'une ligne, pour la console (« coiffure Courte, cheveux Châtain… »).
static func texte(v: Dictionary) -> String:
	var morceaux: Array[String] = []
	var n := nettoyer(v)
	for c: Array in CHAMPS:
		morceaux.append("%s : %s" % [str(c[1]).to_lower(), nom(c[0], int(n[c[0]]))])
	return ", ".join(morceaux)
