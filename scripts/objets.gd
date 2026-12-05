# Catalogue des objets du jeu : chaque objet est décrit UNE fois ici, en texte.
# Il servira ensuite à la récolte, à l'artisanat, à l'agriculture et à la survie.
# Champs de chaque fiche :
#   nom, description : textes affichés ;
#   taille : place dans la grille du sac, en cases (largeur, hauteur) ;
#   poids : en kilogrammes, pour UN objet (sans son contenu) ;
#   pile : combien d'objets identiques tiennent dans une seule case (1 = pas empilable) ;
#   genre : outil, nourriture, contenant, materiau, soin, document, ou un emplacement
#           d'équipement (tete, torse, jambes, pieds, dos) ;
#   ceinture : vrai si l'objet peut se ranger à la ceinture (touches 1 à 5) ;
#   usage : ce que fait « Utiliser » (manger, boire, soigner, ou "" = rien pour l'instant) ;
#   contenance : litres que peut contenir un contenant (gourde).
extends RefCounted

const CATALOGUE := {
	"couteau": {"nom": "Couteau", "description": "Couteau pliant à lame d'acier. Pour couper la corde, vider un poisson ou tailler du bois.",
		"taille": Vector2i(1, 2), "poids": 0.15, "pile": 1, "genre": "outil", "ceinture": true, "usage": ""},
	"hachette": {"nom": "Hachette", "description": "Petite hache à manche de frêne. Fend le bois et abat les jeunes arbres.",
		"taille": Vector2i(1, 3), "poids": 0.9, "pile": 1, "genre": "outil", "ceinture": true, "usage": ""},
	"lampe": {"nom": "Lampe torche", "description": "Lampe électrique étanche. Touche L pour l'allumer.",
		"taille": Vector2i(2, 1), "poids": 0.3, "pile": 1, "genre": "outil", "ceinture": true, "usage": ""},
	"briquet": {"nom": "Briquet", "description": "Briquet à essence. Allume un feu même par vent fort.",
		"taille": Vector2i(1, 1), "poids": 0.05, "pile": 1, "genre": "outil", "ceinture": true, "usage": ""},
	"gourde": {"nom": "Gourde", "description": "Gourde en fer-blanc, bouchon de liège. Se remplit à une source, une rivière ou un lac (pas à la mer).",
		"taille": Vector2i(1, 2), "poids": 0.25, "pile": 1, "genre": "contenant", "ceinture": true, "usage": "boire", "contenance": 1.0},
	"pain": {"nom": "Pain", "description": "Pain de campagne, croûte épaisse. Se garde quelques jours.",
		"taille": Vector2i(2, 1), "poids": 0.5, "pile": 2, "genre": "nourriture", "ceinture": true, "usage": "manger"},
	"pomme": {"nom": "Pomme", "description": "Pomme à cidre, un peu acide.",
		"taille": Vector2i(1, 1), "poids": 0.15, "pile": 6, "genre": "nourriture", "ceinture": true, "usage": "manger"},
	"champignon": {"nom": "Cèpe", "description": "Cèpe de Bordeaux, ramassé sous les chênes. Meilleur cuit.",
		"taille": Vector2i(1, 1), "poids": 0.08, "pile": 8, "genre": "nourriture", "ceinture": true, "usage": "manger"},
	"pansement": {"nom": "Bandage", "description": "Bande de gaze propre, pour une coupure ou une écorchure.",
		"taille": Vector2i(1, 1), "poids": 0.02, "pile": 5, "genre": "soin", "ceinture": true, "usage": "soigner"},
	"corde": {"nom": "Corde, 10 m", "description": "Cordage de chanvre de 10 mètres. Amarrer, attacher, grimper.",
		"taille": Vector2i(2, 2), "poids": 1.2, "pile": 1, "genre": "materiau", "ceinture": false, "usage": ""},
	"bois": {"nom": "Bûche", "description": "Bûche de chêne sec, pour le feu ou pour construire.",
		"taille": Vector2i(3, 1), "poids": 1.5, "pile": 4, "genre": "materiau", "ceinture": false, "usage": ""},
	"silex": {"nom": "Silex", "description": "Éclat de silex tranchant, trouvé sur la grève.",
		"taille": Vector2i(1, 1), "poids": 0.1, "pile": 10, "genre": "materiau", "ceinture": false, "usage": ""},
	"carte": {"nom": "Carte", "description": "Carte du pays, pliée en huit. Touche M pour l'ouvrir.",
		"taille": Vector2i(2, 1), "poids": 0.05, "pile": 1, "genre": "document", "ceinture": false, "usage": ""},
	"bonnet": {"nom": "Bonnet de laine", "description": "Bonnet de marin en laine bouillie, chaud même mouillé.",
		"taille": Vector2i(1, 1), "poids": 0.1, "pile": 1, "genre": "tete", "ceinture": false, "usage": ""},
	"vareuse": {"nom": "Vareuse", "description": "Vareuse de toile épaisse, coupe-vent.",
		"taille": Vector2i(2, 2), "poids": 0.8, "pile": 1, "genre": "torse", "ceinture": false, "usage": ""},
	"pantalon": {"nom": "Pantalon de toile", "description": "Pantalon de travail en toile solide.",
		"taille": Vector2i(2, 2), "poids": 0.7, "pile": 1, "genre": "jambes", "ceinture": false, "usage": ""},
	"bottes": {"nom": "Bottes", "description": "Bottes de caoutchouc, pour la grève et les champs mouillés.",
		"taille": Vector2i(2, 2), "poids": 1.6, "pile": 1, "genre": "pieds", "ceinture": false, "usage": ""},
	"sac_toile": {"nom": "Sac de toile", "description": "Sac à dos de toile cirée : 8 × 6 cases. Se vide avant de l'enlever.",
		"taille": Vector2i(3, 3), "poids": 1.1, "pile": 1, "genre": "dos", "ceinture": false, "usage": "", "cases": Vector2i(8, 6)},
}

## Fiche inconnue : renvoyée pour un identifiant absent du catalogue (vieille sauvegarde…).
const INCONNU := {"nom": "Objet inconnu", "description": "", "taille": Vector2i(1, 1), "poids": 0.0, "pile": 1,
	"genre": "materiau", "ceinture": false, "usage": ""}


## Fiche d'un objet par son identifiant (« pomme »).
static func fiche(id: String) -> Dictionary:
	if CATALOGUE.has(id):
		return CATALOGUE[id]
	return INCONNU


## Nombre d'objets identiques qui tiennent dans une case.
static func pile_max(id: String) -> int:
	var f := fiche(id)
	var n: int = f["pile"]
	return n


## Taille de l'objet dans la grille, tourné d'un quart de tour ou non.
static func taille(id: String, tourne: bool) -> Vector2i:
	var f := fiche(id)
	var t: Vector2i = f["taille"]
	return Vector2i(t.y, t.x) if tourne else t


## Nom au pluriel simple pour les messages : « 3 pommes ».
static func nom(id: String) -> String:
	var f := fiche(id)
	var n: String = f["nom"]
	return n
