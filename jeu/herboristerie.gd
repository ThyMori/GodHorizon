# Herboristerie (1.82.0, demande de Thierry : « en fouillant les herbes et buissons pour récolter des herbes, comme dans
# Wurm »). Debout et immobile sur un sol qui porte de la végétation (prairie, champ, forêt, lande, rive, friche…), l'écran
# propose « E : fouiller les herbes » : le personnage s'accroupit et cherche 6 s (jeu/travail.gd, un pas interrompt sans
# rien perdre), puis trouve 0 à 2 plantes médicinales (noyau/herbes_medicinales.gd) : ce qui pousse CE jour de l'année,
# dans CET habitat (classe du sol réel, bord de l'eau), sous CE climat (Köppen), toujours la même chose pour la même place de
# 5 m le même jour. Une place fouillée est vide pendant 3 jours réels (sauvegarde [monde] herbes). Sans sol connu : on suppose
# de l'herbe. Priorité de E : tout le reste d'abord (fruit, meuble, feu, eau, lit…) ; la fouille n'est que le dernier recours.
extends Node

const HERBES := preload("res://noyau/herbes_medicinales.gd")   # plantes, saisons, habitats (logique pure)
const CLIMAT := preload("res://noyau/climat.gd")          # biome du lieu
const FRUITS := preload("res://noyau/fruits.gd")          # jour de l'année du lieu
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const SAC := preload("res://jeu/sac.gd")                  # objets

## Secondes de recherche (temps réel).
const DUREE := 6.0
## Vitesse (m/s) en dessous de laquelle on est « immobile » pour fouiller.
const VITESSE_MAX := 1.0
## Secondes (temps réel) avant qu'une place fouillée ait repoussé : 3 jours.
const REPOUSSE := 3.0 * 86400.0
## Chance (%) de reconnaître les herbes au niveau 0 d'herboristerie (1.88.0).
const CHANCE_BASE := 25.0
## Nombre de places gardées au plus (les plus anciennes s'effacent).
const GARDEES := 400
## Les autres systèmes dont l'indice « E : … » passe avant la fouille.
const PRIORITAIRES: Array[String] = ["SacsPerdus", "Miroirs", "Fouilles", "Cueillette", "Feux", "Boire", "Barricades", "Camps", "Refuges", "Sommeil", "Pierres"]

## Texte de l'indice à l'écran (vide : rien à fouiller ici).
var indice := ""
## Places fouillées : « cx:cz » → instant (temps du jeu, s) où elles auront repoussé.
var fouillees := {}

## Jour de l'année imposé par la commande « herbes jour <n> » (-1 : le vrai jour du lieu).
var jour_force := -1.0

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _poids := {}                                          # plantes possibles ici (nom → poids)
var _habitat := ""                                        # habitat d'ici


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_monde.get_node("Interface/Console").ajouter("herbes",
		"herbes : ce qui pousse ici et maintenant ; herbes oublier : toutes les places repoussent ; herbes jour <0-365|reel> : essayer un autre jour de l\'année",
		_cmd_herbes)


func _process(delta: float) -> void:
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.3
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives or _joueur.endormi or _joueur.occupe:
		return
	if not _joueur.is_on_floor() or Vector2(_joueur.velocity.x, _joueur.velocity.z).length() > VITESSE_MAX:
		return                                            # il faut s'arrêter pour fouiller
	for nom: String in PRIORITAIRES:
		var n := _monde.get_node_or_null(nom)
		if n != null and str(n.get("indice")) != "":
			return                                        # quelque chose d'autre à faire d'abord
	if bool(_monde.get_node("Precipitations").get("abrite")):
		return                                            # sous un toit : pas d'herbes
	_etudier()
	if _poids.is_empty():
		return
	if not libre(_joueur.global_position):
		indice = "Tu as déjà fouillé ici : les herbes repoussent."
		return
	indice = "E : fouiller les herbes"


# Habitat, jour et climat d'ici → plantes possibles (`_poids`).
func _etudier() -> void:
	var p := _joueur.global_position
	var ll := GEO.lat_lon(p.x, p.z)
	var classe := int(_monde.get_node("SolReel").classe(ll.x, ll.y))
	var eau := str(_monde.get_node("Boire").chercher(p)) == "douce"
	_habitat = HERBES.habitat(classe, eau)
	var b := CLIMAT.biome(ll.x, ll.y)
	var jour: float = jour_force if jour_force >= 0.0 else FRUITS.jour_du_lieu(_maintenant(), ll.x)
	_poids = HERBES.disponibles(_habitat, jour, str(b["code"]).substr(0, 1), float(b["resineux"]))


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("activer") or event.is_echo() or not _joueur.commandes_actives:
		return
	if indice != "E : fouiller les herbes":
		return
	get_viewport().set_input_as_handled()
	_monde.avertir(str(fouiller()), 2.5)


## Commence à fouiller les herbes ici (6 s de travail) ; rend le message.
func fouiller() -> String:
	_etudier()
	if _poids.is_empty():
		return "Rien de médicinal ne pousse ici en cette saison."
	if not libre(_joueur.global_position):
		return "Tu as déjà fouillé ici."
	return str(_monde.get_node("Travail").commencer("Tu fouilles les herbes…", DUREE, _terminer))


# Fin de la recherche : ce qu'on trouve, dans le sac.
func _terminer() -> String:
	_etudier()
	var p := _joueur.global_position
	var ll := GEO.lat_lon(p.x, p.z)
	var jour := int(jour_force) if jour_force >= 0.0 else int(FRUITS.jour_du_lieu(_maintenant(), ll.x))
	var c := _case(p)
	# (1.88.0) Jet de dé : 25 % de chance sans entraînement, 100 % au niveau 100 de l'herboristerie.
	var jets := _monde.get_node_or_null("Jets")
	var jet := {}
	if jets != null:
		jet = jets.call("tirer", "herboristerie", "Herboristerie", CHANCE_BASE)
		if not bool(jet["reussi"]):                       # raté : la place n'est PAS marquée, on peut réessayer
			if str(jet["issue"]) == "maladresse":
				return str(jets.call("avec_des", "Tu te piques dans les ronces : rien de bon, et ça pique.", jet))
			return str(jets.call("avec_des", "Tu cherches sans rien reconnaître. Réessaie.", jet))
	var trouve := HERBES.trouver(_poids, c.x, c.y, jour)
	_noter(p)
	if trouve.is_empty():
		return _des("Tu ne trouves rien d'utile ici.", jet)
	if not jet.is_empty() and str(jet["issue"]) == "critique":
		for t: Array in trouve:                           # réussite critique : récolte doublée
			t[1] = int(t[1]) * 2
	var morceaux: Array[String] = []
	var plein := false
	var sac := _monde.get_node("Sac")
	for t: Array in trouve:
		var nom: String = t[0]
		var n := int(sac.ajouter(nom, int(t[1])))
		if n < int(t[1]):
			plein = true
		if n > 0:
			morceaux.append("%s × %d" % [str(SAC.OBJETS[nom]["nom"]).to_lower(), n])
	if morceaux.is_empty():
		return _des("Tu trouves des herbes, mais ton sac est plein.", jet)
	return _des("Tu trouves : %s.%s" % [", ".join(morceaux), " (Sac plein : le reste est perdu.)" if plein else ""], jet)


# (1.88.0) Message complété par les dés si le joueur a choisi de les voir.
func _des(message: String, jet: Dictionary) -> String:
	if jet.is_empty():
		return message
	return str(_monde.get_node("Jets").call("avec_des", message, jet))


## Vrai si la place d'un point n'a pas encore été fouillée (ou a repoussé).
func libre(p: Vector3) -> bool:
	var cle := _cle(p)
	return not fouillees.has(cle) or float(fouillees[cle]) <= _maintenant()


# Note la place fouillée ; la clé suit le point géographique pour survivre à une téléportation (origine du monde changée).
func _noter(p: Vector3) -> void:
	fouillees[_cle(p)] = _maintenant() + REPOUSSE
	if fouillees.size() > GARDEES:
		var plus_vieille := ""
		var t := INF
		for c: String in fouillees:
			if float(fouillees[c]) < t:
				t = float(fouillees[c])
				plus_vieille = c
		fouillees.erase(plus_vieille)


# Place de ~5 m d'un point, repérée par la latitude et la longitude (elle survit à une téléportation, qui change l'origine du monde).
func _case(p: Vector3) -> Vector2i:
	var ll := GEO.lat_lon(p.x, p.z)
	return Vector2i(roundi(ll.x * 20000.0), roundi(ll.y * 20000.0 * cos(deg_to_rad(ll.x))))


# Clé de la place dans `fouillees`.
func _cle(p: Vector3) -> String:
	var c := _case(p)
	return "%d:%d" % [c.x, c.y]


func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


## À sauvegarder.
func pour_sauvegarde() -> Dictionary:
	return fouillees.duplicate()


## Relu à la sauvegarde.
func reprendre(d: Dictionary) -> void:
	fouillees = {}
	for c: String in d:
		fouillees[c] = float(d[c])


# Commande « herbes ».
func _cmd_herbes(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		fouillees.clear()
		return "Toutes les places repoussent."
	if m.size() == 2 and m[0] == "jour":
		jour_force = m[1].to_float() if m[1].is_valid_float() else -1.0   # essai : un autre jour de l'année ("reel" : le vrai)
	_etudier()
	var lignes: Array[String] = []
	for n: String in _poids:
		lignes.append("%s (%.1f)" % [str(SAC.OBJETS[n]["nom"]).to_lower(), float(_poids[n])])
	return "Habitat : %s. %s. %d places fouillées en attente." % [_habitat if _habitat != "" else "aucun",
		("Peut pousser : " + ", ".join(lignes)) if not lignes.is_empty() else "Rien de médicinal en cette saison", fouillees.size()]
