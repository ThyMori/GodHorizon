# Base commune des données d'OpenStreetMap par cases de 0,05° autour du personnage (rivières… ; le trait
# de côte et les lacs, plus anciens, ont leur propre version). Source principale : les tuiles vectorielles
# (tuiles_osm.gd) si le système écrit _zone_tuiles et _traiter_tuiles ; secours : Overpass.
# Elle s'occupe de tout ce qui touche au réseau : une seule demande pour toutes les cases manquantes,
# 3 serveurs essayés tour à tour, demandes deux fois plus petites après un refus, nouvel essai
# 10 s à 2 min plus tard, rien demandé hors ligne. Chaque système hérite d'elle et écrit :
#   _requete_overpass(boite) : le texte de la demande pour cette boîte ;
#   _lire(texte) : ce qu'il retient de la réponse (null si la réponse est refusée) ;
#   _traiter(k, donnees) : la carte de la case k d'après ces données (puis _marquer_prete(k)) ;
#   _charger(k) : relit la case gardée sur le disque (vrai si elle y était) ;
#   ou bien (1.48.3, sans gel de l'image) _lit_en_fil() vrai, _relire(k, boite) dans un fil puis _ranger(k, lu) ;
#   _avancer() : appelée à chaque image (calculs en cours) ;
#   _zone_tuiles(k) et _traiter_tuiles(k, zone) : la même chose depuis les tuiles vectorielles.
extends Node

const COTES := preload("res://noyau/cotes.gd")           # serveurs Overpass et lecture des refus

signal case_prete(k: Vector2i)                         # une case vient d'arriver : sol à refaire

const CASE := 0.05                                     # côté d'une case (degrés), comme cotes.gd
const RELANCE := 10.0                                  # après un échec : nouvel essai 10 s plus tard, puis 20, 40…
const RELANCE_MAX := 120.0                             # … jamais plus de 2 minutes
const ENTRE_DEUX := 1.0                                # 1 s entre deux demandes
const LOT_MAX := 25                                    # cases au plus dans une même demande

enum { ATTENTE, PRETE, ABSENTE }                       # mêmes numéros que les tuiles : 0 attendue, 1 prête, 2 inconnue

var lieu := Vector2.ZERO                               # lieu du personnage (latitude, longitude), réglé par le monde
var hors_ligne := false                                # suit la commande « hors_ligne »
var erreur := ""                                       # dernier échec, "" si tout va bien
var agent := "User-Agent: GodHorizon (jeu personnel, Godot)"   # présenté à Overpass (sans donnée personnelle)

var _etats := {}                                       # Vector2i → ATTENTE, PRETE ou ABSENTE
var _occupees := {}                                    # Vector2i → vrai : réponse reçue, carte en calcul
var _echecs := {}                                      # Vector2i → instant (s) du prochain essai permis
var _essais := {}                                      # Vector2i → échecs de suite
var _requete := HTTPRequest.new()
var _demandees: Array[Vector2i] = []                   # cases du téléchargement en cours
var _derniere_demande := -INF                          # instant (s) de la dernière demande
var _serveur := 0                                      # serveur Overpass essayé
var _lot := LOT_MAX                                    # cases par demande (÷ 2 après un refus)
var _attend_tuiles := {}                               # Vector2i → vrai : ses tuiles vectorielles arrivent (Overpass pas demandé)
var _lectures := {}                                    # (1.48.3) Vector2i → [tâche, boîte] : case relue du disque dans un fil
@onready var _osm: Node = get_node_or_null("../TuilesOsm")   # tuiles vectorielles OSM, ou null


func _ready() -> void:
	_requete.timeout = 90.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)


static func cle(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE), floori(lon / CASE))


## Rectangle d'une case en (longitude, latitude) : ouest, sud, largeur, hauteur.
static func rect(k: Vector2i) -> Rect2:
	return Rect2(k.y * CASE, k.x * CASE, CASE, CASE)


# Cases à garder autour du personnage, de chaque côté (plus près des pôles, les cases sont plus étroites).
func _rayon() -> int:
	return 1 if absf(lieu.x) < 60.0 else 2


## État de la carte d'un lieu : 0 = attendue (on patiente), 1 = prête, 2 = inconnue (on fait sans).
func etat_point(lat: float, lon: float) -> int:
	return int(_etats.get(cle(lat, lon), ABSENTE))


## Nombre de cases autour du personnage pas encore prêtes.
func en_chargement() -> int:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var n := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			if _etats.get(c + Vector2i(dy, dx), ATTENTE) != PRETE:
				n += 1
	return n


func _process(_delta: float) -> void:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			_occuper(c + Vector2i(dy, dx))
	_ranger_lectures()
	_avancer()
	_par_tuiles(c, r)
	_telecharger(c, r)


# Première rencontre d'une case : gardée sur le disque, sinon à télécharger.
func _occuper(k: Vector2i) -> void:
	if _etats.has(k):
		return
	if _lit_en_fil():                                  # (1.48.3) relue dans un fil : l'image ne gèle plus
		var boite: Array = []                          # le fil y dépose ce qu'il a lu
		_etats[k] = ATTENTE                            # le sol patiente le temps de la lecture
		_lectures[k] = [WorkerThreadPool.add_task(_relire.bind(k, boite), false, "Case relue"), boite]
		return
	if _charger(k):
		_etats[k] = PRETE
		return
	_etats[k] = ATTENTE                                # tuiles vectorielles, sinon Overpass (hors ligne : voir _par_tuiles)


# (1.48.3) Lectures du disque finies : rangées (case prête), sinon la case suit le chemin normal (tuiles, Overpass).
func _ranger_lectures() -> void:
	for k: Vector2i in _lectures.keys():
		var l: Array = _lectures[k]
		if not WorkerThreadPool.is_task_completed(int(l[0])):
			continue                                   # encore en lecture
		WorkerThreadPool.wait_for_task_completion(int(l[0]))
		_lectures.erase(k)
		var boite: Array = l[1]
		if not boite.is_empty() and _ranger(k, boite[0]):
			_etats[k] = PRETE                          # comme une case relue avant 1.48.3 (le sol l'attendait)


func _exit_tree() -> void:
	for k: Vector2i in _lectures:
		WorkerThreadPool.wait_for_task_completion(int(_lectures[k][0]))   # aucun fil ne lit plus en quittant
	_lectures.clear()


# Toutes les cases manquantes autour du personnage en une demande (moins après un refus).
func _telecharger(c: Vector2i, r: int) -> void:
	if hors_ligne or not _demandees.is_empty():
		return
	var maintenant := Time.get_ticks_msec() / 1000.0
	if maintenant - _derniere_demande < ENTRE_DEUX:
		return
	var choix: Array[Vector2i] = []
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, PRETE) == PRETE or _occupees.has(k) or _attend_tuiles.has(k) or _lectures.has(k):
				continue                               # déjà là, ou en cours de calcul
			if maintenant < float(_echecs.get(k, -INF)):
				continue                               # échec récent : on attend son tour
			choix.append(k)
	if choix.is_empty():
		return
	choix.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	choix = choix.slice(0, _lot)                       # les plus proches d'abord
	var boite_rect := rect(choix[0])
	for k: Vector2i in choix:
		boite_rect = boite_rect.merge(rect(k))        # une boîte pour toutes les cases
	var boite := "(%.4f,%.4f,%.4f,%.4f)" % [boite_rect.position.y, boite_rect.position.x, boite_rect.end.y, boite_rect.end.x]   # sud, ouest, nord, est
	var entetes := PackedStringArray(["Content-Type: application/x-www-form-urlencoded", agent])
	_derniere_demande = maintenant
	if _requete.request(COTES.SERVEURS[_serveur], entetes, HTTPClient.METHOD_POST, "data=" + _requete_overpass(boite).uri_encode()) == OK:
		_demandees = choix
	else:
		for k: Vector2i in choix:
			_echec(k, "demande impossible")


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var cases := _demandees
	_demandees = []
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_serveur = (_serveur + 1) % COTES.SERVEURS.size()   # l'autre serveur la prochaine fois
		for k: Vector2i in cases:
			_echec(k, "pas de réseau (code %d)" % resultat if resultat != HTTPRequest.RESULT_SUCCESS else "Overpass répond %d" % code)
		return
	var texte := corps.get_string_from_utf8()
	var donnees: Variant = _lire(texte)
	if donnees == null:
		_serveur = (_serveur + 1) % COTES.SERVEURS.size()
		if not COTES.panne_du_serveur(texte):
			_lot = maxi(1, cases.size() / 2)           # demande trop lourde : la suivante deux fois plus petite
		for k: Vector2i in cases:
			_echec(k, "Overpass : " + COTES.cause_refus(texte))
		return
	for k: Vector2i in cases:
		_occupees[k] = true
		_traiter(k, donnees)                           # chaque case prend sa part des mêmes données
		_essais.erase(k)
	_lot = mini(LOT_MAX, _lot * 2)
	erreur = ""


## Une case est prête (carte calculée) : le sol en tiendra compte.
func _marquer_prete(k: Vector2i) -> void:
	_occupees.erase(k)
	_etats[k] = PRETE
	case_prete.emit(k)


func _echec(k: Vector2i, cause: String) -> void:
	erreur = cause
	_occupees.erase(k)
	var n: int = int(_essais.get(k, 0)) + 1
	_essais[k] = n
	_echecs[k] = Time.get_ticks_msec() / 1000.0 + minf(RELANCE_MAX, RELANCE * pow(2.0, n - 1))   # 10, 20, 40, 80, 120 s
	if _etats.get(k, ABSENTE) == ATTENTE:
		_etats[k] = ABSENTE                            # le sol n'attend plus : il fait sans en attendant


# Source principale : tuiles en route → on patiente (pas d'Overpass) ; prêtes → la case en est faite ;
# échouées → Overpass (secours), ou rien de connu hors ligne.
func _par_tuiles(c: Vector2i, r: int) -> void:
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _etats.get(k, PRETE) == PRETE or _occupees.has(k) or k in _demandees or _lectures.has(k):
				continue
			var zone := _zone_tuiles(k)
			var e: int = 2 if _osm == null or zone.size == Vector2.ZERO else _osm.etat_rect(zone)
			if e == 0:
				_attend_tuiles[k] = true
				continue
			_attend_tuiles.erase(k)
			if e == 1:
				_occupees[k] = true
				_etats[k] = ATTENTE
				_traiter_tuiles(k, zone)
			elif hors_ligne and _etats.get(k, PRETE) == ATTENTE:
				_etats[k] = ABSENTE                    # hors ligne, rien de gardé : on fait sans


# --- À écrire par chaque système ---

func _zone_tuiles(_k: Vector2i) -> Rect2:
	return Rect2()                                     # vide : pas de tuiles vectorielles pour ce système


func _traiter_tuiles(k: Vector2i, _zone: Rect2) -> void:
	_echec(k, "rien à faire")



func _requete_overpass(_boite: String) -> String:
	return ""


func _lire(_texte: String) -> Variant:
	return null


func _traiter(k: Vector2i, _donnees: Variant) -> void:
	_echec(k, "rien à faire")


func _charger(_k: Vector2i) -> bool:
	return false


# (1.48.3) Vrai si le système relit ses cases dans un fil (_relire puis _ranger) au lieu de _charger.
func _lit_en_fil() -> bool:
	return false


# (1.48.3, fil) Lit la case k gardée sur le disque ; dépose dans « boite » ce qu'il faut à _ranger (rien si absente).
# Ne touche à rien du jeu.
func _relire(_k: Vector2i, _boite: Array) -> void:
	pass


# (1.48.3, fil principal) Range ce que _relire a lu ; vrai si la case est prête.
func _ranger(_k: Vector2i, _lu: Variant) -> bool:
	return false


func _avancer() -> void:
	pass
