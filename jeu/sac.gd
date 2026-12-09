# Sac (1.41.0, jalon « survivre une nuit ») : ce que le personnage porte. Pour l'instant, la nourriture
# cueillie (mûres, raisin, pommes, poires, cerises, châtaignes), comptée par objet, avec un nombre de
# places limité. Manger un objet le retire du sac et calme la faim (un peu la soif pour les fruits juteux).
# (1.42.0) Une gourde : remplie au bord d'un lac ou d'une rivière (jeu/boire.gd), bue gorgée par gorgée.
# Gardé dans la sauvegarde (section [sac]). La fenêtre du sac est interface/ecran_sac.gd (touche I).
# Les règles (place, repas) sont des fonctions pures, sans accès au jeu.
extends Node

## Objets connus : nom affiché, faim et soif calmées par objet (part de la jauge).
const OBJETS := {
	"mures": {"nom": "Poignée de mûres", "faim": 0.03, "soif": 0.01},
	"raisin": {"nom": "Grappe de raisin", "faim": 0.05, "soif": 0.03},
	"pomme": {"nom": "Pomme", "faim": 0.08, "soif": 0.02},
	"poire": {"nom": "Poire", "faim": 0.07, "soif": 0.03},
	"cerises": {"nom": "Poignée de cerises", "faim": 0.04, "soif": 0.02},
	"chataignes": {"nom": "Poignée de châtaignes crues", "faim": 0.06, "soif": 0.0},   # meilleures cuites (étape du feu)
}
## Ce que donne une cueillette, par espèce : [objet, nombre].
const RECOLTES := {"ronce": ["mures", 2], "vigne": ["raisin", 2], "pommier": ["pomme", 4],
	"poirier": ["poire", 3], "merisier": ["cerises", 3], "chataignier": ["chataignes", 3]}
## Nombre d'objets que le sac peut contenir (le poids viendra plus tard).
const PLACES := 40
## (1.42.0) Gorgées d'une gourde pleine, et soif calmée par gorgée.
const GOURDE_MAX := 4
const SOIF_GORGEE := 0.12

## Contenu : objet → nombre.
var contenu := {}
## (1.42.0) Gorgées dans la gourde (0 : vide). Le personnage part avec une gourde vide.
var gourde := 0

var _monde: Node                                          # le nœud Monde (avertir, survie)


func _ready() -> void:
	_monde = get_parent()
	_monde.get_node("Interface/Console").ajouter("sac",
		"sac : ce qu'il contient ; sac manger <objet> ; sac boire : une gorgée de la gourde ; sac gourde <0-4> (essai) ; sac donner <objet> <n> (essai) ; sac vider. Objets : " + ", ".join(OBJETS.keys()), _cmd_sac)


## Logique pure : nombre d'objets dans un contenu.
static func total(c: Dictionary) -> int:
	var n := 0
	for o: String in c:
		n += int(c[o])
	return n


## Logique pure : combien on peut encore ajouter sur n voulus.
static func ajout_possible(c: Dictionary, n: int) -> int:
	return clampi(PLACES - total(c), 0, n)


## Ajoute n objets (autant que la place le permet) ; rend le nombre ajouté.
func ajouter(objet: String, n: int) -> int:
	var k := ajout_possible(contenu, n)
	if k > 0:
		contenu[objet] = int(contenu.get(objet, 0)) + k
	return k


## Mange un objet du sac ; rend le message à afficher.
func manger(objet: String) -> String:
	if int(contenu.get(objet, 0)) <= 0 or not OBJETS.has(objet):
		return "Tu n'as pas ça dans ton sac."
	var survie := _monde.get_node_or_null("Survie")
	var o: Dictionary = OBJETS[objet]
	if survie != null and float(survie.valeurs["faim"]) < float(o["faim"]) * 0.5:
		return "Tu n'as plus faim."                        # (rien de perdu)
	contenu[objet] = int(contenu[objet]) - 1
	if int(contenu[objet]) <= 0:
		contenu.erase(objet)
	if survie != null:
		survie.soulager("faim", float(o["faim"]))
		survie.soulager("soif", float(o["soif"]))
	return "Tu manges : %s." % str(o["nom"]).to_lower()


## (1.42.0) Boit une gorgée de la gourde ; rend le message à afficher.
func boire() -> String:
	if gourde <= 0:
		return "Ta gourde est vide : remplis-la au bord d'un lac ou d'une rivière."
	var survie := _monde.get_node_or_null("Survie")
	if survie != null and float(survie.valeurs["soif"]) < SOIF_GORGEE * 0.5:
		return "Tu n'as plus soif."                        # (rien de perdu)
	gourde -= 1
	if survie != null:
		survie.soulager("soif", SOIF_GORGEE)
	return "Tu bois une gorgée (il en reste %d)." % gourde


## Texte du contenu (console, fenêtre).
func texte() -> String:
	var eau := "gourde %d / %d gorgées" % [gourde, GOURDE_MAX]
	if contenu.is_empty():
		return "Sac vide (%d places), %s." % [PLACES, eau]
	var lignes: Array[String] = []
	for o: String in contenu:
		lignes.append("%s × %d" % [str(OBJETS[o]["nom"]) if OBJETS.has(o) else o, int(contenu[o])])
	return "Sac (%d / %d) : %s ; %s" % [total(contenu), PLACES, ", ".join(lignes), eau]


## Contenu à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	var d := contenu.duplicate()
	d["gourde"] = gourde                                  # (1.42.0) gorgées dans la gourde
	return d


## Contenu relu à la sauvegarde (objets inconnus ignorés).
func reprendre(c: Dictionary) -> void:
	contenu = {}
	gourde = clampi(int(c.get("gourde", 0)), 0, GOURDE_MAX)
	for o: String in c:
		if OBJETS.has(o) and int(c[o]) > 0:
			contenu[o] = int(c[o])


# Commande « sac ».
func _cmd_sac(m: PackedStringArray) -> String:
	if m.size() == 2 and m[0] == "manger":
		return manger(m[1])
	if m.size() == 1 and m[0] == "boire":
		return boire()
	if m.size() == 2 and m[0] == "gourde":
		gourde = clampi(m[1].to_int(), 0, GOURDE_MAX)
	if m.size() == 3 and m[0] == "donner" and OBJETS.has(m[1]):
		ajouter(m[1], m[2].to_int())
	elif m.size() == 1 and m[0] == "vider":
		contenu = {}
	return texte()
