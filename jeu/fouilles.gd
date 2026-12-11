# Fouilles (1.56.0) : dans les bâtiments visitables (intérieurs de monde/interieurs.gd), chaque pièce reçoit un ou
# deux meubles à fouiller (buffet, commode, armoire, coffre, caisse…), posés dans un coin de la pièce. Ce qu'on y
# trouve dépend de la pièce (cuisine : nourriture ; chambre : habits ; séjour : bois de chauffage…) et de l'époque
# du bâtiment, tirée au hasard fixe : 50 % réel, 25 % post-apo (conserves, caisses rouillées), 25 % médiéval
# (pain, miel, coffres, capes), avec une dominante selon le type (château, lieu de culte : médiéval ; grande
# surface, hangar : post-apo). Tout est déterministe : le même meuble a toujours le même contenu.
# E prend tout ce qu'il contient (s'il y a la place dans le sac). (1.67.0) Un meuble vidé n'est ravitaillé que
# si le joueur a quitté le coin (ZONE_PRESENCE) pendant REMPLISSAGE, en temps réel (même jeu fermé), comme si un
# autre survivant était repassé ; son nouveau contenu change. Le jeu ne dit jamais quand : « X est vide. »
# Certains meubles sont vides d'emblée (le monde a été fouillé avant toi).
# Un petit paquet posé sur le meuble montre qu'il reste quelque chose dedans.
# Les meubles n'ont pas de collision (greybox : on passe au travers, ils ne bouchent jamais un passage).
# Les règles (places, contenu, époque) sont des fonctions pures, sans accès au jeu.
extends Node3D

const PLAN := preload("res://monde/plan_interieur.gd")    # escalier, passages, hasard fixe, décalage des murs
const TYPES := preload("res://monde/types_batiments.gd")  # types de bâtiments
const CHARTE := preload("res://interface/charte.gd")      # couleurs des meubles et des paquets
const SAC := preload("res://jeu/sac.gd")                  # noms des objets
const VETEMENTS := preload("res://jeu/vetements.gd")      # habits (paquet de couleur « habit »)
const CHRONO := preload("res://monde/chrono.gd")          # étapes lentes notées pour « saccades »

## (1.67.0) Durée (s) d'absence du joueur (temps réel, même jeu fermé) avant qu'un meuble vidé soit ravitaillé :
## comme si un autre survivant était repassé. Tant que le joueur reste dans la zone, le meuble reste vide et
## le jeu ne dit jamais quand il se remplira (immersion). Ne sert plus qu'à la période de contenu (`periode`).
const REMPLISSAGE := 4.0 * 86400.0
## (1.67.0) Rayon (m) de la zone du meuble : y être compte comme « être resté dans le coin ».
const ZONE_PRESENCE := 80.0
## Distance (m) entre le joueur et le bord du meuble pour le fouiller.
const PORTEE := 1.3
## Part des meubles vides d'emblée (déjà fouillés par d'autres).
const VIDES := 0.3
## Meubles au plus par bâtiment (grands immeubles : pas de maillage géant).
const MEUBLES_MAX := 30
## (1.66.0) Taille (m) d'une paillasse posée dans une chambre : le long du mur, en travers.
const LIT_LONG := 1.9
const LIT_LARGE := 0.9
## Écart (m) entre un meuble et un passage, la porte d'entrée, l'escalier.
const ECART_PASSAGE := 0.9
const ECART_PORTE := 1.6
const ECART_ESCALIER := 0.5

## Meubles : [largeur, profondeur, hauteur, couleur (nom de la charte)].
const MEUBLES := {
	"buffet": [1.1, 0.5, 0.9, CHARTE.MEUBLE_BOIS], "commode": [0.9, 0.45, 0.85, CHARTE.MEUBLE_PEINT],
	"armoire": [1.0, 0.55, 1.9, CHARTE.MEUBLE_BOIS], "coffre": [0.9, 0.5, 0.55, CHARTE.MEUBLE_COFFRE],
	"caisse": [0.7, 0.6, 0.6, CHARTE.MEUBLE_ROUILLE], "casier": [0.6, 0.5, 1.8, CHARTE.MEUBLE_FER],
	"etagere": [1.2, 0.4, 1.8, CHARTE.MEUBLE_PEINT], "panier": [0.6, 0.45, 0.45, CHARTE.MEUBLE_COFFRE],
}
## Noms affichés (« E : fouiller le buffet »).
const NOMS := {"buffet": "le buffet", "commode": "la commode", "armoire": "l'armoire", "coffre": "le coffre",
	"caisse": "la caisse", "casier": "le casier", "etagere": "l'étagère", "panier": "le panier"}
## Meubles hauts : jamais devant une fenêtre.
const HAUTS: Array[String] = ["armoire", "casier", "etagere"]
## Meuble par usage de pièce et par époque.
const MEUBLES_USAGES := {
	"cuisine": {"reel": "buffet", "postapo": "caisse", "medieval": "coffre"},
	"sejour": {"reel": "commode", "postapo": "caisse", "medieval": "coffre"},
	"chambre": {"reel": "armoire", "postapo": "commode", "medieval": "coffre"},
	"sdb": {"reel": "commode", "postapo": "casier", "medieval": "panier"},
	"wc": {"reel": "panier", "postapo": "panier", "medieval": "panier"},
	"placard": {"reel": "etagere", "postapo": "etagere", "medieval": "coffre"},
	"reserve": {"reel": "etagere", "postapo": "caisse", "medieval": "coffre"},
	"bureau": {"reel": "casier", "postapo": "casier", "medieval": "coffre"},
	"bureau_atelier": {"reel": "etagere", "postapo": "caisse", "medieval": "coffre"},
	"halle": {"reel": "etagere", "postapo": "caisse", "medieval": "coffre"},
	"nef": {"reel": "coffre", "postapo": "caisse", "medieval": "coffre"},           # (1.58.0) églises, châteaux, écoles, mairies
	"choeur": {"reel": "armoire", "postapo": "coffre", "medieval": "coffre"},
	"grande_salle": {"reel": "buffet", "postapo": "caisse", "medieval": "coffre"},
	"salle": {"reel": "commode", "postapo": "caisse", "medieval": "coffre"},
	"classe": {"reel": "armoire", "postapo": "casier", "medieval": "coffre"},
	"cantine": {"reel": "buffet", "postapo": "caisse", "medieval": "coffre"},
	"sanitaires": {"reel": "casier", "postapo": "casier", "medieval": "panier"},
	"salle_conseil": {"reel": "armoire", "postapo": "casier", "medieval": "coffre"},
}
## Ce qu'on trouve, par usage de pièce : [objet, poids, nombre au plus]. Usage absent : « piece ».
const TROUVAILLES := {
	"cuisine": [["eclat_verre", 0.6, 1], ["casserole", 0.8, 1], ["ferraille", 1.0, 2], ["conserve", 3.0, 2], ["biscuits", 2.0, 1], ["pain_dur", 2.0, 1], ["miel", 1.0, 1], ["fruits_secs", 2.0, 2], ["bouteille_eau", 3.0, 2], ["chiffon", 1.0, 2]],
	"sejour": [["eclat_verre", 0.6, 1], ["branche", 4.0, 4], ["chiffon", 2.0, 2], ["biscuits", 1.0, 1], ["bouteille_eau", 1.0, 1], ["pull_laine", 0.5, 1]],
	"chambre": [["eclat_verre", 0.8, 1], ["miroir_poche", 0.3, 1], ["pull_laine", 2.0, 1], ["bonnet", 1.5, 1], ["gants", 1.5, 1], ["manteau_laine", 1.0, 1], ["cape_laine", 1.0, 1], ["veste_toile", 1.0, 1], ["pantalon_toile", 1.0, 1], ["chiffon", 2.0, 2]],
	"sdb": [["chiffon", 4.0, 3], ["bouteille_eau", 1.0, 1], ["eclat_verre", 1.5, 1], ["miroir_poche", 0.5, 1]],
	"wc": [["chiffon", 3.0, 2]],
	"placard": [["chiffon", 2.0, 2], ["pull_laine", 1.0, 1], ["gants", 1.0, 1], ["cire", 1.0, 1], ["chaussures_marche", 0.7, 1], ["conserve", 1.0, 1]],
	"logement": [["conserve", 2.0, 2], ["biscuits", 1.0, 1], ["bouteille_eau", 2.0, 1], ["pull_laine", 1.0, 1], ["manteau_laine", 0.6, 1], ["chiffon", 2.0, 2], ["branche", 1.0, 3]],
	"chambre_hotel": [["chiffon", 3.0, 2], ["bouteille_eau", 2.0, 1], ["biscuits", 1.0, 1], ["bonnet", 0.7, 1], ["cape_laine", 0.5, 1]],
	"chambre_hopital": [["chiffon", 4.0, 3], ["bouteille_eau", 2.0, 2], ["biscuits", 1.0, 1]],
	"bureau": [["biscuits", 2.0, 1], ["bouteille_eau", 2.0, 1], ["chiffon", 1.0, 1], ["gants", 0.5, 1]],
	"bureau_atelier": [["ferraille", 3.0, 3], ["marteau_fer", 0.5, 1], ["scie_fer", 0.4, 1], ["hache_fer", 0.4, 1], ["chiffon", 3.0, 3], ["branche", 3.0, 4], ["gants", 1.0, 1], ["cire", 1.0, 1], ["bouteille_eau", 1.0, 1]],
	"classe": [["biscuits", 2.0, 1], ["chiffon", 2.0, 2], ["bouteille_eau", 1.0, 1], ["bonnet", 0.5, 1]],
	"salle": [["branche", 3.0, 4], ["pain_dur", 2.0, 1], ["miel", 1.5, 1], ["cape_laine", 1.0, 1], ["chiffon", 1.0, 2]],
	"reserve": [["ferraille", 2.0, 3], ["conserve", 4.0, 3], ["biscuits", 3.0, 2], ["bouteille_eau", 3.0, 2], ["fruits_secs", 2.0, 2], ["cire", 1.0, 1], ["gants", 1.0, 1]],
	"nef": [["chiffon", 2.0, 2], ["pain_dur", 2.0, 1], ["miel", 1.0, 1], ["cape_laine", 1.0, 1], ["branche", 1.0, 2]],
	"choeur": [["cire", 2.0, 1], ["chiffon", 2.0, 2], ["cape_laine", 1.5, 1], ["pain_dur", 1.0, 1]],   # (1.58.0) linge et cierges de la sacristie
	"grande_salle": [["branche", 3.0, 4], ["pain_dur", 2.0, 1], ["miel", 1.0, 1], ["chiffon", 1.0, 2], ["bouteille_eau", 1.0, 1]],
	"cantine": [["conserve", 3.0, 3], ["biscuits", 3.0, 2], ["bouteille_eau", 2.0, 2], ["fruits_secs", 1.0, 1]],
	"sanitaires": [["chiffon", 4.0, 3], ["bouteille_eau", 1.0, 1], ["eclat_verre", 1.5, 1]],
	"salle_conseil": [["bouteille_eau", 2.0, 1], ["biscuits", 1.0, 1], ["chiffon", 1.0, 1], ["cire", 0.5, 1]],
	"halle": [["ferraille", 2.0, 3], ["conserve", 2.0, 2], ["branche", 3.0, 4], ["chiffon", 2.0, 2], ["bouteille_eau", 1.0, 1]],
	"piece": [["ferraille", 1.0, 2], ["chiffon", 2.0, 2], ["branche", 2.0, 3], ["conserve", 1.0, 1], ["biscuits", 1.0, 1], ["bouteille_eau", 1.0, 1], ["pull_laine", 0.5, 1]],
}
## Poids multipliés selon l'époque du bâtiment (objet → facteur ; absent : 1).
const EPOQUES := {
	"reel": {"eclat_verre": 0.8, "pain_dur": 0.4, "miel": 0.6, "cape_laine": 0.2},
	"postapo": {"eclat_verre": 2.0, "miroir_poche": 0.5, "ferraille": 2.0, "conserve": 2.0, "bouteille_eau": 1.3, "biscuits": 1.5, "pain_dur": 0.2, "miel": 0.3, "cape_laine": 0.2, "manteau_laine": 0.6},
	"medieval": {"eclat_verre": 0.1, "miroir_poche": 0.1, "ferraille": 0.3, "conserve": 0.1, "biscuits": 0.2, "bouteille_eau": 0.1, "fruits_secs": 1.5, "pain_dur": 3.0, "miel": 3.0, "cape_laine": 4.0, "manteau_laine": 0.3, "cire": 0.1, "veste_toile": 0.5, "branche": 1.5},
}
## Usages sans meuble (couloirs).
const SANS_MEUBLE: Array[String] = ["circulation"]

## Meubles vidés : clé → dernier instant (s, UTC) où le joueur était dans la zone depuis qu'il les a vidés
## (1.67.0 ; avant : l'instant où on les a vidés). Sauvegardé ([monde] fouilles).
var vides := {}
## (1.74.0) Meubles entamés (on n'a pas tout pris) : clé → {per: période du contenu, pris: {objet → nombre déjà pris}}.
var partiel := {}
## (1.64.0) Durée de remplissage (s) des meubles vidés dans un terrain épuisé (jeu/camps.gd) : clé → secondes. Absent : REMPLISSAGE.
var delais := {}
## Texte de l'indice à l'écran (vide : aucun meuble à portée).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _interieurs: Node                                     # intérieurs posés (monde/interieurs.gd)
var _sac: Node                                            # le sac
var _materiau: StandardMaterial3D                         # matière commune (couleur des sommets, comme les intérieurs)
var _poses := {}                                          # clé de l'intérieur → {description, meubles: Array, noeud, paquets}
var _ouvert: Array = []                                   # (1.74.0) meuble ouvert dans la fenêtre : [clé du bâtiment, numéro]
var _proche: Array = []                                   # meuble à portée : [clé du bâtiment, numéro du meuble], vide : aucun
var _revue := 0.0                                         # secondes avant la prochaine revue des intérieurs
var _recherche := 0.0                                     # secondes avant la prochaine recherche du meuble proche
var _periode := -1                                        # période de remplissage lors du dernier dessin des paquets


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_interieurs = _monde.get_node("Interieurs")
	_sac = _monde.get_node("Sac")
	_materiau = StandardMaterial3D.new()
	_materiau.vertex_color_use_as_albedo = true           # même matière que les intérieurs : rien de neuf à compiler
	_materiau.vertex_color_is_srgb = true
	_materiau.roughness = 0.9
	_monde.get_node("Interface/Console").ajouter("fouilles",
		"fouilles : meubles à fouiller autour de toi et leur contenu ; fouilles oublier : tous les meubles se remplissent", _cmd_fouilles)


## Logique pure : époque d'un bâtiment (« reel », « postapo », « medieval ») d'après sa graine et son type.
static func epoque(graine: int, type: int) -> String:
	return TYPES.epoque(graine, type)                    # (1.58.0) logique déplacée dans monde/types_batiments.gd


## Logique pure : meuble d'une pièce selon son usage et l'époque (« haut_permis » faux : devant une fenêtre).
static func meuble(usage: String, ep: String, haut_permis: bool) -> String:
	var par_epoque: Dictionary = MEUBLES_USAGES.get(usage, {"reel": "commode", "postapo": "caisse", "medieval": "coffre"})
	var m: String = par_epoque.get(ep, "commode")
	if not haut_permis and HAUTS.has(m):
		m = "commode" if ep != "postapo" else "caisse"    # rien de haut devant une fenêtre
	return m


## Logique pure : contenu d'un meuble (objet → nombre) pour un tirage donné (0 à 1, plusieurs valeurs tirées
## de « graine »). Vide une fois sur trois environ.
static func contenu(usage: String, ep: String, graine: int) -> Dictionary:
	var r := {}
	if PLAN.hasard(graine, 1) < VIDES:
		return r                                          # déjà fouillé par d'autres
	var liste: Array = TROUVAILLES.get(usage, TROUVAILLES["piece"])
	var facteurs: Dictionary = EPOQUES.get(ep, {})
	var poids: Array[float] = []
	var somme := 0.0
	for t: Array in liste:
		var o: String = t[0]
		var w := float(t[1]) * float(facteurs.get(o, 1.0))
		poids.append(w)
		somme += w
	if somme <= 0.0:
		return r
	var nombre := 1 + int(PLAN.hasard(graine, 2) * 2.4)   # 1 à 3 sortes d'objets
	for k in nombre:
		var x := PLAN.hasard(graine, 10 + k) * somme
		for i in liste.size():
			x -= poids[i]
			if x <= 0.0:
				var t: Array = liste[i]
				var o: String = t[0]
				var n := 1 + int(PLAN.hasard(graine, 20 + k) * float(t[2]))
				r[o] = clampi(int(r.get(o, 0)) + n, 1, int(t[2]))
				break
	return r


## Logique pure : genre du paquet posé sur le meuble (couleur) d'après son contenu.
static func genre_paquet(c: Dictionary) -> String:
	for o: String in c:
		if VETEMENTS.HABITS.has(o):
			return "habit"
	for o: String in c:
		if SAC.OBJETS.has(o) and (SAC.mangeable(o) or SAC.buvable(o)):
			return "nourriture"
	if c.has("branche"):
		return "bois"
	return "divers"


## Logique pure : meubles d'un bâtiment d'après sa description (monde/batiments.gd) et son plan.
## Chaque meuble : {cle, usage, meuble, p (Vector3 : centre au sol), dir (Vector2 : le long du mur), dedans
## (Vector2 : vers la pièce), epoque}. Placés dans un coin de chaque pièce, loin des passages, de la porte
## d'entrée et de l'escalier ; rien de haut devant une fenêtre.
static func meubles(b: Dictionary, plan: Dictionary) -> Array:
	var r: Array = []
	var points: PackedVector2Array = b["points"]
	var plancher: float = b["plancher"]
	var graine: int = b["graine"]
	var ident := int(b.get("id", 0))
	if ident == 0:
		ident = graine                                    # (bâtiment sans numéro OSM : sa graine)
	var ep := epoque(graine, int(b.get("type", 0)))
	var niveaux: int = plan.get("niveaux", 1)
	var etage: float = plan.get("etage", 3.0)
	var pieces: Array = plan.get("pieces", [])
	var cloisons: Array = plan.get("cloisons", [])
	var esc: Dictionary = plan.get("escalier", {})
	var decor: Array = plan.get("decor", [])              # (1.58.0) mobilier fixe du plan
	var bords: PackedVector2Array = b.get("bords", PackedVector2Array())
	var porte := Vector2.INF
	if bords.size() == 2:
		porte = (bords[0] + bords[1]) * 0.5               # milieu de la porte d'entrée
	var vitres := _vitres(b)                              # fenêtres (segments sur le nu intérieur)
	var dedans := PLAN.decaler(points, PLAN.normales_dehors(points), PLAN.EPAISSEUR)
	for k in niveaux:
		var du_niveau: Array = pieces[k] if k < pieces.size() else []
		if du_niveau.is_empty():                          # halle, nef, petit bâtiment sans plan : tout le volume
			du_niveau = [[dedans, str(plan.get("reste", "piece"))]]
		var passages := _passages(cloisons[k] if k < cloisons.size() else [])
		for i in du_niveau.size():
			var pc: Array = du_niveau[i]
			var forme: PackedVector2Array = pc[0]
			var usage: String = pc[1]
			if SANS_MEUBLE.has(usage) or forme.size() < 3:
				continue
			var aire := absf(_aire(forme))
			var voulus := 1
			if aire > 30.0 and PLAN.hasard(graine + k * 131 + i, 5) < 0.5:
				voulus = 2                                # grande pièce : parfois deux meubles
			if aire > 120.0:
				voulus = 3                                # halle, nef
			var pris: Array[Vector2] = []
			var lits_pris: Array[Vector2] = []            # (1.66.0) paillasses déjà posées dans cette pièce
			var n := forme.size()
			var depart := int(PLAN.hasard(graine + k * 131 + i, 6) * n)   # coin de départ tiré au hasard fixe
			for essai in n * 2:
				if pris.size() >= voulus or r.size() >= MEUBLES_MAX:
					break
				var j := (depart + essai) % n
				var a := forme[j]
				var e := forme[(j + 1) % n]
				var sens := 1.0 if essai < n else -1.0    # 2e tour : coin de l'autre bout du mur
				if sens < 0.0:
					var t := a
					a = e
					e = t
				var l := a.distance_to(e)
				if l < 1.6:
					continue                              # mur trop court
				var dir := (e - a) / l
				var vers := Vector2(-dir.y, dir.x)        # perpendiculaire : vers la pièce, ou dehors
				if not Geometry2D.is_point_in_polygon((a + e) * 0.5 + vers * 0.3, forme):
					vers = -vers
				var pres_fenetre := _pres_vitre(a + dir * 0.8, vitres, 0.9)
				var m := meuble(usage, ep, not pres_fenetre)
				var dims: Array = MEUBLES[m]
				var w := float(dims[0])
				var d := float(dims[1])
				var c := a + dir * (0.1 + w * 0.5) + vers * (0.06 + d * 0.5)
				if not _boite_dedans(c, dir, vers, w, d, forme):
					continue
				if pres_fenetre and HAUTS.has(m):
					continue
				var libre := true
				for q: Vector2 in pris:
					if q.distance_to(c) < 1.8:
						libre = false                     # pas deux meubles dans le même coin
				for q: Vector2 in lits_pris:
					if q.distance_to(c) < 1.4 + w * 0.5:
						libre = false                     # (1.66.0) pas sur une paillasse
				for q: Vector2 in passages:
					if q.distance_to(c) < ECART_PASSAGE + w * 0.5:
						libre = false
				if k == 0 and porte != Vector2.INF and porte.distance_to(c) < ECART_PORTE + w * 0.5:
					libre = false
				if not esc.is_empty() and _pres_escalier(c, esc, ECART_ESCALIER + w * 0.5):
					libre = false
				if _sur_decor(c, k, decor, w * 0.5 + 0.3):
					libre = false                         # (1.58.0) bancs, pupitres, tables : pas dessus
				if not libre:
					continue
				pris.append(c)
				var fiche := {"cle": "%d:%d:%d:%d" % [ident, k, i, pris.size() - 1], "usage": usage, "meuble": m,
					"p": Vector3(c.x, plancher + k * etage, c.y), "dir": dir, "dedans": vers, "epoque": ep}
				var miroir := _miroir(m, usage, c, vers, d, graine + k * 131 + i)   # (1.79.0) miroir mural ou armoire à glace
				if not miroir.is_empty():
					fiche["miroir"] = miroir
				if usage == "chambre":                    # (1.66.0) une paillasse le long du mur, à côté du meuble, si elle tient
					var lit := a + dir * (0.1 + w + 0.15 + LIT_LONG * 0.5) + vers * (0.06 + LIT_LARGE * 0.5)
					var lit_libre := _boite_dedans(lit, dir, vers, LIT_LONG, LIT_LARGE, forme)
					for q: Vector2 in passages:
						if q.distance_to(lit) < ECART_PASSAGE + LIT_LONG * 0.5:
							lit_libre = false
					if k == 0 and porte != Vector2.INF and porte.distance_to(lit) < ECART_PORTE + LIT_LONG * 0.5:
						lit_libre = false
					if not esc.is_empty() and _pres_escalier(lit, esc, ECART_ESCALIER + LIT_LONG * 0.5):
						lit_libre = false
					if _sur_decor(lit, k, decor, LIT_LONG * 0.5 + 0.3):
						lit_libre = false
					if lit_libre:
						lits_pris.append(lit)
						fiche["lit"] = Vector3(lit.x, plancher + k * etage, lit.y)
				r.append(fiche)
	return r


# Logique pure (1.79.0) : miroir d'un meuble, {} s'il n'y en a pas. Salles de bains et sanitaires : toujours ;
# chambres : 6 fois sur 10. Un meuble haut (armoire, casier) porte sa glace sur la porte ; un meuble bas a son
# miroir accroché au mur, au-dessus. Rend {c (centre en 2D, le plan donnera la hauteur), y0, y1 (m au-dessus du
# plancher), l (largeur), vers (vers la pièce), p (profondeur du cadre au mur)}.
static func _miroir(m: String, usage: String, c: Vector2, vers: Vector2, d: float, graine: int) -> Dictionary:
	if usage != "sdb" and usage != "sanitaires" and usage != "chambre":
		return {}
	if usage == "chambre" and PLAN.hasard(graine, 7) >= 0.6:
		return {}
	var dims: Array = MEUBLES[m]
	if HAUTS.has(m):
		return {"c": c + vers * (d * 0.5 + 0.015), "y0": 0.85, "y1": 1.75, "l": minf(float(dims[0]) - 0.2, 0.5), "vers": vers}
	return {"c": c - vers * (d * 0.5 + 0.045), "y0": 1.1, "y1": 1.9, "l": minf(float(dims[0]) + 0.1, 0.7), "vers": vers}


# Logique pure (1.58.0) : vrai si le point c de l'étage k est à moins de « marge » d'un meuble fixe du plan.
static func _sur_decor(c: Vector2, k: int, decor: Array, marge: float) -> bool:
	for d: Dictionary in decor:
		if int(d.get("k", 0)) != k:
			continue
		var centre: Vector2 = d["c"]
		var dir: Vector2 = d["dir"]
		var q := c - centre
		var le_long := absf(q.dot(dir)) - float(d["l"]) * 0.5   # dépassement le long du meuble
		var travers := absf(q.dot(Vector2(-dir.y, dir.x))) - float(d["p"]) * 0.5
		if le_long < marge and travers < marge:
			return true
	return false


# Logique pure : milieux des passages des cloisons d'un étage ([a, b, passages (début, fin depuis a)]).
static func _passages(liste: Array) -> Array[Vector2]:
	var r: Array[Vector2] = []
	for cl: Array in liste:
		var a: Vector2 = cl[0]
		var b: Vector2 = cl[1]
		var pas: PackedVector2Array = cl[2]
		var dir := (b - a).normalized()
		for q: Vector2 in pas:
			r.append(a + dir * (q.x + q.y) * 0.5)
	return r


# Logique pure : fenêtres d'un bâtiment, en segments du monde (le long du mur extérieur).
static func _vitres(b: Dictionary) -> Array:
	var r: Array = []
	var points: PackedVector2Array = b["points"]
	for f: Array in b.get("fenetres", []):
		var i_mur: int = f[0]
		var o: Rect2 = f[1]
		if i_mur >= points.size():
			continue
		var a := points[i_mur]
		var dir := (points[(i_mur + 1) % points.size()] - a).normalized()
		r.append([a + dir * o.position.x, a + dir * o.end.x])
	return r


# Logique pure : vrai si p est à moins de « ecart » d'une fenêtre (mur extérieur, épaisseur comprise).
static func _pres_vitre(p: Vector2, vitres: Array, ecart: float) -> bool:
	for v: Array in vitres:
		var a: Vector2 = v[0]
		var b: Vector2 = v[1]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < ecart + PLAN.EPAISSEUR:
			return true
	return false


# Logique pure : vrai si p est près de l'escalier ou de ses paliers (même emprise à chaque étage : trémie).
static func _pres_escalier(p: Vector2, esc: Dictionary, ecart: float) -> bool:
	var pied: Vector2 = esc["pied"]
	var dir: Vector2 = esc["dir"]
	var cote: Vector2 = esc["cote"]
	var longueur: float = esc["longueur"]
	var largeur := float(esc["largeur"]) * float(esc.get("voies", 1))
	var q := p - pied
	var u := q.dot(dir)                                   # le long de la montée
	var v := q.dot(cote)                                  # en travers
	return u > -PLAN.PALIER - ecart and u < longueur + PLAN.PALIER + ecart and v > -largeur - ecart and v < largeur + ecart


# Logique pure : vrai si les quatre coins du meuble (un peu rentrés) sont dans la pièce.
static func _boite_dedans(c: Vector2, dir: Vector2, vers: Vector2, w: float, d: float, forme: PackedVector2Array) -> bool:
	for sx: float in [-0.5, 0.5]:
		for sy: float in [-0.5, 0.5]:
			var q := c + dir * (w * sx * 0.96) + vers * (d * sy * 0.96)
			if not Geometry2D.is_point_in_polygon(q, forme):
				return false
	return true


# Logique pure : aire signée d'un polygone.
static func _aire(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## Logique pure : période de remplissage d'un instant (le contenu change d'une période à l'autre).
static func periode(instant: float) -> int:
	return int(floorf(instant / REMPLISSAGE))


## Logique pure : graine du contenu d'un meuble pendant une période.
static func graine_contenu(cle: String, per: int) -> int:
	return (cle.hash() ^ (per * 2654435761)) & 0x7FFFFFFF


## (1.64.0) Durée (s) avant qu'un meuble vidé se remplisse de nouveau (plus longue sur un terrain épuisé).
func remplissage_de(cle: String) -> float:
	return float(delais.get(cle, REMPLISSAGE))


## Contenu actuel d'un meuble (vide s'il a été vidé et pas encore rempli).
func contenu_actuel(m: Dictionary, instant: float) -> Dictionary:
	var cle: String = m["cle"]
	if vides.has(cle) and instant - float(vides[cle]) < remplissage_de(cle) and instant >= float(vides[cle]):
		return {}
	var c := contenu(str(m["usage"]), str(m["epoque"]), graine_contenu(cle, periode(instant)))
	if partiel.has(cle):                                  # (1.74.0) ce qu'on a déjà pris n'y est plus
		var p: Dictionary = partiel[cle]
		if int(p["per"]) == periode(instant):
			var pris: Dictionary = p["pris"]
			for o: String in pris:
				c[o] = int(c.get(o, 0)) - int(pris[o])
				if int(c[o]) <= 0:
					c.erase(o)
	return c


## (1.66.0) Paillasses des chambres des bâtiments posés : liste de [clé, centre (Vector3), direction le long du mur (Vector2)].
func lits() -> Array:
	var r: Array = []
	for cle: String in _poses:
		for m: Dictionary in _poses[cle]["meubles"]:
			if m.has("lit"):
				r.append(["%s/lit" % str(m["cle"]), m["lit"], m["dir"]])
	return r


func _process(delta: float) -> void:
	_revue -= delta
	var instant := _maintenant()
	if _revue <= 0.0:
		_revue = 0.5
		_suivre(instant)
	if periode(instant) != _periode:                      # nouvelle période : les contenus changent, paquets redessinés
		_periode = periode(instant)
		for cle: String in _poses:
			_dessiner_paquets(cle, instant)
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.2
	_chercher(instant)


# Suit les intérieurs posés : meubles posés avec eux, retirés quand ils partent.
func _suivre(instant: float) -> void:
	for c: String in vides.keys():                        # meubles remplis : oubliés
		if instant - float(vides[c]) >= remplissage_de(c) or instant < float(vides[c]):
			vides.erase(c)
			delais.erase(c)
	if not vides.is_empty():                              # (1.67.0) le joueur est dans la zone d'un meuble vidé : il n'a pas quitté le coin
		var p := _joueur.global_position
		for cle_b: String in _poses:
			for mb: Dictionary in _poses[cle_b]["meubles"]:
				var k := str(mb["cle"])
				if vides.has(k):
					var q: Vector3 = mb["p"]
					if Vector2(q.x - p.x, q.z - p.z).length() < ZONE_PRESENCE:
						vides[k] = instant
	var voulus := {}
	for e: Array in _interieurs.poses():
		voulus[e[0]] = e
	for cle: String in _poses.keys():
		if not voulus.has(cle) or not is_same((voulus[cle] as Array)[1], _poses[cle]["description"]):
			(_poses[cle]["noeud"] as Node).queue_free()
			_poses.erase(cle)
	for cle: String in voulus:
		if _poses.has(cle):
			continue
		var e: Array = voulus[cle]
		var b: Dictionary = e[1]
		var plan: Dictionary = e[2]
		var t0 := Time.get_ticks_usec()
		var liste := meubles(b, plan)
		var noeud := MeshInstance3D.new()
		noeud.material_override = _materiau
		noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # comme les intérieurs
		noeud.mesh = _maillage_meubles(liste)
		add_child(noeud)
		var paquets := MeshInstance3D.new()
		paquets.material_override = _materiau
		paquets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(paquets)
		_poses[cle] = {"description": b, "meubles": liste, "noeud": noeud, "paquets": paquets}
		_dessiner_paquets(cle, instant)
		CHRONO.etape("Fouilles meubles", t0)
		return                                            # un bâtiment par revue : pas de pic


## (1.79.0) Miroirs des bâtiments posés : [clé, centre (Vector3, au milieu de la glace), vers la pièce (Vector2),
## largeur (m), hauteur (m) de la glace (1.89.0)].
func miroirs() -> Array:
	var r: Array = []
	for cle: String in _poses:
		for m: Dictionary in _poses[cle]["meubles"]:
			if m.has("miroir"):
				var mi: Dictionary = m["miroir"]
				var c: Vector2 = mi["c"]
				var p: Vector3 = m["p"]
				r.append(["%s/miroir" % str(m["cle"]), Vector3(c.x, p.y + (float(mi["y0"]) + float(mi["y1"])) * 0.5, c.y), mi["vers"],
						float(mi["l"]), float(mi["y1"]) - float(mi["y0"])])
	return r


# Maillage de tous les meubles d'un bâtiment (une boîte chacun, un coffre a un couvercle de fer, un miroir a son cadre).
func _maillage_meubles(liste: Array) -> ArrayMesh:
	var s := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for m: Dictionary in liste:
		var dims: Array = MEUBLES[str(m["meuble"])]
		var couleur: Color = dims[3]
		var p: Vector3 = m["p"]
		var h := float(dims[2])
		_boite(s, n, c, p, m["dir"], m["dedans"], float(dims[0]), float(dims[1]), 0.0, h, couleur)
		if str(m["meuble"]) == "coffre":                  # bande de fer sur le couvercle
			_boite(s, n, c, p, m["dir"], m["dedans"], float(dims[0]) + 0.02, 0.08, h - 0.04, h + 0.01, CHARTE.MEUBLE_FER)
		if m.has("miroir"):                               # (1.79.0) cadre sombre, glace claire un peu en avant
			var mi: Dictionary = m["miroir"]
			var cm: Vector2 = mi["c"]
			var pied := Vector3(cm.x, p.y, cm.y)
			var l := float(mi["l"])
			var y0 := float(mi["y0"])
			var y1 := float(mi["y1"])
			_boite(s, n, c, pied, m["dir"], mi["vers"], l + 0.06, 0.03, y0 - 0.03, y1 + 0.03, CHARTE.MIROIR_CADRE)
			_boite(s, n, c, pied, m["dir"], mi["vers"], l, 0.036, y0, y1, CHARTE.MIROIR)
	return _maillage(s, n, c)


# Redessine les paquets d'un bâtiment (un par meuble qui contient encore quelque chose).
func _dessiner_paquets(cle: String, instant: float) -> void:
	var pose: Dictionary = _poses[cle]
	var s := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for m: Dictionary in pose["meubles"]:
		var dedans := contenu_actuel(m, instant)
		if dedans.is_empty():
			continue
		var dims: Array = MEUBLES[str(m["meuble"])]
		var couleur: Color = {"habit": CHARTE.PAQUET_HABIT, "nourriture": CHARTE.PAQUET_NOURRITURE,
			"bois": CHARTE.PAQUET_BOIS, "divers": CHARTE.PAQUET_DIVERS}[genre_paquet(dedans)]
		var p: Vector3 = m["p"]
		var vers: Vector2 = m["dedans"]
		var h := float(dims[2])
		if HAUTS.has(str(m["meuble"])):                   # meuble haut : le paquet est au pied, devant
			p += Vector3(vers.x, 0.0, vers.y) * (float(dims[1]) * 0.5 + 0.2)
			h = 0.0
		_boite(s, n, c, p, m["dir"], vers, 0.34, 0.26, h, h + 0.2, couleur)
	(pose["paquets"] as MeshInstance3D).mesh = _maillage(s, n, c) if not s.is_empty() else null


# Cherche le meuble le plus proche du joueur (même étage) et prépare l'indice.
func _chercher(instant: float) -> void:
	_proche = []
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives:
		return
	var p := _joueur.global_position
	var meilleur := INF
	for cle: String in _poses:
		var liste: Array = _poses[cle]["meubles"]
		for i in liste.size():
			var m: Dictionary = liste[i]
			var q: Vector3 = m["p"]
			if absf(p.y - q.y) > 1.0:
				continue                                  # autre étage
			var dims: Array = MEUBLES[str(m["meuble"])]
			var d := Vector2(q.x - p.x, q.z - p.z).length() - float(dims[1]) * 0.5
			if d < PORTEE and d < meilleur:
				meilleur = d
				_proche = [cle, i]
	if _proche.is_empty():
		return
	var m: Dictionary = (_poses[_proche[0]]["meubles"] as Array)[int(_proche[1])]
	var nom: String = NOMS[str(m["meuble"])]
	if contenu_actuel(m, instant).is_empty():
		indice = "%s est vide." % _majuscule(nom)          # (1.67.0) pas de délai affiché
	else:
		indice = "E : ouvrir %s" % nom


func _input(event: InputEvent) -> void:
	var miroirs := _monde.get_node_or_null("Miroirs")      # (1.79.0) le regard sur un miroir passe avant le meuble dessous
	if miroirs != null and bool(miroirs.get("vise")):
		return
	if _proche.is_empty() or not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if str(_monde.get_node("SacsPerdus").get("indice")) != "":
		return                                            # son sac laissé à la mort passe avant
	if not indice.begins_with("E :"):
		return                                            # meuble vide : E sert à autre chose (dormir…)
	fouiller()
	get_viewport().set_input_as_handled()


## (1.74.0) Ouvre le meuble à portée : la fenêtre de contenu (interface/fenetre_contenant.gd) liste ce qu'il
## contient ; on prend un objet à la fois ou tout. (Avant : E prenait tout d'un coup.)
func fouiller() -> void:
	if _proche.is_empty():
		return
	_ouvert = [_proche[0], _proche[1]]
	if contenu_ouvert().is_empty():
		_ouvert = []
		return
	var sons := _monde.get_node_or_null("Sons")             # (1.75.0) bruit : on fouille
	if sons != null:
		sons.call("jouer", "fouille")
	_monde.get_node("Interface/FenetreContenant").call("ouvrir", self)


# Meuble ouvert ({} : aucun).
func _meuble_ouvert() -> Dictionary:
	if _ouvert.is_empty() or not _poses.has(_ouvert[0]):
		return {}
	return (_poses[_ouvert[0]]["meubles"] as Array)[int(_ouvert[1])]


## Nom du meuble ouvert (« Le buffet »).
func nom_ouvert() -> String:
	var m := _meuble_ouvert()
	return "" if m.is_empty() else _majuscule(str(NOMS[str(m["meuble"])]))


## Ce que contient le meuble ouvert (objet → nombre).
func contenu_ouvert() -> Dictionary:
	var m := _meuble_ouvert()
	return {} if m.is_empty() else contenu_actuel(m, _maintenant())


## Prend tout un objet du meuble ouvert (autant que le sac le permet) ; rend le message.
func prendre(objet: String) -> String:
	var m := _meuble_ouvert()
	if m.is_empty():
		return ""
	var dedans := contenu_actuel(m, _maintenant())
	if not dedans.has(objet):
		return ""
	var k := int(_sac.ajouter(objet, int(dedans[objet])))
	if k <= 0:
		return "Ton sac est plein."
	var cle := str(m["cle"])
	var p: Dictionary = partiel.get(cle, {"per": periode(_maintenant()), "pris": {}})
	var pris: Dictionary = p["pris"]
	pris[objet] = int(pris.get(objet, 0)) + k
	partiel[cle] = p
	var nom := str(SAC.OBJETS[objet]["nom"]).to_lower()
	var suite := "" if k >= int(dedans[objet]) else " (le sac est plein)"
	if contenu_actuel(m, _maintenant()).is_empty():
		_vider(m)
	return "Tu prends : %s × %d%s." % [nom, k, suite]


## Prend tout ce que le sac peut contenir du meuble ouvert ; rend le message.
func tout_prendre() -> String:
	var lignes: Array[String] = []
	for o: String in contenu_ouvert().keys():
		var m := prendre(o)
		if m.begins_with("Tu prends"):
			lignes.append(m.trim_prefix("Tu prends : ").trim_suffix("."))
		elif m != "":
			lignes.append(m.trim_suffix("."))
			break
	return "Tu prends : %s." % ", ".join(lignes) if not lignes.is_empty() else ""


# Le meuble est vidé : il ne sera ravitaillé qu'après une longue absence (règle de 1.66.2) ; terroir et paquets mis à jour.
func _vider(m: Dictionary) -> void:
	var instant := _maintenant()
	var cle := str(m["cle"])
	partiel.erase(cle)
	vides[cle] = instant
	var camps := _monde.get_node_or_null("Camps")         # (1.64.0) fouiller pèse sur le terrain : le meuble met plus longtemps à se remplir
	if camps != null:
		var multiple := float(camps.call("multiple_fouille_ici", _joueur.global_position))
		camps.call("prelever", "fouilles", _joueur.global_position, 1.0)
		if multiple > 1.01:
			delais[cle] = REMPLISSAGE * multiple
		else:
			delais.erase(cle)
		var rare := str(camps.call("rarete_texte", "fouilles", _joueur.global_position))
		if rare != "":
			_monde.avertir(rare, 3.5)
	for b: String in _poses:
		_dessiner_paquets(b, instant)
	_recherche = 0.0


# Première lettre en majuscule.
static func _majuscule(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


# Durée lisible (« 2 j 5 h », « 3 h », « 20 min »).
static func _duree(s: float) -> String:
	if s >= 86400.0:
		return "%d j %d h" % [int(s / 86400.0), int(fmod(s, 86400.0) / 3600.0)]
	if s >= 3600.0:
		return "%d h" % int(s / 3600.0)
	return "%d min" % maxi(1, int(s / 60.0))


# Une boîte posée au sol en p, orientée le long de « dir » (largeur w) et vers « vers » (profondeur d), de y0 à y1.
static func _boite(s: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, p: Vector3, dir: Vector2, vers: Vector2, w: float, d: float, y0: float, y1: float, couleur: Color) -> void:
	var u := Vector3(dir.x, 0.0, dir.y) * (w * 0.5)
	var v := Vector3(vers.x, 0.0, vers.y) * (d * 0.5)
	var b := Vector3(p.x, p.y + y0, p.z)
	var hh := Vector3(0.0, y1 - y0, 0.0)
	var coins: Array[Vector3] = [b - u - v, b + u - v, b + u + v, b - u + v]   # au sol
	for i in 4:                                           # quatre côtés
		var a: Vector3 = coins[i]
		var e: Vector3 = coins[(i + 1) % 4]
		var nm := (e - a).cross(Vector3.UP).normalized()
		if nm.dot(a - b) < 0.0:
			nm = -nm                                      # normale vers l'extérieur
		_quad(s, n, c, a, e, e + hh, a + hh, nm, couleur)
	_quad(s, n, c, coins[0] + hh, coins[1] + hh, coins[2] + hh, coins[3] + hh, Vector3.UP, couleur)   # dessus


# Un quadrilatère (deux triangles), tourné vers nm quel que soit l'ordre des coins.
static func _quad(s: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, e: Vector3, f: Vector3, nm: Vector3, couleur: Color) -> void:
	var tri: Array[Vector3] = [a, b, e, a, e, f]
	if (b - a).cross(e - a).dot(nm) > 0.0:
		tri = [a, e, b, a, f, e]                          # Godot : faces avant dans le sens des aiguilles d'une montre
	for q: Vector3 in tri:
		s.append(q)
		n.append(nm)
		c.append(couleur)


# Maillage à partir des tableaux.
static func _maillage(s: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray) -> ArrayMesh:
	var m := ArrayMesh.new()
	if s.is_empty():
		return m
	var t := []
	t.resize(Mesh.ARRAY_MAX)
	t[Mesh.ARRAY_VERTEX] = s
	t[Mesh.ARRAY_NORMAL] = n
	t[Mesh.ARRAY_COLOR] = c
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t)
	return m


## Meubles vidés à sauvegarder.
func pour_sauvegarde() -> Dictionary:
	var d := vides.duplicate()
	for c: String in delais:
		d["d:" + c] = float(delais[c])                    # (1.64.0) durées de remplissage allongées, repérées par « d: »
	for c: String in partiel:
		d["p:" + c] = (partiel[c] as Dictionary).duplicate(true)   # (1.74.0) meubles entamés, repérés par « p: »
	return d


## Meubles vidés relus à la sauvegarde.
func reprendre(d: Dictionary) -> void:
	vides = {}
	delais = {}
	partiel = {}
	for c: Variant in d:
		if str(c).begins_with("p:"):
			if d[c] is Dictionary and (d[c] as Dictionary).has("per") and (d[c] as Dictionary).has("pris"):
				partiel[str(c).substr(2)] = d[c]
		elif str(c).begins_with("d:"):
			delais[str(c).substr(2)] = float(d[c])
		else:
			vides[str(c)] = float(d[c])
	for cle: String in _poses:
		_dessiner_paquets(cle, _maintenant())


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


# Commande « fouilles ».
func _cmd_fouilles(m: PackedStringArray) -> String:
	var instant := _maintenant()
	if m.size() == 1 and m[0] == "oublier":
		vides.clear()
		delais.clear()
		partiel.clear()
		for cle: String in _poses:
			_dessiner_paquets(cle, instant)
		return "Tous les meubles se remplissent."
	var p := _joueur.global_position
	var lignes: Array[String] = []
	var total := 0
	var pleins := 0
	for cle: String in _poses:
		for mb: Dictionary in _poses[cle]["meubles"]:
			total += 1
			var dedans := contenu_actuel(mb, instant)
			if not dedans.is_empty():
				pleins += 1
			var q: Vector3 = mb["p"]
			var d := Vector2(q.x - p.x, q.z - p.z).length()
			if d < 15.0 and absf(q.y - p.y) < 1.5:
				var objets: Array[String] = []
				for o: String in dedans:
					objets.append("%s %d" % [o, int(dedans[o])])
				lignes.append("%s (%s, %s) à %.0f m : %s" % [str(mb["meuble"]), str(mb["usage"]), str(mb["epoque"]), d,
					", ".join(objets) if not objets.is_empty() else "vide"])
	return "%d meubles dans %d bâtiments proches (%d avec quelque chose), %d vidés en attente.%s" % [total, _poses.size(), pleins, vides.size(),
		("\n" + "\n".join(lignes)) if not lignes.is_empty() else ""]
