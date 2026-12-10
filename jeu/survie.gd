# Besoins du corps (jalon « survivre une nuit ») : faim, soif et fatigue, de 0 (aucun besoin)
# à 1 (à bout). Ils montent avec le temps du jeu tant qu'on joue, plus vite quand on court,
# sprinte ou nage, moins vite à l'arrêt. Au-delà de certains seuils, le corps se fait sentir :
# plus de sprint, puis plus de course (on ne peut que marcher). Un message prévient à chaque seuil.
# Le temps compté est celui du jeu pendant qu'on joue (temps réel × vitesse de test) : un saut
# d'heure par la console (« temps +2 ») ne compte pas, et rien ne bouge quand le jeu est fermé.
# La commande « survie » permet de régler une jauge. (1.53.0) Le froid est une 4e jauge : son rythme
# (qui peut être négatif quand on se réchauffe) est calculé par jeu/chaleur.gd d'après le ressenti.
# Les règles (rythmes, seuils, effets) sont des fonctions pures, sans accès au jeu, pour être essayées.
extends Node

## Ordre des besoins (affichage, sauvegarde, commandes).
const BESOINS: Array[String] = ["faim", "soif", "fatigue", "froid"]
## Noms affichés.
const NOMS := {"faim": "Faim", "soif": "Soif", "fatigue": "Fatigue", "froid": "Froid"}
## Heures de jeu pour passer de 0 à 1 en marchant (arrêté : plus lent, en courant : plus vite).
## Choisi pour qu'une soirée de jeu se fasse sentir : soif en 6 h, faim en 12 h, fatigue en 16 h éveillé.
const HEURES := {"faim": 12.0, "soif": 6.0, "fatigue": 16.0}
## Effort selon l'allure du joueur (joueur.allure) : multiplie la montée des trois besoins.
const EFFORTS := {"sommeil": 0.15, "": 0.6, "marche": 1.0, "discrétion": 1.1, "course": 1.3, "sprint": 2.5, "nage": 2.0, "vol": 0.0}
## (1.57.0) Fatigue de la marche avec un bâton de marche dans le sac (×).
const BATON := 0.85
## (1.45.0) Heures de sommeil pour passer de la fatigue 1 (à bout) à 0.
const HEURES_SOMMEIL := 8.0
## Seuils des niveaux : 0 = rien, 1 = se fait sentir, 2 = fort (plus de sprint), 3 = à bout (marche seule).
const SEUILS: Array[float] = [0.5, 0.75, 0.9]
## Messages quand un besoin passe un seuil (niveaux 1, 2 et 3).
const MESSAGES := {
	"faim": ["Tu as faim.", "Tu as très faim : la fatigue vient plus vite.", "Tu es affamé : tu ne peux plus que marcher."],
	"soif": ["Tu as soif.", "Tu as très soif : plus de sprint.", "Tu meurs de soif : tu ne peux plus que marcher."],
	"fatigue": ["Tu es fatigué.", "Tu es très fatigué : plus de sprint.", "Tu es épuisé : tu ne peux plus que marcher."],
	"froid": ["Tu as froid.", "Tu grelottes : plus de sprint, la faim et la fatigue viennent plus vite.", "Tu es transi : tu ne peux plus que marcher."],
}

## Faim, soif, fatigue et froid, de 0 à 1.
var valeurs := {"faim": 0.0, "soif": 0.0, "fatigue": 0.0, "froid": 0.0}
## (1.53.0) Rythme du froid (part de la jauge par heure de jeu, négatif quand on se réchauffe), réglé par jeu/chaleur.gd.
var rythme_froid := 0.0
## (1.53.0) Multiplie la soif quand il fait chaud (1 = normal), réglé par jeu/chaleur.gd.
var soif_chaleur := 1.0
## Multiplie tous les rythmes (commande « survie vitesse » ; 1 = normal).
var vitesse := 1.0
## Faux = jauges figées (commande « survie non »).
var actif := true

var _monde: Node                                       # le nœud Monde (avertir, nœuds voisins)
var _joueur: CharacterBody3D                           # le personnage (allure, effets)
var _temps: Node                                       # horloge du jeu (vitesse de test)
var _niveaux := {"faim": 0, "soif": 0, "fatigue": 0, "froid": 0}   # dernier niveau atteint, pour les messages


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_temps = _monde.get_node("Temps")
	_monde.get_node("Interface/Console").ajouter("survie",
		"survie : faim, soif, fatigue, froid ; survie manger / boire / dormir / rechauffer : remettre une jauge à zéro ; survie faim|soif|fatigue|froid <0-100> : régler ; survie vitesse <n> : rythme ×n ; survie non / oui : figer / reprendre", _cmd_survie)


func _process(delta: float) -> void:
	if _joueur.gele:
		return                                         # rien ne bouge pendant le chargement
	if actif:
		var heures := delta * float(_temps.vitesse) / 3600.0   # heures de jeu écoulées pendant cette image
		var sac := get_parent().get_node_or_null("Sac")
		var baton := sac != null and int(sac.contenu.get("baton", 0)) > 0   # (1.57.0) bâton de marche dans le sac
		valeurs = monter(valeurs, heures * vitesse, str(_joueur.allure), rythme_froid, soif_chaleur, BATON if baton else 1.0)
	_appliquer_effets()


## Logique pure : nouvelles valeurs après « heures » de jeu à l'allure donnée.
## La faim ou la soif fortes (niveau 2 ou plus) font venir la fatigue une fois et demie plus vite.
## (1.53.0) « froid » : rythme de la jauge du froid (part par heure, négatif = on se réchauffe) ;
## « soif_x » multiplie la soif (chaleur). Grelotter (froid fort) fait venir faim et fatigue 1,5 fois plus vite.
## (1.57.0) « fatigue_x » multiplie la fatigue en marchant ou en courant (bâton de marche).
static func monter(v: Dictionary, heures: float, allure: String, froid := 0.0, soif_x := 1.0, fatigue_x := 1.0) -> Dictionary:
	var effort: float = EFFORTS.get(allure, 1.0)
	var grelotte := niveau(float(v.get("froid", 0.0))) >= 2   # le corps brûle ses réserves pour se chauffer
	var neuf := {}
	for b: String in BESOINS:
		if b == "froid":
			neuf[b] = clampf(float(v.get(b, 0.0)) + froid * heures, 0.0, 1.0)   # rythme donné par jeu/chaleur.gd
			continue
		var rythme := effort / float(HEURES[b])          # part de la jauge par heure
		if b == "soif":
			rythme *= soif_x                             # la chaleur assoiffe
		elif grelotte and (b == "faim" or b == "fatigue"):
			rythme *= 1.5                                # grelotter affame et épuise
		if b == "fatigue" and allure == "sommeil":
			rythme = -1.0 / HEURES_SOMMEIL               # (1.45.0) on dort : la fatigue s'en va
		elif b == "fatigue" and (niveau(float(v["faim"])) >= 2 or niveau(float(v["soif"])) >= 2):
			rythme *= 1.5                                # le ventre vide et la gorge sèche épuisent
		if b == "fatigue" and (allure == "marche" or allure == "course" or allure == "discrétion"):
			rythme *= fatigue_x                          # (1.57.0) le bâton soulage la marche
		neuf[b] = clampf(float(v.get(b, 0.0)) + rythme * heures, 0.0, 1.0)
	return neuf


## Logique pure : niveau d'un besoin (0 rien, 1 se fait sentir, 2 fort, 3 à bout).
static func niveau(x: float) -> int:
	var n := 0
	for s: float in SEUILS:
		if x >= s:
			n += 1
	return n


## Logique pure : ce que le corps permet encore. [peut sprinter, peut courir].
## Plus de sprint dès qu'un besoin est fort (la faim seulement à bout) ; plus de course quand un besoin est à bout.
static func permis(v: Dictionary) -> Array[bool]:
	var faim := niveau(float(v["faim"]))
	var soif := niveau(float(v["soif"]))
	var fatigue := niveau(float(v["fatigue"]))
	var froid := niveau(float(v.get("froid", 0.0)))      # (1.53.0) grelotter : plus de sprint ; transi : marche seule
	var sprint := soif < 2 and fatigue < 2 and faim < 3 and froid < 2
	var course := soif < 3 and fatigue < 3 and faim < 3 and froid < 3
	return [sprint, course]


# Règle l'allure permise au joueur et prévient quand un besoin passe un seuil (vers le haut).
func _appliquer_effets() -> void:
	var p := permis(valeurs)
	_joueur.peut_sprinter = p[0]
	_joueur.peut_courir = p[1]
	for b: String in BESOINS:
		var n := niveau(float(valeurs[b]))
		if n > int(_niveaux[b]):
			var messages: Array = MESSAGES[b]
			_monde.avertir(str(messages[n - 1]), 4.0)   # un seul message à la fois, au centre de l'écran
		_niveaux[b] = n


## (1.41.0) Baisse un besoin (manger, boire…) de « part » (0 à 1) ; son message pourra revenir.
func soulager(besoin: String, part: float) -> void:
	valeurs[besoin] = clampf(float(valeurs[besoin]) - part, 0.0, 1.0)
	_niveaux[besoin] = mini(int(_niveaux[besoin]), niveau(float(valeurs[besoin])))


## Valeurs à sauvegarder (persistance/sauvegarde.gd).
func pour_sauvegarde() -> Dictionary:
	return valeurs.duplicate()


## Valeurs relues à la sauvegarde ; les niveaux déjà atteints ne redonnent pas de message.
func reprendre(v: Dictionary) -> void:
	for b: String in BESOINS:
		valeurs[b] = clampf(float(v.get(b, 0.0)), 0.0, 1.0)
		_niveaux[b] = niveau(float(valeurs[b]))


## Texte de l'état, pour la console.
func texte() -> String:
	var morceaux: Array[String] = []
	for b: String in BESOINS:
		morceaux.append("%s %d %%" % [NOMS[b], roundi(float(valeurs[b]) * 100.0)])
	var p := permis(valeurs)
	var allure := "tout permis" if p[0] else ("pas de sprint" if p[1] else "marche seule")
	return "%s ; %s ; rythme ×%s%s" % [", ".join(morceaux), allure, str(vitesse), "" if actif else " (figé)"]


# Commande « survie ».
func _cmd_survie(m: PackedStringArray) -> String:
	if m.size() == 1:
		match m[0]:
			"manger": valeurs["faim"] = 0.0
			"boire": valeurs["soif"] = 0.0
			"dormir": valeurs["fatigue"] = 0.0
			"rechauffer": valeurs["froid"] = 0.0
			"non": actif = false
			"oui": actif = true
	elif m.size() == 2 and m[0] in BESOINS:
		valeurs[m[0]] = clampf(m[1].replace(",", ".").to_float() / 100.0, 0.0, 1.0)
	elif m.size() == 2 and m[0] == "vitesse":
		vitesse = maxf(0.0, m[1].replace(",", ".").to_float())
	for b: String in BESOINS:
		_niveaux[b] = mini(int(_niveaux[b]), niveau(float(valeurs[b])))   # une jauge baissée pourra redonner son message
	return texte()
