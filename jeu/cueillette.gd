# Cueillette (1.41.0, jalon « survivre une nuit ») : près d'une ronce aux mûres mûres, d'un cep au raisin
# mûr ou d'un arbre fruitier aux fruits mûrs, l'écran propose « E : cueillir » ; E met les fruits dans le
# sac (jeu/sac.gd). La place cueillie est notée (noyau/cueillies.gd) : ses fruits disparaissent et
# repoussent quelques jours plus tard (temps réel, même jeu fermé). Les fruits à cueillir sont ceux
# que l'herbe (monde/herbe.gd) et la forêt (monde/foret.gd) ont posés : seulement à la bonne saison.
extends Node

const CUEILLIES := preload("res://noyau/cueillies.gd")    # places cueillies, repousse
const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const SAC := preload("res://jeu/sac.gd")                  # objets et récoltes
## Distance (m) entre le joueur et le bord du buisson (ou la zone sous l'arbre) pour cueillir.
const PORTEE := 1.2
## Noms des fruits dans l'indice à l'écran, par espèce.
const NOMS := {"ronce": "des mûres", "vigne": "du raisin", "pommier": "des pommes", "poirier": "des poires",
	"merisier": "des cerises", "chataignier": "des châtaignes", "bois_mort": "du bois mort"}
## (1.43.0) Ce qu'on ramasse plutôt qu'on ne cueille.
const RAMASSES := ["bois_mort"]

## Texte de l'indice à l'écran (vide : rien à cueillir ici).
var indice := ""

var _monde: Node                                          # le nœud Monde
var _joueur: CharacterBody3D                              # le personnage
var _herbe: Node                                          # strate basse (ronces, vigne)
var _foret: Node                                          # arbres (fruitiers)
var _sac: Node                                            # le sac
var _proche: Array = []                                   # fruit le plus proche : [clé, espèce, position, rayon], vide : aucun
var _recherche := 0.0                                     # secondes avant la prochaine recherche
var _revue := 0.0                                         # secondes avant la prochaine revue des repousses


func _ready() -> void:
	_monde = get_parent()
	_joueur = _monde.get_node("Joueur")
	_herbe = _monde.get_node("Herbe")
	_foret = _monde.get_node("Foret")
	_sac = _monde.get_node("Sac")
	_monde.get_node("Interface/Console").ajouter("cueillir",
		"cueillir : fruits mûrs à cueillir à moins de 30 m et places déjà cueillies ; cueillir oublier : tout repousse", _cmd_cueillir)


func _process(delta: float) -> void:
	_revue -= delta
	if _revue <= 0.0:
		_revue = 10.0
		for ll: Vector2 in CUEILLIES.nettoyer(_maintenant()):   # fruits repoussés : leurs blocs sont replantés
			var p := GEO.xz(ll.x, ll.y)
			_replanter(Vector3(p.x, 0.0, p.y))
	_recherche -= delta
	if _recherche > 0.0:
		return
	_recherche = 0.2                                      # cinq fois par seconde suffit
	_proche = []
	indice = ""
	if _joueur.gele or _joueur.vol or _joueur.nage or not _joueur.commandes_actives:
		return                                            # pas pendant le chargement, en vol, à la nage ni fenêtre ouverte
	var p := _joueur.global_position
	var meilleur := INF
	for f: Array in _herbe.cueillables_pres(p, PORTEE) + _foret.cueillables_pres(p, PORTEE):
		var q: Vector3 = f[2]
		var d := Vector2(q.x - p.x, q.z - p.z).length() - float(f[3])   # distance au bord
		if d < meilleur:
			meilleur = d
			_proche = f
	if not _proche.is_empty():
		var verbe := "ramasser" if RAMASSES.has(str(_proche[1])) else "cueillir"
		indice = "E : %s %s" % [verbe, str(NOMS.get(str(_proche[1]), "des fruits"))]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("activer") and not event.is_echo() and not _proche.is_empty() and _joueur.commandes_actives:
		cueillir()
		get_viewport().set_input_as_handled()


## Cueille le fruit le plus proche : dans le sac, place notée, plante replantée sans ses fruits.
func cueillir() -> void:
	if _proche.is_empty():
		return
	var espece: String = _proche[1]
	var recolte: Array = SAC.RECOLTES[espece]
	var objet: String = recolte[0]
	var q: Vector3 = _proche[2]
	var camps := _monde.get_node_or_null("Camps")         # (1.64.0) le terrain s'épuise autour des camps
	var ressource := "bois" if espece == "bois_mort" else "vivres"
	var voulu := int(recolte[1])
	if camps != null:
		voulu = int(camps.call("quantite", voulu, float(camps.call("facteur_ici", ressource, _joueur.global_position))))
		if voulu <= 0:
			_monde.avertir(str(camps.call("rarete_texte", ressource, _joueur.global_position)) + " Il faut aller plus loin.", 4.0)
			return
	var n := int(_sac.ajouter(objet, voulu))
	if n == 0:
		_monde.avertir("Ton sac est plein.", 3.0)
		return
	if camps != null:
		camps.call("prelever", ressource, _joueur.global_position, float(n))
	var ll := GEO.lat_lon(q.x, q.z)
	CUEILLIES.noter(str(_proche[0]), espece, _maintenant(), ll.x, ll.y)
	_replanter(q)
	if espece == "bois_mort":
		_monde.get_node("Objectifs").marquer("bois")                   # (1.47.0) objectif atteint
	var nom := str(SAC.OBJETS[objet]["nom"]).to_lower()
	var rare := "" if camps == null else str(camps.call("rarete_texte", ressource, _joueur.global_position))
	_monde.avertir(("Tu %s : %s × %d. %s" % ["ramasses" if RAMASSES.has(espece) else "cueilles", nom, n, rare]).strip_edges(), 3.0 if rare != "" else 2.5)
	_proche = []
	indice = ""
	_recherche = 0.0                                      # cherche tout de suite le suivant


# Replante l'herbe et la forêt autour de ce point (fruits ôtés ou repoussés).
func _replanter(p: Vector3) -> void:
	_herbe.replanter_pres(p)
	_foret.replanter_pres(p)


# Instant du jeu (s, UTC).
func _maintenant() -> float:
	return float(_monde.get_node("Temps").maintenant())


# Commande « cueillir ».
func _cmd_cueillir(m: PackedStringArray) -> String:
	if m.size() == 1 and m[0] == "oublier":
		for c: String in CUEILLIES.places.keys():
			var pl: Array = CUEILLIES.places[c]
			var p := GEO.xz(float(pl[2]), float(pl[3]))
			_replanter(Vector3(p.x, 0.0, p.y))
		CUEILLIES.places.clear()
		return "Toutes les places cueillies repoussent."
	var p := _joueur.global_position
	var liste: Array = _herbe.cueillables_pres(p, 30.0) + _foret.cueillables_pres(p, 30.0)
	var compte := {}
	var plus_pres := INF
	for f: Array in liste:
		compte[f[1]] = int(compte.get(f[1], 0)) + 1
		var q: Vector3 = f[2]
		plus_pres = minf(plus_pres, Vector2(q.x - p.x, q.z - p.z).length())
	var morceaux: Array[String] = []
	for e: String in compte:
		morceaux.append("%s %d" % [e, int(compte[e])])
	if liste.is_empty():
		return "Rien de mûr à cueillir à moins de 30 m (la saison : commande fruits). %d places cueillies en attente de repousse." % CUEILLIES.places.size()
	return "À moins de 30 m : %s ; le plus proche à %.1f m. %d places cueillies en attente de repousse." % [", ".join(morceaux), plus_pres, CUEILLIES.places.size()]
