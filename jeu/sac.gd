# Sac (1.41.0, jalon « survivre une nuit ») : ce que le personnage porte. Pour l'instant, la nourriture
# cueillie (mûres, raisin, pommes, poires, cerises, châtaignes), comptée par objet, avec un nombre de
# places limité. Manger un objet le retire du sac et calme la faim (un peu la soif pour les fruits juteux).
# (1.42.0) Une gourde : remplie au bord d'un lac ou d'une rivière (jeu/boire.gd), bue gorgée par gorgée.
# Gardé dans la sauvegarde (section [sac]). La fenêtre du sac est interface/ecran_sac.gd (touche I).
# Les règles (place, repas) sont des fonctions pures, sans accès au jeu.
extends Node

const SOINS := preload("res://jeu/soins.gd")                # (1.84.0) remèdes : objets du sac
const ARTISANAT := preload("res://noyau/artisanat.gd")      # (1.72.0) objets de l'artisanat (données JSON)

## Objets connus : nom affiché, faim et soif calmées par objet (part de la jauge) ; « cuit » : ce qu'il
## devient au feu (1.43.0) ; faim 0 : ne se mange pas (branches).
static var OBJETS := {
	"mures": {"nom": "Poignée de mûres", "faim": 0.03, "soif": 0.01},
	"raisin": {"nom": "Grappe de raisin", "faim": 0.05, "soif": 0.03},
	"pomme": {"nom": "Pomme", "faim": 0.08, "soif": 0.02, "cuit": "pomme_cuite"},
	"poire": {"nom": "Poire", "faim": 0.07, "soif": 0.03},
	"cerises": {"nom": "Poignée de cerises", "faim": 0.04, "soif": 0.02},
	"chataignes": {"nom": "Poignée de châtaignes crues", "faim": 0.06, "soif": 0.0, "cuit": "chataignes_grillees"},   # meilleures grillées
	"pomme_cuite": {"nom": "Pomme cuite", "faim": 0.10, "soif": 0.01},          # (1.43.0) cuisson au feu
	"chataignes_grillees": {"nom": "Poignée de châtaignes grillées", "faim": 0.12, "soif": 0.0},
	"branche": {"nom": "Branche de bois mort", "faim": 0.0, "soif": 0.0},      # (1.43.0) pour le feu
	# (1.54.0) Habits (isolation et emplacement dans jeu/vetements.gd) : ne se mangent pas, se portent.
	"veste_toile": {"nom": "Veste de toile", "faim": 0.0, "soif": 0.0},
	"pantalon_toile": {"nom": "Pantalon de toile", "faim": 0.0, "soif": 0.0},
	"chaussures_marche": {"nom": "Chaussures de marche", "faim": 0.0, "soif": 0.0},
	"pull_laine": {"nom": "Pull de laine", "faim": 0.0, "soif": 0.0},
	"cire": {"nom": "Ciré", "faim": 0.0, "soif": 0.0},
	"bonnet": {"nom": "Bonnet de laine", "faim": 0.0, "soif": 0.0},
	"gants": {"nom": "Gants", "faim": 0.0, "soif": 0.0},
	# (1.56.0) Trouvés en fouillant les bâtiments (jeu/fouilles.gd).
	"conserve": {"nom": "Boîte de conserve", "faim": 0.16, "soif": 0.02},
	"biscuits": {"nom": "Paquet de biscuits secs", "faim": 0.10, "soif": 0.0},
	"pain_dur": {"nom": "Miche de pain dur", "faim": 0.12, "soif": 0.0},
	"miel": {"nom": "Pot de miel", "faim": 0.10, "soif": 0.0},
	"fruits_secs": {"nom": "Sachet de fruits secs", "faim": 0.07, "soif": 0.0},
	"bouteille_eau": {"nom": "Bouteille d'eau", "faim": 0.0, "soif": 0.30},   # se boit (soif seule)
	"chiffon": {"nom": "Chiffon", "faim": 0.0, "soif": 0.0},                 # pour la corde et la torche (fabrication)
	"manteau_laine": {"nom": "Manteau de laine", "faim": 0.0, "soif": 0.0},
	"cape_laine": {"nom": "Cape de laine", "faim": 0.0, "soif": 0.0},
	# (1.57.0) Fabriqués depuis le sac (jeu/fabrication.gd).
	"baton": {"nom": "Bâton de marche", "faim": 0.0, "soif": 0.0},
	"cordage": {"nom": "Corde tressée", "faim": 0.0, "soif": 0.0},
	"torche": {"nom": "Torche", "faim": 0.0, "soif": 0.0},
	"torche_entamee": {"nom": "Torche entamée", "faim": 0.0, "soif": 0.0},          # (1.71.0) éteinte avant d'être consumée
	"eclat_verre": {"nom": "Éclat de verre", "faim": 0.0, "soif": 0.0},            # (1.79.0) trouvé dans les maisons : sert au miroir de poche
	"miroir_poche": {"nom": "Miroir de poche", "faim": 0.0, "soif": 0.0},          # (1.79.0) « Se regarder » : change de visage (jeu/miroirs.gd)
	# (1.75.0) Métal et recyclage (jeu/fabrication.gd : RECYCLAGE).
	"ferraille": {"nom": "Pièces de métal", "faim": 0.0, "soif": 0.0},            # trouvées en fouillant, à recycler
	"metal_brut": {"nom": "Métal brut", "faim": 0.0, "soif": 0.0},               # matière première
	"clous": {"nom": "Poignée de clous", "faim": 0.0, "soif": 0.0},
	"couteau": {"nom": "Couteau", "faim": 0.0, "soif": 0.0},
	# (1.82.0) Plantes médicinales récoltées en fouillant les herbes (jeu/herboristerie.gd, noyau/herbes_medicinales.gd).
	"plantain": {"nom": "Plantain lancéolé", "faim": 0.0, "soif": 0.0},
	"achillee": {"nom": "Achillée millefeuille", "faim": 0.0, "soif": 0.0},
	"consoude": {"nom": "Consoude", "faim": 0.0, "soif": 0.0},
	"millepertuis": {"nom": "Millepertuis", "faim": 0.0, "soif": 0.0},
	"joubarbe": {"nom": "Joubarbe des toits", "faim": 0.0, "soif": 0.0},
	"camomille": {"nom": "Camomille sauvage", "faim": 0.0, "soif": 0.0},
	"tilleul": {"nom": "Fleurs de tilleul", "faim": 0.0, "soif": 0.0},
	"sureau": {"nom": "Sureau noir", "faim": 0.0, "soif": 0.0},
	"thym": {"nom": "Thym sauvage", "faim": 0.0, "soif": 0.0},
	"ortie": {"nom": "Ortie", "faim": 0.0, "soif": 0.0},
	"menthe": {"nom": "Menthe aquatique", "faim": 0.0, "soif": 0.0},
	"reine_des_pres": {"nom": "Reine-des-prés", "faim": 0.0, "soif": 0.0},
	"ecorce_saule": {"nom": "Écorce de saule", "faim": 0.0, "soif": 0.0},
	"mousse": {"nom": "Sphaigne", "faim": 0.0, "soif": 0.0},
	"eglantier": {"nom": "Fruits d'églantier", "faim": 0.0, "soif": 0.0},
	"resine": {"nom": "Résine de pin", "faim": 0.0, "soif": 0.0},
	"aiguilles": {"nom": "Aiguilles de pin", "faim": 0.0, "soif": 0.0},
	"bandage": {"nom": "Bandage de fortune", "faim": 0.0, "soif": 0.0},            # (1.78.0) soigne une plaie (jeu/soins.gd)
	"sac_couchage": {"nom": "Sac de couchage", "faim": 0.0, "soif": 0.0},         # (1.66.0) se pose au sol (jeu/couchages.gd)
}
## Ce que donne une cueillette, par espèce : [objet, nombre].
const RECOLTES := {"ronce": ["mures", 2], "vigne": ["raisin", 2], "pommier": ["pomme", 4],
	"poirier": ["poire", 3], "merisier": ["cerises", 3], "chataignier": ["chataignes", 3],
	"bois_mort": ["branche", 3]}                          # (1.43.0)
## Nombre d'objets que le sac peut contenir (le poids viendra plus tard).
const PLACES := 40
## (1.42.0) Gorgées d'une gourde pleine, et soif calmée par gorgée.
const GOURDE_MAX := 4
const SOIF_GORGEE := 0.12

## Contenu : objet → nombre.
var contenu := {}
## (1.42.0) Gorgées dans la gourde (0 : vide). Le personnage part avec une gourde vide.
var gourde := 0
## (1.88.0) Vrai si l'eau de la gourde a bouilli (jeu/fabrication.gd, `faire_bouillir`) : sans risque pour le ventre.
var gourde_propre := false

var _monde: Node                                          # le nœud Monde (avertir, survie)


func _ready() -> void:
	_monde = get_parent()
	ARTISANAT.charger()                                   # (1.72.0) les objets de donnees/artisanat/objets.json rejoignent la liste
	OBJETS.merge(ARTISANAT.objets, false)
	OBJETS.merge(SOINS.OBJETS, false)                     # (1.84.0) remèdes (jeu/soins.gd)
	_monde.get_node("Interface/Console").ajouter("sac",
		"sac : ce qu'il contient ; sac manger <objet> ; sac boire : une gorgée de la gourde ; sac gourde <0-4> (essai) ; sac donner <objet> <n> (essai) ; sac vider. Objets : " + ", ".join(OBJETS.keys()), _cmd_sac)


## Logique pure : nombre d'objets dans un contenu.
static func total(c: Dictionary) -> int:
	var n := 0
	for o: String in c:
		n += int(c[o]) * taille(o)                        # (1.72.0) un rondin prend 3 places
	return n


## (1.72.0) Logique pure : places que prend un exemplaire de l'objet (1 par défaut ; « taille » dans sa définition).
static func taille(objet: String) -> int:
	return maxi(1, int((OBJETS[objet] as Dictionary).get("taille", 1))) if OBJETS.has(objet) else 1


## Logique pure : combien on peut encore ajouter sur n voulus (de cet objet : 1 place chacun si on ne le dit pas).
static func ajout_possible(c: Dictionary, n: int, objet: String = "") -> int:
	return clampi((PLACES - total(c)) / taille(objet), 0, n)


## Ajoute n objets (autant que la place le permet) ; rend le nombre ajouté.
func ajouter(objet: String, n: int) -> int:
	var k := ajout_possible(contenu, n, objet)
	if k > 0:
		contenu[objet] = int(contenu.get(objet, 0)) + k
	return k


## Logique pure : vrai si l'objet se mange.
static func mangeable(objet: String) -> bool:
	return OBJETS.has(objet) and float(OBJETS[objet]["faim"]) > 0.0


## (1.56.0) Logique pure : vrai si l'objet se boit (il calme la soif sans nourrir : bouteille d'eau).
static func buvable(objet: String) -> bool:
	return OBJETS.has(objet) and float(OBJETS[objet]["faim"]) <= 0.0 and float(OBJETS[objet]["soif"]) > 0.0


## (1.43.0) Retire n objets (s'il y en a assez) ; vrai si c'est fait.
func retirer(objet: String, n: int) -> bool:
	if int(contenu.get(objet, 0)) < n:
		return false
	contenu[objet] = int(contenu[objet]) - n
	if int(contenu[objet]) <= 0:
		contenu.erase(objet)
	return true


## (1.43.0) Cuit un objet cru (il prend sa forme cuite, même place) ; rend le message à afficher.
func cuire(objet: String) -> String:
	if not OBJETS.has(objet) or not OBJETS[objet].has("cuit") or not retirer(objet, 1):
		return "Rien à cuire."
	var cuit: String = OBJETS[objet]["cuit"]
	contenu[cuit] = int(contenu.get(cuit, 0)) + 1
	_monde.get_node("Objectifs").marquer("cuire")                      # (1.47.0) objectif atteint
	return "Tu fais cuire : %s." % str(OBJETS[cuit]["nom"]).to_lower()


## Mange un objet du sac ; rend le message à afficher.
func manger(objet: String) -> String:
	if int(contenu.get(objet, 0)) <= 0 or not OBJETS.has(objet):
		return "Tu n'as pas ça dans ton sac."
	var boisson := buvable(objet)                         # (1.56.0) bouteille d'eau : se boit
	if not mangeable(objet) and not boisson:
		return "Ça ne se mange pas."
	var survie := _monde.get_node_or_null("Survie")
	var o: Dictionary = OBJETS[objet]
	if survie != null and not boisson and float(survie.valeurs["faim"]) < float(o["faim"]) * 0.5:
		return "Tu n'as plus faim."                        # (rien de perdu)
	if survie != null and boisson and float(survie.valeurs["soif"]) < float(o["soif"]) * 0.3:
		return "Tu n'as plus soif."                        # (1.56.0) bouteille gardée
	contenu[objet] = int(contenu[objet]) - 1
	if int(contenu[objet]) <= 0:
		contenu.erase(objet)
	if survie != null:
		survie.soulager("faim", float(o["faim"]))
		survie.soulager("soif", float(o["soif"]))
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : manger ou boire
	if sons != null:
		sons.call("jouer", "boire" if boisson else "manger")
	if boisson:
		_monde.get_node("Objectifs").marquer("boire")                  # (1.56.0) boire une bouteille compte aussi
		return "Tu bois : %s." % str(o["nom"]).to_lower()
	_monde.get_node("Objectifs").marquer("manger")                     # (1.47.0) objectif atteint
	return "Tu manges : %s." % str(o["nom"]).to_lower()


## (1.42.0) Boit une gorgée de la gourde ; rend le message à afficher.
func boire() -> String:
	if gourde <= 0:
		return "Ta gourde est vide : remplis-la au bord d'un lac ou d'une rivière."
	var survie := _monde.get_node_or_null("Survie")
	if survie != null and float(survie.valeurs["soif"]) < SOIF_GORGEE * 0.5:
		return "Tu n'as plus soif."                        # (rien de perdu)
	gourde -= 1
	if gourde <= 0:
		gourde_propre = false                              # (1.88.0) gourde vide : plus rien de bouilli
	if not gourde_propre:
		var soins := _monde.get_node_or_null("Soins")       # (1.88.0) eau non traitée : risque de mal de ventre
		if soins != null:
			soins.call("eau_suspecte")
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : une gorgée
	if sons != null:
		sons.call("jouer", "boire")
	if survie != null:
		survie.soulager("soif", SOIF_GORGEE)
	_monde.get_node("Objectifs").marquer("boire")                      # (1.47.0) objectif atteint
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
	d["gourde_propre"] = 1 if gourde_propre else 0        # (1.88.0) eau bouillie
	return d


## Contenu relu à la sauvegarde (objets inconnus ignorés).
func reprendre(c: Dictionary) -> void:
	contenu = {}
	gourde = clampi(int(c.get("gourde", 0)), 0, GOURDE_MAX)
	gourde_propre = int(c.get("gourde_propre", 0)) == 1 and gourde > 0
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
