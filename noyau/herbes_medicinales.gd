# Plantes médicinales (1.82.0, demande de Thierry : « récolter des herbes en fouillant les herbes et buissons comme dans
# Wurm »). Logique pure, sans affichage : quelles plantes de l'Europe tempérée (et un peu d'ailleurs) se trouvent où et
# quand. Une plante a une ou plusieurs FENÊTRES de saison (jours de l'année, hémisphère nord : le jeu passe le jour du
# lieu, noyau/fruits.gd `jour_du_lieu`), des HABITATS avec un poids (plus il est fort, plus on la trouve là), et les
# groupes de climat de Köppen où elle pousse (A tropical, B sec, C tempéré, D continental, E polaire).
# Habitats : prairie, champ, foret, lande, humide, rive (au bord d'une eau douce), roche, verger, ville (friches, murs,
# gravats), chemin. Les objets du sac portent le même nom que la plante (jeu/sac.gd).
# Données extensibles : ajouter une plante = une entrée de PLANTES (+ son objet dans le sac, son icône).
extends RefCounted

const SOL_REEL := preload("res://noyau/sol_reel.gd")      # numéros des classes du sol

## Les plantes. « texte » : à quoi elle sert (montré dans le sac).
const PLANTES := {
	"plantain": {"nom": "Plantain lancéolé", "fenetres": [[85, 305]], "climats": "BCD",
		"habitats": {"prairie": 3.0, "champ": 2.0, "chemin": 3.0, "verger": 2.0, "lande": 1.0, "ville": 1.0},
		"texte": "Feuilles cicatrisantes, qui calment piqûres et plaies : bandages et cataplasmes."},
	"achillee": {"nom": "Achillée millefeuille", "fenetres": [[150, 275]], "climats": "BCD",
		"habitats": {"prairie": 3.0, "lande": 2.0, "chemin": 2.0, "champ": 1.0, "verger": 1.0},
		"texte": "Arrête les petits saignements : bandages et cataplasmes."},
	"consoude": {"nom": "Consoude", "fenetres": [[120, 275]], "climats": "BCD",
		"habitats": {"humide": 3.0, "rive": 3.0, "prairie": 1.0, "foret": 0.5},
		"texte": "Fait cicatriser les plaies : base d'onguent cicatrisant."},
	"millepertuis": {"nom": "Millepertuis", "fenetres": [[165, 260]], "climats": "BCD",
		"habitats": {"lande": 3.0, "chemin": 2.0, "prairie": 1.0, "foret": 1.0},
		"texte": "Fleurs jaunes qui apaisent brûlures et plaies : onguent."},
	"joubarbe": {"nom": "Joubarbe des toits", "fenetres": [[0, 366]], "climats": "BCD",
		"habitats": {"roche": 3.0, "ville": 2.0, "lande": 1.0},
		"texte": "Sa pulpe fraîche calme les brûlures : pommade."},
	"camomille": {"nom": "Camomille sauvage", "fenetres": [[125, 260]], "climats": "BCD",
		"habitats": {"champ": 3.0, "chemin": 2.0, "prairie": 1.0},
		"texte": "En tisane, apaise et repose."},
	"tilleul": {"nom": "Fleurs de tilleul", "fenetres": [[165, 205]], "climats": "BCD",
		"habitats": {"foret": 2.0, "ville": 1.0, "chemin": 1.0},
		"texte": "En tisane, contre le rhume."},
	"sureau": {"nom": "Sureau noir", "fenetres": [[120, 180], [215, 295]], "climats": "BCD",
		"habitats": {"lande": 2.0, "chemin": 2.0, "foret": 1.5, "ville": 1.5, "humide": 1.0},
		"texte": "Fleurs (printemps) et baies cuites (automne) : tisane contre le rhume."},
	"thym": {"nom": "Thym sauvage", "fenetres": [[115, 275]], "climats": "BCD",
		"habitats": {"lande": 3.0, "roche": 2.0, "prairie": 1.0},
		"texte": "Sirop contre la toux et le rhume."},
	"ortie": {"nom": "Ortie", "fenetres": [[55, 310]], "climats": "ABCDE",
		"habitats": {"ville": 3.0, "chemin": 2.0, "foret": 1.5, "humide": 1.0, "prairie": 1.0, "champ": 1.0},
		"texte": "Tisane fortifiante, qui rend de l'énergie."},
	"menthe": {"nom": "Menthe aquatique", "fenetres": [[175, 275]], "climats": "BCD",
		"habitats": {"humide": 3.0, "rive": 3.0},
		"texte": "Tisane fraîche, qui soulage la fatigue."},
	"reine_des_pres": {"nom": "Reine-des-prés", "fenetres": [[160, 245]], "climats": "CD",
		"habitats": {"humide": 3.0, "rive": 2.0},
		"texte": "Fleurs en tisane, contre la fièvre et les douleurs."},
	"ecorce_saule": {"nom": "Écorce de saule", "fenetres": [[0, 366]], "climats": "BCDE",
		"habitats": {"rive": 3.0, "humide": 2.0, "foret": 0.3},
		"texte": "En tisane, contre douleur et fièvre ; pousse toute l'année."},
	"mousse": {"nom": "Sphaigne", "fenetres": [[0, 366]], "climats": "ABCDE",
		"habitats": {"foret": 3.0, "humide": 2.0, "roche": 1.5},
		"texte": "Mousse qui absorbe : pansements et cataplasmes ; toute l'année."},
	"eglantier": {"nom": "Fruits d'églantier", "fenetres": [[240, 366], [0, 30]], "climats": "BCD",
		"habitats": {"lande": 3.0, "chemin": 2.0, "foret": 1.0, "champ": 1.0, "verger": 1.0},
		"texte": "Riches en vitamine C : tisane contre le rhume (de l'automne à l'hiver)."},
	"resine": {"nom": "Résine de pin", "fenetres": [[0, 366]], "climats": "BCDE", "conifere": true,
		"habitats": {"foret": 2.5},
		"texte": "Base collante et antiseptique des onguents ; toute l'année, dans les pinèdes."},
	"aiguilles": {"nom": "Aiguilles de pin", "fenetres": [[0, 366]], "climats": "BCDE", "conifere": true,
		"habitats": {"foret": 2.5},
		"texte": "En tisane, riches en vitamine C ; toute l'année, sous les conifères."},
}

## Chance (0 à 1) de ne rien trouver sur une place.
const RIEN := 0.22
## Chance de trouver une seconde plante sur une place.
const DEUXIEME := 0.4
## Côté (m) d'une place de recherche.
const PLACE := 5.0


## Logique pure : vrai si la plante est de saison ce jour-là (jours 0 à 365 de l'hémisphère nord).
static func en_saison(nom: String, jour: float) -> bool:
	for f: Array in PLANTES[nom]["fenetres"]:
		if jour >= float(f[0]) and jour <= float(f[1]):
			return true
	return false


## Logique pure : habitat d'une classe du sol (numéro de noyau/sol_reel.gd) ; "" : rien ne pousse (glace). `eau` : lac
## ou rivière à portée de main.
static func habitat(classe_sol: int, eau: bool) -> String:
	if eau:
		return "rive"
	match classe_sol:
		SOL_REEL.PRAIRIE, SOL_REEL.RIEN:
			return "prairie"
		SOL_REEL.CHAMP, SOL_REEL.VIGNE:
			return "champ"
		SOL_REEL.FORET:
			return "foret"
		SOL_REEL.HUMIDE, SOL_REEL.ROSELIERE, SOL_REEL.MARECAGE:
			return "humide"
		SOL_REEL.LANDE:
			return "lande"
		SOL_REEL.ROCHE, SOL_REEL.SABLE:
			return "roche"
		SOL_REEL.VERGER:
			return "verger"
		SOL_REEL.VILLE, SOL_REEL.ACTIVITE, SOL_REEL.EQUIPEMENT, SOL_REEL.BATI:
			return "ville"
		SOL_REEL.ROUTE, SOL_REEL.CHEMIN, SOL_REEL.RAIL:
			return "chemin"
		SOL_REEL.GLACE:
			return ""
	return "prairie"                                      # classe inconnue (-1 : carte pas prête) : on suppose de l'herbe


## Logique pure : plantes qu'on peut trouver dans cet habitat ce jour-là sous ce climat (nom → poids).
## `groupe` : première lettre du code de Köppen ; `resineux` : part de conifères du biome (0 à 1, 0,5 : moitié-moitié).
static func disponibles(hab: String, jour: float, groupe: String, resineux: float) -> Dictionary:
	var r := {}
	for nom: String in PLANTES:
		var p: Dictionary = PLANTES[nom]
		if not en_saison(nom, jour) or not str(p["climats"]).contains(groupe):
			continue
		var h: Dictionary = p["habitats"]
		if not h.has(hab):
			continue
		var w := float(h[hab])
		if bool(p.get("conifere", false)):
			w *= clampf(resineux / 0.5, 0.0, 2.0)         # les pins et sapins : autant que le biome en compte
		if nom == "tilleul" or nom == "sureau":
			w *= clampf((1.0 - resineux) / 0.5, 0.2, 1.5) # les feuillus : l'inverse
		if w > 0.0:
			r[nom] = w
	return r


## Logique pure : ce qu'on trouve sur une place (cx, cz = numéros de la place de PLACE m) un jour donné : [[plante, nombre], …]
## (vide : rien). Toujours le même résultat pour la même place le même jour : le monde ne tire pas au hasard à chaque appui.
static func trouver(poids: Dictionary, cx: int, cz: int, jour: int) -> Array:
	if poids.is_empty():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = (cx * 73856093) ^ (cz * 19349663) ^ (jour * 83492791)
	if rng.randf() < RIEN:
		return []
	var trouve: Array = []
	var restant := poids.duplicate()
	for k: int in 2:
		if restant.is_empty() or (k == 1 and rng.randf() > DEUXIEME):
			break
		var total := 0.0
		for n: String in restant:
			total += float(restant[n])
		var t := rng.randf() * total
		var choisi := ""
		for n: String in restant:
			t -= float(restant[n])
			choisi = n
			if t <= 0.0:
				break
		trouve.append([choisi, 1 + rng.randi() % 3])
		restant.erase(choisi)
	return trouve


## Logique pure : numéro de la place de recherche pour une coordonnée (m).
static func place(m: float) -> int:
	return floori(m / PLACE)
