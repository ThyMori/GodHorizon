# (1.54.0) Vêtements : les habits sont des objets. Ceux qu'on porte sont « sur toi » (ils ne prennent
# pas de place dans le sac), les autres sont rangés dans le sac (jeu/sac.gd). Chacun a un emplacement
# (un seul habit par emplacement), une isolation (clo, lue par jeu/chaleur.gd pour le froid) et une
# protection contre la pluie (0 à 1, lue à l'étape 3 pour l'humidité). Porter un habit remet dans le sac
# celui qui était au même emplacement ; retirer un habit le range dans le sac (s'il y a de la place).
# Ce qui se voit sur le personnage (joueur/corps.gd) : le haut (manteau, sinon veste, sinon pull),
# le pantalon et les chaussures ; le bonnet et les gants ne se dessinent pas encore.
# Au tout début (ou sur une ancienne sauvegarde), on porte veste, pantalon et chaussures de toile, et le
# sac reçoit une fois pour toutes un pull de laine, un ciré, un bonnet et des gants.
# Les règles (isolation, protection, couleur du haut) sont des fonctions pures.
extends Node

const CHARTE := preload("res://interface/charte.gd")   # couleurs des habits
const SAC := preload("res://jeu/sac.gd")               # noms des objets

## Emplacements, de la tête aux pieds (ordre d'affichage) et leur nom.
const EMPLACEMENTS: Array[String] = ["tete", "pull", "veste", "manteau", "mains", "pantalon", "chaussures"]
const NOMS_EMPLACEMENTS := {"tete": "Tête", "pull": "Sous la veste", "veste": "Veste", "manteau": "Par-dessus",
	"mains": "Mains", "pantalon": "Jambes", "chaussures": "Pieds"}
## Habits connus : emplacement, isolation (clo), protection contre la pluie (0 à 1), couleur (charte).
## Leur nom affiché est dans jeu/sac.gd (OBJETS), comme tout objet du sac.
const HABITS := {
	"veste_toile": {"place": "veste", "clo": 0.35, "pluie": 0.2},
	"pantalon_toile": {"place": "pantalon", "clo": 0.25, "pluie": 0.1},
	"chaussures_marche": {"place": "chaussures", "clo": 0.1, "pluie": 0.6},
	"pull_laine": {"place": "pull", "clo": 0.5, "pluie": 0.0},
	"cire": {"place": "manteau", "clo": 0.15, "pluie": 0.9},
	"bonnet": {"place": "tete", "clo": 0.15, "pluie": 0.0},
	"gants": {"place": "mains", "clo": 0.15, "pluie": 0.0},
	"manteau_laine": {"place": "manteau", "clo": 0.6, "pluie": 0.35},   # (1.56.0) trouvés dans les maisons
	"cape_laine": {"place": "manteau", "clo": 0.45, "pluie": 0.5},
}
## Habits portés au tout début.
const PORTES_DEPART := {"veste": "veste_toile", "pantalon": "pantalon_toile", "chaussures": "chaussures_marche"}
## Habits donnés dans le sac au tout début (une seule fois).
const SAC_DEPART: Array[String] = ["pull_laine", "cire", "bonnet", "gants"]
## Isolation des dessous (tee-shirt, sous-vêtements), toujours portés.
const CLO_DESSOUS := 0.2
## Emplacements qui couvrent le haut du corps contre la pluie (le plus protecteur compte).
const HAUT: Array[String] = ["manteau", "veste", "pull"]

## Habits portés : emplacement → objet.
var portes := {}
## Vrai une fois les habits du départ donnés (sauvegardé : on ne les redonne pas).
var donnes := false

var _monde: Node                                       # le nœud Monde
var _sac: Node                                         # le sac (jeu/sac.gd)
var _corps: Node                                       # le personnage dessiné (joueur/corps.gd)


func _ready() -> void:
	_monde = get_parent()
	_sac = _monde.get_node("Sac")
	_corps = _monde.get_node("Joueur/Personnage")
	_monde.get_node("Interface/Console").ajouter("habits",
		"habits : ce que tu portes, isolation et protection ; habits porter <objet> ; habits retirer <emplacement> ; habits donner : redonne les habits du départ (essai). Objets : " + ", ".join(HABITS.keys()), _cmd_habits)
	depart.call_deferred()                             # après la relecture de la sauvegarde (même image)


## Habits du départ, si ce n'est pas déjà fait (nouvelle partie ou sauvegarde d'avant 1.54.0).
func depart() -> void:
	if donnes:
		return
	if portes.is_empty():
		portes = PORTES_DEPART.duplicate()
	for o: String in SAC_DEPART:
		_sac.call("ajouter", o, 1)
	donnes = true
	_habiller()


## Logique pure : isolation totale (clo) des habits portés, dessous compris.
static func isolation(p: Dictionary) -> float:
	var clo := CLO_DESSOUS
	for e: String in p:
		var h: Dictionary = HABITS.get(str(p[e]), {})
		clo += float(h.get("clo", 0.0))
	return clo


## Logique pure : protection du haut du corps contre la pluie (0 à 1 : la meilleure couche du haut).
static func protection(p: Dictionary) -> float:
	var meilleure := 0.0
	for e: String in HAUT:
		if p.has(e):
			var h: Dictionary = HABITS.get(str(p[e]), {})
			meilleure = maxf(meilleure, float(h.get("pluie", 0.0)))
	return meilleure


## Logique pure : objet qu'on voit sur le haut du corps (manteau, sinon veste, sinon pull), "" si aucun.
static func haut_visible(p: Dictionary) -> String:
	for e: String in HAUT:
		if p.has(e):
			return str(p[e])
	return ""


## Porte un habit du sac ; celui qui était au même emplacement retourne dans le sac. Rend le message.
func porter(objet: String) -> String:
	if not HABITS.has(objet):
		return "Ce n'est pas un habit."
	if not bool(_sac.call("retirer", objet, 1)):
		return "Tu n'as pas ça dans ton sac."
	var place: String = HABITS[objet]["place"]
	if portes.has(place):
		_sac.call("ajouter", str(portes[place]), 1)    # l'ancien prend la place laissée par le nouveau
	portes[place] = objet
	_habiller()
	return "Tu mets : %s." % _nom(objet).to_lower()


## Retire l'habit d'un emplacement et le range dans le sac (s'il y a de la place). Rend le message.
func retirer(place: String) -> String:
	if not portes.has(place):
		return "Rien à retirer là."
	var objet := str(portes[place])
	if int(_sac.call("ajouter", objet, 1)) < 1:
		return "Ton sac est plein : impossible de ranger %s." % _nom(objet).to_lower()
	portes.erase(place)
	_habiller()
	return "Tu retires : %s." % _nom(objet).to_lower()


## Isolation des habits portés (jeu/chaleur.gd).
func clo() -> float:
	return isolation(portes)


## (1.55.0) Protection des habits portés contre la pluie (jeu/humidite.gd).
func protection_actuelle() -> float:
	return protection(portes)


# Nom affiché d'un objet (jeu/sac.gd).
func _nom(objet: String) -> String:
	return str(SAC.OBJETS[objet]["nom"]) if SAC.OBJETS.has(objet) else objet


# Envoie au personnage dessiné les couleurs des habits visibles (haut, pantalon, chaussures).
func _habiller() -> void:
	var haut := haut_visible(portes)
	var voulus := {"veste": haut, "pantalon": str(portes.get("pantalon", "")), "chaussures": str(portes.get("chaussures", ""))}
	for zone: String in voulus:
		var objet: String = voulus[zone]
		if objet == "":
			_corps.call("retirer", zone)               # on voit la peau
		else:
			var c: Color = CHARTE.HABITS[objet]
			_corps.call("porter", zone, c)
	_corps.call("accessoires", portes)                 # (1.71.0) bonnet, gants, manteau : formes posées sur le squelette


## Valeurs à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return {"portes": portes.duplicate(), "donnes": donnes}


## Valeurs relues à la sauvegarde (habits inconnus ignorés).
func reprendre(d: Dictionary) -> void:
	portes = {}
	var lus: Variant = d.get("portes", {})
	if lus is Dictionary:
		for e: String in (lus as Dictionary):
			var o := str((lus as Dictionary)[e])
			if HABITS.has(o) and str(HABITS[o]["place"]) == e:
				portes[e] = o
	donnes = bool(d.get("donnes", false))
	_habiller()


## Texte de l'état (console).
func texte() -> String:
	var lignes: Array[String] = []
	for e: String in EMPLACEMENTS:
		if portes.has(e):
			lignes.append("%s : %s" % [str(NOMS_EMPLACEMENTS[e]), _nom(str(portes[e]))])
	return "Sur toi — %s ; isolation %s clo ; protection pluie %d %%" % [", ".join(lignes) if not lignes.is_empty() else "rien",
		("%.2f" % clo()).replace(".", ","), roundi(protection(portes) * 100.0)]


# Commande « habits ».
func _cmd_habits(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "porter":
		return porter(m[1]) + " " + texte()
	if m.size() == 2 and m[0] == "retirer":
		return retirer(m[1]) + " " + texte()
	if m.size() == 1 and m[0] == "donner":
		for o: String in HABITS.keys():
			_sac.call("ajouter", o, 1)
		return "Un exemplaire de chaque habit mis dans le sac."
	return texte()
