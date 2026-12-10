# Outils (1.72.0) : une hache, un marteau, une scie… sont des objets du sac (définis avec un champ « outil » dans
# donnees/artisanat/objets.json : type, efficacité, usages). Il suffit de les avoir dans le sac : le meilleur outil
# du type voulu sert tout seul (efficacité : durée du travail ÷ efficacité). Chaque travail use l'outil d'un usage ;
# l'exemplaire entamé est suivi (`usure`) ; à zéro il casse et sort du sac, et le suivant, neuf, prend le relais.
# Gardé dans la sauvegarde ([corps] outils). Commande `outils`.
extends Node

const ARTISANAT := preload("res://noyau/artisanat.gd")    # règles pures
const SAC := preload("res://jeu/sac.gd")                  # définitions des objets

## Usages restants du premier exemplaire de chaque outil entamé (objet → usages).
var usure := {}

var _monde: Node                                          # le nœud Monde
var _sac: Node                                            # le sac


func _ready() -> void:
	_monde = get_parent()
	_sac = _monde.get_node("Sac")
	_monde.get_node("Interface/Console").ajouter("outils",
		"outils : outils du sac et leur usure ; outils neufs : donne une hache, un marteau et une scie de fer (essai)", _cmd_outils)


## Meilleur outil du sac pour ce type : [objet, efficacité] (["", 0] : aucun).
func meilleur(type: String) -> Array:
	return ARTISANAT.meilleur_outil(_sac.contenu, SAC.OBJETS, type)


## Vrai si le sac contient un outil de ce type.
func a(type: String) -> bool:
	return str(meilleur(type)[0]) != ""


## Efficacité du meilleur outil du type (0 s'il n'y en a pas).
func efficacite(type: String) -> float:
	return float(meilleur(type)[1])


## Use d'un usage le meilleur outil du type ; rend un message s'il casse, sinon « ».
func user(type: String) -> String:
	var objet := str(meilleur(type)[0])
	if objet == "":
		return ""
	var def: Dictionary = SAC.OBJETS[objet]["outil"]
	var reste := ARTISANAT.apres_usage(float(usure.get(objet, 0.0)), float(def["usages"]))
	if reste <= 0.0:
		usure.erase(objet)
		_sac.retirer(objet, 1)
		return "%s : elle est cassée." % str(SAC.OBJETS[objet]["nom"])
	usure[objet] = reste
	return ""


## Part d'usure restante (0 à 1) du premier exemplaire de l'objet (1 : neuf).
func etat(objet: String) -> float:
	if not SAC.OBJETS.has(objet) or not (SAC.OBJETS[objet] as Dictionary).get("outil") is Dictionary:
		return 1.0
	var usages := float(((SAC.OBJETS[objet] as Dictionary)["outil"] as Dictionary)["usages"])
	return clampf(float(usure.get(objet, usages)) / usages, 0.0, 1.0)


## Usure à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return usure.duplicate()


## Usure relue de la sauvegarde.
func reprendre(d: Dictionary) -> void:
	usure = {}
	for o: String in d:
		if SAC.OBJETS.has(o) and float(d[o]) > 0.0:
			usure[o] = float(d[o])


# Commande « outils ».
func _cmd_outils(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "neufs":
		for o: String in ["hache_fer", "marteau_fer", "scie_fer", "pelle_fer"]:
			_sac.ajouter(o, 1)
	var lignes: Array[String] = []
	for o: String in _sac.contenu:
		if ARTISANAT.type_outil(o, SAC.OBJETS) != "":
			lignes.append("%s × %d : %d %% pour le premier" % [str(SAC.OBJETS[o]["nom"]), int(_sac.contenu[o]), roundi(etat(o) * 100.0)])
	return "Aucun outil dans le sac." if lignes.is_empty() else "\n".join(lignes)
