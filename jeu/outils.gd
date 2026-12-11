# Outils (1.72.0) : une hache, un marteau, une scie… sont des objets du sac (définis avec un champ « outil » dans
# donnees/artisanat/objets.json : type, efficacité, usages). Il suffit de les avoir dans le sac : le meilleur outil
# du type voulu sert tout seul (efficacité : durée du travail ÷ efficacité). Chaque travail use l'outil d'un usage ;
# l'exemplaire entamé est suivi (`usure`) ; à zéro il casse et sort du sac, et le suivant, neuf, prend le relais.
# Gardé dans la sauvegarde ([corps] outils). Commande `outils`.
# (1.88.0) À la Wurm / Minecraft : pour travailler dans le monde (abattre, débiter, creuser), l'outil doit être EN MAIN
# (`main`, glissé sur la case « En main » du sac ou bouton « Prendre en main ») ; `a`, `efficacite` et `user` ne
# regardent donc que l'outil tenu. Pour fabriquer (jeu/fabrication.gd), un outil du sac suffit (`a_sac`…).
# Le clic gauche (action « attaquer », souris capturée) est le bouton d'attaque : `attaque` est émis pour les
# systèmes qui travaillent la cible visée (abattage…).
extends Node

const ARTISANAT := preload("res://noyau/artisanat.gd")    # règles pures
const SAC := preload("res://jeu/sac.gd")                  # définitions des objets

## Émis quand on appuie sur le bouton d'attaque (clic gauche, souris capturée) avec un outil en main.
signal attaque

## Outil tenu en main (objet du sac, « » : mains nues).
var main := ""
## Usages restants du premier exemplaire de chaque outil entamé (objet → usages).
var usure := {}

var _monde: Node                                          # le nœud Monde
var _sac: Node                                            # le sac


func _ready() -> void:
	_monde = get_parent()
	_sac = _monde.get_node("Sac")
	if not InputMap.has_action("attaquer"):               # (1.88.0) bouton d'attaque : clic gauche
		InputMap.add_action("attaquer")
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attaquer", clic)
	_monde.get_node("Interface/Console").ajouter("outils",
		"outils : outils du sac et leur usure ; outils main <objet> : le prend en main (outils main : le range) ; outils neufs : donne une hache, un marteau et une scie de fer (essai)", _cmd_outils)


## Meilleur outil du sac pour ce type : [objet, efficacité] (["", 0] : aucun). Sert aux recettes.
func meilleur_sac(type: String) -> Array:
	return ARTISANAT.meilleur_outil(_sac.contenu, SAC.OBJETS, type)


## Outil en main pour ce type : [objet, efficacité] (["", 0] : rien en main, ou pas de ce type).
func meilleur(type: String) -> Array:
	_valider()
	if main != "" and ARTISANAT.type_outil(main, SAC.OBJETS) == type:
		return [main, float(((SAC.OBJETS[main] as Dictionary)["outil"] as Dictionary)["efficacite"])]
	return ["", 0.0]


## Vrai si l'outil EN MAIN est de ce type (travaux dans le monde).
func a(type: String) -> bool:
	return str(meilleur(type)[0]) != ""


## Vrai si le sac contient un outil de ce type (recettes).
func a_sac(type: String) -> bool:
	return str(meilleur_sac(type)[0]) != ""


## Efficacité de l'outil en main du type (0 s'il n'y en a pas).
func efficacite(type: String) -> float:
	return float(meilleur(type)[1])


## Efficacité du meilleur outil du sac pour ce type (recettes).
func efficacite_sac(type: String) -> float:
	return float(meilleur_sac(type)[1])


## Use d'un usage l'outil en main du type ; rend un message s'il casse, sinon « ».
func user(type: String) -> String:
	return _user_objet(str(meilleur(type)[0]))


## Use d'un usage le meilleur outil du sac du type (recettes).
func user_sac(type: String) -> String:
	return _user_objet(str(meilleur_sac(type)[0]))


## Prend l'outil du sac en main ; rend le message.
func tenir(objet: String) -> String:
	if int(_sac.contenu.get(objet, 0)) <= 0:
		return "Tu n'as pas ça dans ton sac."
	if ARTISANAT.type_outil(objet, SAC.OBJETS) == "":
		return "Ce n'est pas un outil."
	main = objet
	return "Tu prends %s en main." % str(SAC.OBJETS[objet]["nom"]).to_lower()


## Range l'outil en main ; rend le message.
func ranger() -> String:
	if main == "":
		return "Tu n'as rien en main."
	var nom := str(SAC.OBJETS[main]["nom"]).to_lower()
	main = ""
	return "Tu ranges %s." % nom


## Texte de la main pour l'écran (« » : mains nues).
func texte_main() -> String:
	_valider()
	return "" if main == "" else str(SAC.OBJETS[main]["nom"])


# L'outil en main doit encore être dans le sac (jeté, cassé, recyclé : les mains se vident).
func _valider() -> void:
	if main != "" and (not SAC.OBJETS.has(main) or int(_sac.contenu.get(main, 0)) <= 0):
		main = ""


# Use un usage de l'objet ; rend un message s'il casse.
func _user_objet(objet: String) -> String:
	if objet == "":
		return ""
	var def: Dictionary = SAC.OBJETS[objet]["outil"]
	var reste := ARTISANAT.apres_usage(float(usure.get(objet, 0.0)), float(def["usages"]))
	if reste <= 0.0:
		usure.erase(objet)
		_sac.retirer(objet, 1)
		_valider()
		return "%s : elle est cassée." % str(SAC.OBJETS[objet]["nom"])
	usure[objet] = reste
	return ""


# Clic d'attaque : émis seulement avec un outil en main et la souris capturée (en jeu, pas dans une fenêtre).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attaquer") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and main != "":
		var joueur := _monde.get_node_or_null("Joueur")
		if joueur != null and bool(joueur.commandes_actives):
			attaque.emit()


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
func reprendre(d: Dictionary, tenu: String = "") -> void:
	main = tenu if SAC.OBJETS.has(tenu) else ""
	usure = {}
	for o: String in d:
		if SAC.OBJETS.has(o) and float(d[o]) > 0.0:
			usure[o] = float(d[o])


# Commande « outils ».
func _cmd_outils(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "main":
		return tenir(m[1])
	if m.size() == 1 and m[0] == "main":
		return ranger() if main != "" else "Rien en main. outils main <objet> : prend un outil du sac."
	if m.size() == 1 and m[0] == "neufs":
		for o: String in ["hache_fer", "marteau_fer", "scie_fer", "pelle_fer"]:
			_sac.ajouter(o, 1)
	var lignes: Array[String] = []
	for o: String in _sac.contenu:
		if ARTISANAT.type_outil(o, SAC.OBJETS) != "":
			lignes.append("%s × %d : %d %% pour le premier" % [str(SAC.OBJETS[o]["nom"]), int(_sac.contenu[o]), roundi(etat(o) * 100.0)])
	return "Aucun outil dans le sac." if lignes.is_empty() else "\n".join(lignes)
