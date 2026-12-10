# Maux et soins (1.78.0, demande de Thierry : « si on marche dans un feu de camp, on peut se brûler » et se soigner).
# Trois maux, chacun avec une gravité de 0 (rien) à 1 (terrible) qui ronge la santé commune (jeu/sante.gd) :
# - brûlure : prise en marchant dans un feu (jeu/feux.gd, `contact`) ; guérit seule en ~10 h, vite avec de l'eau fraîche
#   (nager, ou une gorgée de la gourde) et une pommade ;
# - plaie : coup d'une créature (jeu/rodeurs.gd par `sante.blesser`) ; ne guérit pas seule tant qu'elle est ouverte
#   (gravité > 0,3), elle s'infecte (empire) sans bandage ; un pansement la protège et la fait guérir ;
# - rhume : pris quand on reste longtemps transi (jauge froid forte), surtout mouillé ; guérit seul en ~30 h au chaud,
#   empire dans le froid ; les tisanes et sirops l'accélèrent.
# Tant qu'un mal est un peu fort (≥ 25 %), la santé ne remonte pas. Les remèdes (`REMEDES`) sont des objets du sac
# (bandages, pommades, tisanes… : jeu/fabrication.gd, plantes : jeu/herboristerie.gd) ; le bouton « Appliquer »
# ou « Boire » du sac les utilise (`utiliser`). Comme les jauges, tout est figé quand le jeu est fermé.
# Les règles (guérison, infection, rhume, effets) sont des fonctions pures, sans accès au jeu.
extends Node

const SURVIE := preload("res://jeu/survie.gd")            # niveaux des jauges (froid)

## Les maux : nom affiché ; heures pour guérir seul (toute la gravité) ; santé perdue (part de 1) par heure à gravité 1.
const MAUX := {
	"brulure": {"nom": "Brûlure", "guerison": 10.0, "perte": 0.07, "cause": "des suites d'une brûlure"},
	"plaie": {"nom": "Plaie", "guerison": 24.0, "perte": 0.10, "cause": "d'une plaie infectée"},
	"rhume": {"nom": "Rhume", "guerison": 30.0, "perte": 0.02, "cause": "d'une maladie"},
}
## Gravité en dessous de laquelle un mal ne bloque plus le soin naturel de la santé.
const SEUIL_SOIN := 0.25
## Plaie : au-dessus de cette gravité elle reste ouverte (ne guérit pas seule) et s'infecte (+ par heure) sans pansement.
const PLAIE_OUVERTE := 0.3
const INFECTION_PAR_HEURE := 0.03
## Brûlure prise par seconde (temps réel) dans les flammes ; santé perdue par seconde ; avec des braises : fois ce facteur.
const BRULURE_PAR_S := 0.45
const SANTE_PAR_S := 0.05
const FACTEUR_BRAISES := 0.3
## Rhume : heures de froid (jauge ≥ « se fait sentir ») pour l'attraper (comptées double mouillé), gravité à l'attrapage,
## aggravation par heure quand le froid est à bout.
const HEURES_POUR_RHUME := 3.0
const RHUME_DEPART := 0.3
const RHUME_AGGRAVE := 0.05
## Brûlure : gravité ôtée par seconde à la nage (eau fraîche), et par gorgée de gourde versée dessus.
const NAGE_REFROIDIT := 0.04
const GORGEE_REFROIDIT := 0.15

## Remèdes (objets du sac) : « soigne » : mal → gravité ôtée ; « protege » : mal → heures de pansement ; « sante » : santé
## rendue ; « besoin » : jauge → part soulagée (tisane : chaud, un peu d'eau) ; « verbe » du bouton ; « texte » du sac.
const REMEDES := {
	"bandage": {"soigne": {"plaie": 0.15}, "protege": {"plaie": 6.0}, "verbe": "Appliquer", "fait": "Tu bandes la plaie avec",
		"texte": "Un bandage de chiffons : arrête l'infection d'une plaie pendant 6 h et la fait guérir plus vite."},
	"bandage_herbes": {"soigne": {"plaie": 0.35}, "protege": {"plaie": 10.0}, "sante": 0, "besoin": {}, "verbe": "Appliquer", "fait": "Tu bandes la plaie avec",
		"texte": "Plantain sur un linge : panse une plaie (−35 %), l'infection est tenue à l'écart 10 h."},
	"cataplasme": {"soigne": {"plaie": 0.25, "brulure": 0.15}, "protege": {"plaie": 4.0}, "sante": 0, "besoin": {}, "verbe": "Appliquer", "fait": "Tu poses",
		"texte": "Achillée et sphaigne écrasées : calme une plaie (−25 %) ou une brûlure (−15 %)."},
	"onguent": {"soigne": {"plaie": 0.5, "brulure": 0.2}, "protege": {"plaie": 12.0}, "sante": 0, "besoin": {}, "verbe": "Appliquer", "fait": "Tu étales",
		"texte": "Consoude et résine : referme une plaie (−50 %) et la protège 12 h."},
	"onguent_millepertuis": {"soigne": {"plaie": 0.25, "brulure": 0.35}, "protege": {"brulure": 6.0, "plaie": 6.0}, "sante": 0, "besoin": {}, "verbe": "Appliquer", "fait": "Tu étales",
		"texte": "Millepertuis et résine : apaise une brûlure (−35 %) et une plaie (−25 %)."},
	"pommade": {"soigne": {"brulure": 0.6}, "protege": {"brulure": 8.0}, "sante": 0, "besoin": {}, "verbe": "Appliquer", "fait": "Tu étales",
		"texte": "Joubarbe et miel : soigne une brûlure (−60 %) et la protège 8 h."},
	"sirop_thym": {"soigne": {"rhume": 0.5}, "protege": {}, "sante": 0, "besoin": {"faim": 0.02}, "verbe": "Boire", "fait": "Tu avales",
		"texte": "Thym et miel chauffés : soigne un rhume (−50 %)."},
	"tisane_camomille": {"soigne": {"rhume": 0.1}, "protege": {}, "sante": 0, "besoin": {"soif": 0.1, "froid": 0.12, "fatigue": 0.06}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : apaise et repose : fatigue −6 %, rhume −10 % ; soif −10 %, froid −12 %."},
	"tisane_tilleul": {"soigne": {"rhume": 0.3}, "protege": {}, "sante": 0, "besoin": {"soif": 0.1, "froid": 0.12, "fatigue": 0.03}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : contre le rhume (−30 %) ; soif −10 %, froid −12 %."},
	"tisane_sureau": {"soigne": {"rhume": 0.4}, "protege": {}, "sante": 0, "besoin": {"soif": 0.1, "froid": 0.12}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : contre le rhume (−40 %) ; soif −10 %, froid −12 %."},
	"tisane_saule": {"soigne": {"rhume": 0.2, "plaie": 0.1}, "protege": {}, "sante": 0.02, "besoin": {"soif": 0.1, "froid": 0.12}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : contre fièvre et douleur : rhume −20 %, plaie −10 %, un peu de santé ; soif −10 %, froid −12 %."},
	"tisane_eglantier": {"soigne": {"rhume": 0.25}, "protege": {}, "sante": 0.05, "besoin": {"soif": 0.1, "froid": 0.12}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : vitamine C : rhume −25 %, santé +5 % ; soif −10 %, froid −12 %."},
	"tisane_menthe": {"soigne": {"rhume": 0.15}, "protege": {}, "sante": 0, "besoin": {"soif": 0.1, "froid": 0.12, "fatigue": 0.05}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : rafraîchit : fatigue −5 %, rhume −15 % ; soif −10 %, froid −12 %."},
	"tisane_ortie": {"soigne": {}, "protege": {}, "sante": 0.03, "besoin": {"soif": 0.1, "froid": 0.12, "faim": 0.05, "fatigue": 0.05}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : fortifie : faim −5 %, fatigue −5 %, santé +3 % ; soif −10 %, froid −12 %."},
	"tisane_aiguilles": {"soigne": {"rhume": 0.2}, "protege": {}, "sante": 0.03, "besoin": {"soif": 0.1, "froid": 0.12}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : vitamine C : rhume −20 %, santé +3 % ; soif −10 %, froid −12 %."},
	"tisane_reine": {"soigne": {"rhume": 0.25, "plaie": 0.05}, "protege": {}, "sante": 0, "besoin": {"soif": 0.1, "froid": 0.12}, "verbe": "Boire", "fait": "Tu bois",
		"texte": "Tisane chaude : contre fièvre et douleur : rhume −25 % ; soif −10 %, froid −12 %."},
}

## (1.84.0) Recettes des remèdes (fusionnées dans jeu/fabrication.gd, onglet Fabriquer) : « feu » : il faut un feu allumé à portée ;
## « eau » : gorgées de gourde utilisées. Compétence « herboristerie » (donnees/artisanat/competences.json).
const RECETTES := {
	"bandage_herbes": {"duree": 12.0, "nom": "Bandage aux herbes", "faut": {"chiffon": 1, "plantain": 2}, "donne": "bandage_herbes", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10,
		"aide": "un chiffon et du plantain"},
	"cataplasme": {"duree": 10.0, "nom": "Cataplasme", "faut": {"achillee": 2, "mousse": 1}, "donne": "cataplasme", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10,
		"aide": "achillée et sphaigne écrasées"},
	"onguent": {"duree": 20.0, "nom": "Onguent cicatrisant", "faut": {"consoude": 2, "resine": 1}, "donne": "onguent", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10,
		"aide": "consoude et résine de pin"},
	"onguent_millepertuis": {"duree": 20.0, "nom": "Onguent de millepertuis", "faut": {"millepertuis": 2, "resine": 1}, "donne": "onguent_millepertuis", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10,
		"aide": "millepertuis et résine de pin"},
	"pommade": {"duree": 15.0, "nom": "Pommade pour brûlures", "faut": {"joubarbe": 2, "miel": 1}, "donne": "pommade", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10,
		"aide": "joubarbe et miel"},
	"sirop_thym": {"duree": 25.0, "nom": "Sirop de thym", "faut": {"thym": 3, "miel": 1}, "donne": "sirop_thym", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 10, "feu": true,
		"aide": "thym et miel, près d'un feu"},
	"tisane_camomille": {"duree": 15.0, "nom": "Tisane de camomille", "faut": {"camomille": 2}, "donne": "tisane_camomille", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "camomille ×2 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_tilleul": {"duree": 15.0, "nom": "Tisane de tilleul", "faut": {"tilleul": 2}, "donne": "tisane_tilleul", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "tilleul ×2 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_sureau": {"duree": 15.0, "nom": "Tisane de sureau", "faut": {"sureau": 2}, "donne": "tisane_sureau", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "sureau ×2 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_saule": {"duree": 15.0, "nom": "Tisane de saule", "faut": {"ecorce_saule": 1}, "donne": "tisane_saule", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "ecorce saule ×1 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_eglantier": {"duree": 15.0, "nom": "Tisane de églantier", "faut": {"eglantier": 3}, "donne": "tisane_eglantier", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "eglantier ×3 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_menthe": {"duree": 15.0, "nom": "Tisane de menthe", "faut": {"menthe": 2}, "donne": "tisane_menthe", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "menthe ×2 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_ortie": {"duree": 15.0, "nom": "Tisane de ortie", "faut": {"ortie": 3}, "donne": "tisane_ortie", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "ortie ×3 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_aiguilles": {"duree": 15.0, "nom": "Tisane de pin", "faut": {"aiguilles": 3}, "donne": "tisane_aiguilles", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "aiguilles ×3 infusés dans une gorgée de gourde, près d'un feu"},
	"tisane_reine": {"duree": 15.0, "nom": "Tisane de reine-des-prés", "faut": {"reine_des_pres": 2}, "donne": "tisane_reine", "verbe": "Préparer", "competence": "herboristerie", "difficulte": 5, "feu": true, "eau": 1,
		"aide": "reine des pres ×2 infusés dans une gorgée de gourde, près d'un feu"},
}

## (1.84.0) Objets du sac de ces remèdes (fusionnés dans jeu/sac.gd).
const OBJETS := {
	"bandage_herbes": {"nom": "Bandage aux herbes", "faim": 0.0, "soif": 0.0},
	"cataplasme": {"nom": "Cataplasme", "faim": 0.0, "soif": 0.0},
	"onguent": {"nom": "Onguent cicatrisant", "faim": 0.0, "soif": 0.0},
	"onguent_millepertuis": {"nom": "Onguent de millepertuis", "faim": 0.0, "soif": 0.0},
	"pommade": {"nom": "Pommade pour brûlures", "faim": 0.0, "soif": 0.0},
	"sirop_thym": {"nom": "Sirop de thym", "faim": 0.0, "soif": 0.0},
	"tisane_camomille": {"nom": "Tisane de camomille", "faim": 0.0, "soif": 0.0},
	"tisane_tilleul": {"nom": "Tisane de tilleul", "faim": 0.0, "soif": 0.0},
	"tisane_sureau": {"nom": "Tisane de sureau", "faim": 0.0, "soif": 0.0},
	"tisane_saule": {"nom": "Tisane de saule", "faim": 0.0, "soif": 0.0},
	"tisane_eglantier": {"nom": "Tisane de églantier", "faim": 0.0, "soif": 0.0},
	"tisane_menthe": {"nom": "Tisane de menthe", "faim": 0.0, "soif": 0.0},
	"tisane_ortie": {"nom": "Tisane de ortie", "faim": 0.0, "soif": 0.0},
	"tisane_aiguilles": {"nom": "Tisane de pin", "faim": 0.0, "soif": 0.0},
	"tisane_reine": {"nom": "Tisane de reine-des-prés", "faim": 0.0, "soif": 0.0},
}

## Gravité de chaque mal (absent : 0).
var maux := {}
## Heures de pansement ou de pommade qu'il reste, par mal.
var proteges := {}
## Heures de froid accumulées vers le rhume (0 à HEURES_POUR_RHUME).
var exposition := 0.0

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _survie: Node                                         # jauges
var _temps: Node                                          # horloge du jeu
var _prevenu := {}                                        # mal → dernier palier annoncé
var _dernier_cri := -99.0                                 # instant (s) du dernier « tu te brûles »


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_survie = _monde.get_node("Survie")
	_temps = _monde.get_node("Temps")
	_monde.get_node("Interface/Console").ajouter("soins",
		"soins : maux en cours ; soins <brulure|plaie|rhume> <0-100> : régler (essai) ; soins guerir : tout guérir", _cmd_soins)


# ───────────── Logique pure ─────────────

## Logique pure : nouvelle gravité d'un mal après `heures` (sans nouvelle blessure). `protege` : un pansement ou une pommade
## agit ; `dort` : le sommeil aide ; `froid` : niveau de la jauge de froid (0 à 3), qui aggrave le rhume.
static func evoluer(mal: String, gravite: float, heures: float, protege: bool, dort: bool, froid: int) -> float:
	if gravite <= 0.0:
		return 0.0
	var vitesse := 1.0 / float(MAUX[mal]["guerison"])     # gravité guérie par heure
	var g := gravite
	match mal:
		"brulure":
			g -= heures * vitesse * (3.0 if protege else 1.0)
		"plaie":
			if protege:
				g -= heures * vitesse * 2.0               # pansée : guérit deux fois plus vite
			elif g > PLAIE_OUVERTE:
				g += heures * INFECTION_PAR_HEURE         # ouverte et nue : l'infection gagne
			else:
				g -= heures * vitesse * 0.5               # presque refermée : guérit lentement
		"rhume":
			if froid >= 3:
				g += heures * RHUME_AGGRAVE               # transi : il empire
			elif froid >= 2:
				pass                                      # frissonnant : il ne guérit pas
			else:
				g -= heures * vitesse * (1.5 if dort else 1.0)
	return clampf(g, 0.0, 1.0)


## Logique pure : santé perdue par heure pour des maux donnés (mal → gravité).
static func perte_par_heure(m: Dictionary) -> float:
	var p := 0.0
	for mal: String in m:
		p += float(m[mal]) * float(MAUX[mal]["perte"])
	return p


## Logique pure : vrai si un mal est assez fort pour empêcher la santé de remonter.
static func bloque_le_soin(m: Dictionary) -> bool:
	for mal: String in m:
		if float(m[mal]) >= SEUIL_SOIN:
			return true
	return false


## Logique pure : heures de froid ajoutées en `heures` (0 si la jauge est basse ; double si l'on est mouillé).
static func exposition_apres(exposition_avant: float, heures: float, froid: int, mouille: float) -> float:
	if froid >= 2:
		return minf(HEURES_POUR_RHUME, exposition_avant + heures * (1.0 + clampf(mouille, 0.0, 1.0)))
	return maxf(0.0, exposition_avant - heures * 0.5)    # au chaud, la prédisposition retombe


## Logique pure : le mal le plus grave (nom), "" s'il n'y en a pas.
static func pire(m: Dictionary) -> String:
	var meilleur := ""
	var g := 0.0
	for mal: String in m:
		if float(m[mal]) * float(MAUX[mal]["perte"]) > g:
			meilleur = mal
			g = float(m[mal]) * float(MAUX[mal]["perte"])
	return meilleur


## Logique pure : texte d'une gravité (« léger », « sérieux »…).
static func gravite_texte(g: float) -> String:
	if g < 0.2:
		return "léger"
	if g < 0.5:
		return "moyen"
	if g < 0.8:
		return "sérieux"
	return "grave"


# ───────────── Dans le jeu ─────────────

func _process(delta: float) -> void:
	if _joueur.gele or not bool(_survie.get("actif")):
		return
	var temps_reel := delta                               # les brûlures du feu se prennent en temps réel
	var heures := delta * float(_temps.vitesse) * float(_survie.get("vitesse")) / 3600.0
	_flammes(temps_reel)
	if _joueur.nage and float(maux.get("brulure", 0.0)) > 0.0:
		maux["brulure"] = maxf(0.0, float(maux["brulure"]) - NAGE_REFROIDIT * delta)   # l'eau fraîche calme la brûlure
	var froid := SURVIE.niveau(float(_survie.get("valeurs").get("froid", 0.0)))
	var mouille := 0.0
	var humidite := _monde.get_node_or_null("Humidite")
	if humidite != null:
		mouille = float(humidite.get("mouille"))
	exposition = exposition_apres(exposition, heures, froid, mouille)
	if exposition >= HEURES_POUR_RHUME and not maux.has("rhume"):
		maux["rhume"] = RHUME_DEPART
		_monde.avertir("Tu as pris froid : tu t'enrhumes.", 5.0)
	var dort: bool = _joueur.allure == "sommeil"
	for mal: String in maux.keys():
		var protege := float(proteges.get(mal, 0.0)) > 0.0
		maux[mal] = evoluer(mal, float(maux[mal]), heures, protege, dort, froid)
		if protege:
			proteges[mal] = maxf(0.0, float(proteges[mal]) - heures)
		if float(maux[mal]) <= 0.0:
			maux.erase(mal)
			proteges.erase(mal)
			_prevenu.erase(mal)
			_monde.avertir("%s : guéri." % str(MAUX[mal]["nom"]), 3.0)
	_annoncer()


# Dans les flammes (ou sur des braises vives) : brûlure et dégâts, en temps réel.
func _flammes(delta: float) -> void:
	var feux := _monde.get_node_or_null("Feux")
	if feux == null or _joueur.vol:
		return
	var c := float(feux.call("contact", _joueur.global_position))   # 0 : pas dans le feu ; 1 : en pleines flammes
	if c <= 0.0:
		return
	prendre_feu(c, delta)


## Brûle le personnage : `c` (0 à 1) : intensité du contact ; `secondes` passées dans le feu.
func prendre_feu(c: float, secondes: float) -> void:
	maux["brulure"] = clampf(float(maux.get("brulure", 0.0)) + BRULURE_PAR_S * c * secondes, 0.0, 1.0)
	var sante := _monde.get_node_or_null("Sante")
	if sante != null:
		sante.call("blesser", SANTE_PAR_S * c * secondes, "brulure")
	var t := float(Time.get_ticks_msec()) / 1000.0
	if t - _dernier_cri > 2.5:
		_dernier_cri = t
		_monde.avertir("Tu te brûles ! Sors du feu !", 2.0)


## Une blessure ouverte (coup d'une créature) : la plaie s'aggrave de `montant` (part de 1).
func ouvrir_plaie(montant: float) -> void:
	maux["plaie"] = clampf(float(maux.get("plaie", 0.0)) + montant, 0.0, 1.0)


## Santé perdue par heure à cause des maux (jeu/sante.gd), et vrai s'ils empêchent le soin naturel.
func perte() -> float:
	return perte_par_heure(maux)


func bloque() -> bool:
	return bloque_le_soin(maux)


## Cause de la mort due aux maux ("" si aucun mal ne ronge) : clé pour jeu/sante.gd (CAUSES).
func cause() -> String:
	return pire(maux)


## Après la mort : on repart sans mal.
func apres_mort() -> void:
	maux.clear()
	proteges.clear()
	_prevenu.clear()
	exposition = 0.0


# Annonce quand un mal passe un palier de gravité vers le haut.
func _annoncer() -> void:
	for mal: String in maux:
		var palier := 0
		var g := float(maux[mal])
		for s: float in [0.2, 0.5, 0.8]:
			if g >= s:
				palier += 1
		if palier > int(_prevenu.get(mal, 0)):
			_monde.avertir("%s %s." % [str(MAUX[mal]["nom"]), gravite_texte(g)], 3.5)
		_prevenu[mal] = palier


## Vrai si le sac contient de quoi soigner et qu'il y a un mal : pour griser les boutons.
func a_des_maux() -> bool:
	return not maux.is_empty()


## Utilise un remède du sac ; rend le message à afficher.
func utiliser(objet: String) -> String:
	if not REMEDES.has(objet):
		return "Ça ne soigne rien."
	var r: Dictionary = REMEDES[objet]
	var sac := _monde.get_node("Sac")
	if int(sac.contenu.get(objet, 0)) <= 0:
		return "Tu n'as pas ça dans ton sac."
	var soigne: Dictionary = r.get("soigne", {})
	var besoin: Dictionary = r.get("besoin", {})
	var sante_rendue := float(r.get("sante", 0.0))
	var utile := sante_rendue > 0.0 and float(_monde.get_node("Sante").sante) < 1.0
	for mal: String in soigne:
		if maux.has(mal):
			utile = true
	for b: String in besoin:
		if float(_survie.get("valeurs").get(b, 0.0)) > 0.1:
			utile = true
	if not utile:
		return "Tu n'en as pas besoin pour l'instant."     # (rien de perdu)
	sac.retirer(objet, 1)
	for mal: String in soigne:
		if maux.has(mal):
			maux[mal] = maxf(0.0, float(maux[mal]) - float(soigne[mal]))
			if float(maux[mal]) <= 0.0:
				maux.erase(mal)
				proteges.erase(mal)
				_prevenu.erase(mal)
	var protege: Dictionary = r.get("protege", {})
	for mal: String in protege:
		if maux.has(mal):
			proteges[mal] = maxf(float(proteges.get(mal, 0.0)), float(protege[mal]))
	if sante_rendue > 0.0:
		_monde.get_node("Sante").call("soigner", sante_rendue)
	for b: String in besoin:
		_survie.call("soulager", b, float(besoin[b]))
	return "%s : %s." % [str(r.get("fait", "Tu utilises")), str(sac.OBJETS[objet]["nom"]).to_lower()]


## Verse une gorgée de la gourde sur la brûlure (eau fraîche) ; rend le message.
func rafraichir() -> String:
	if float(maux.get("brulure", 0.0)) <= 0.0:
		return "Tu n'as pas de brûlure."
	var sac := _monde.get_node("Sac")
	if int(sac.gourde) <= 0:
		return "Ta gourde est vide : de l'eau fraîche calmerait la brûlure."
	sac.gourde = int(sac.gourde) - 1
	maux["brulure"] = maxf(0.0, float(maux["brulure"]) - GORGEE_REFROIDIT)
	if float(maux["brulure"]) <= 0.0:
		maux.erase("brulure")
	return "Tu verses de l'eau fraîche sur la brûlure."


## Texte des maux en cours (fenêtre du sac, console).
func texte() -> String:
	if maux.is_empty():
		return "Aucun mal."
	var morceaux: Array[String] = []
	for mal: String in maux:
		var protege := float(proteges.get(mal, 0.0))
		morceaux.append("%s %s%s" % [str(MAUX[mal]["nom"]).to_lower(), gravite_texte(float(maux[mal])),
			(" (soigné, encore %d h)" % ceili(protege)) if protege > 0.0 else ""])
	return ", ".join(morceaux)


## À sauvegarder (persistance/sauvegarde.gd).
func pour_sauvegarde() -> Dictionary:
	return {"maux": maux.duplicate(), "proteges": proteges.duplicate(), "exposition": exposition}


## Relu à la sauvegarde (maux inconnus ignorés).
func reprendre(d: Dictionary) -> void:
	maux = {}
	proteges = {}
	_prevenu = {}
	var m: Variant = d.get("maux", {})
	if m is Dictionary:
		for mal: String in (m as Dictionary):
			if MAUX.has(mal) and float((m as Dictionary)[mal]) > 0.0:
				maux[mal] = clampf(float((m as Dictionary)[mal]), 0.0, 1.0)
	var p: Variant = d.get("proteges", {})
	if p is Dictionary:
		for mal: String in (p as Dictionary):
			if MAUX.has(mal):
				proteges[mal] = maxf(0.0, float((p as Dictionary)[mal]))
	exposition = clampf(float(d.get("exposition", 0.0)), 0.0, HEURES_POUR_RHUME)
	for mal: String in maux:
		var palier := 0
		for s: float in [0.2, 0.5, 0.8]:
			if float(maux[mal]) >= s:
				palier += 1
		_prevenu[mal] = palier                            # pas de message redonné au lancement


# Commande « soins ».
func _cmd_soins(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "guerir":
		apres_mort()
	elif m.size() == 2 and MAUX.has(m[0]) and m[1].is_valid_float():
		var g := clampf(m[1].replace(",", ".").to_float() / 100.0, 0.0, 1.0)
		if g > 0.0:
			maux[m[0]] = g
		else:
			maux.erase(m[0])
	return "%s (santé −%.1f %%/h, froid cumulé %.1f / %d h)" % [texte(), perte() * 100.0, exposition, int(HEURES_POUR_RHUME)]
