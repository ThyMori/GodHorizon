# Compétences (1.72.0, « à la Wurm ») : chaque métier de l'artisanat (bûcheronnage, menuiserie, taille de pierre…,
# liste dans donnees/artisanat/competences.json) a un niveau de 0 à 100 qui monte quand on travaille. Plus le
# niveau est haut, plus un travail est rapide (jusqu'à moitié moins à 100). On progresse vite au début, de moins en
# moins ensuite, et presque plus sur ce qui est trop facile (noyau/artisanat.gd : `gain`).
# Gardé dans la sauvegarde ([corps] competences). Commande `competences`.
extends Node

const ARTISANAT := preload("res://noyau/artisanat.gd")    # données et règles pures

## Niveau de chaque compétence (identifiant → 0 à 100) ; absent : 0.
var niveaux := {}

var _monde: Node                                          # le nœud Monde


func _ready() -> void:
	_monde = get_parent()
	ARTISANAT.charger()
	_monde.get_node("Interface/Console").ajouter("competences",
		"competences : niveaux ; competences <nom> <0-100> : fixe un niveau (essai)", _cmd_competences)


## Niveau d'une compétence (0 si jamais exercée).
func niveau(nom: String) -> float:
	return float(niveaux.get(nom, 0.0))


## Exerce une compétence : un travail de difficulté « difficulte » vient d'être fait. Rend un message si le niveau
## entier a changé (« Bûcheronnage : 3 »), sinon « ».
func exercer(nom: String, difficulte: float) -> String:
	if not ARTISANAT.competences.has(nom):
		return ""
	var avant := niveau(nom)
	var apres := minf(100.0, avant + ARTISANAT.gain(avant, difficulte))
	niveaux[nom] = apres
	if floori(apres) > floori(avant):
		return "%s : %d." % [str((ARTISANAT.competences[nom] as Dictionary)["nom"]), floori(apres)]
	return ""


## Niveaux à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return niveaux.duplicate()


## Niveaux relus de la sauvegarde (compétences inconnues ignorées).
func reprendre(d: Dictionary) -> void:
	niveaux = {}
	for nom: String in d:
		if ARTISANAT.competences.has(nom):
			niveaux[nom] = clampf(float(d[nom]), 0.0, 100.0)


# Commande « competences ».
func _cmd_competences(m: PackedStringArray) -> String:
	if m.size() == 2 and ARTISANAT.competences.has(m[0]):
		niveaux[m[0]] = clampf(m[1].to_float(), 0.0, 100.0)
	var lignes: Array[String] = []
	for nom: String in ARTISANAT.competences:
		lignes.append("%s (%s) : %.1f" % [str((ARTISANAT.competences[nom] as Dictionary)["nom"]), nom, niveau(nom)])
	return "\n".join(lignes)
