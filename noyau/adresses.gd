# Adresses (1.48.0) : noms des rues et numéros des maisons, lus dans les tuiles vectorielles OpenStreetMap déjà
# gardées sur le disque (couches « transportation_name » : nom de chaque rue, et « housenumber » : numéro de
# chaque adresse, au zoom 14 d'OpenMapTiles). Rien de nouveau à télécharger.
# - « ici » : l'adresse la plus proche du personnage (« 12, rue Victor-Hugo »), revue deux fois par seconde,
#   affichée dans la ligne du bas (interface/ecran.gd).
# - « autour » + « numeros_dans » : numéros posés dans un bâtiment (plaques près des portes, monde/plaques.gd).
# Le numéro d'OpenMapTiles ne dit pas sa rue : on lui donne la rue nommée la plus proche.
# Tuiles lues dans un fil, gardées en latitude / longitude (la téléportation ne les rend pas fausses).
extends Node

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const MVT := preload("res://noyau/mvt.gd")                # lecture des tuiles vectorielles
const TUILES_OSM := preload("res://noyau/tuiles_osm.gd")  # numéros, bornes et fichiers des tuiles

const RUE_MAX := 40.0                                     # une rue compte à moins de 40 m du personnage
const NUMERO_MAX := 25.0                                  # un numéro compte à moins de 25 m
const RUE_DU_NUMERO_MAX := 60.0                           # rue d'un numéro : la rue nommée à moins de 60 m
const GARDEES_MAX := 40                                   # tuiles gardées en mémoire au plus

## Adresse la plus proche du personnage (« 12, rue Victor-Hugo », « rue Victor-Hugo »), "" si aucune.
var ici := ""

var _tuiles_osm: Node                                     # les tuiles vectorielles (état, téléchargement)
var _joueur: Node3D                                       # le personnage
var _tuiles := {}                                         # Vector2i → {"rues": [...], "numeros": [...]}, ou numéro de tâche
var _boites := {}                                         # Vector2i → tableau où le fil range son résultat
var _ordre: Array[Vector2i] = []                          # tuiles lues, de la plus ancienne à la plus récente
var _attente := 0.0                                       # secondes avant la prochaine recherche


func _ready() -> void:
	_tuiles_osm = get_parent().get_node("TuilesOsm")
	_joueur = get_parent().get_node("Joueur")
	get_parent().get_node("Interface/Console").ajouter("adresse",
		"adresse : rue et numéro les plus proches, et ce que les tuiles OSM en savent ici", _cmd_adresse)


# --- Logique pure (sans accès au jeu) ---

## Rues et numéros d'une tuile déjà décodée, en latitude / longitude :
## {"rues": [[nom, PackedVector2Array (lat, lon)]…], "numeros": [[texte, Vector2 (lat, lon)]…]}.
static func lire_adresses(couches: Dictionary, t: Vector2i) -> Dictionary:
	var rues: Array = []
	var numeros: Array = []
	if couches.has("transportation_name"):
		var c: Dictionary = couches["transportation_name"]
		var et: int = c["etendue"]
		for o: Dictionary in c["objets"]:
			var tags: Dictionary = o["tags"]
			var nom := str(tags.get("name", ""))
			if nom == "":
				nom = str(tags.get("ref", ""))           # route sans nom : son numéro (D 211…)
			if nom == "" or int(o["genre"]) != MVT.LIGNE:
				continue
			for trace: PackedVector2Array in o["geometrie"]:
				var ll := PackedVector2Array()
				for q: Vector2 in trace:
					var p := TUILES_OSM.en_lon_lat(q, t, et)   # (longitude, latitude)
					ll.append(Vector2(p.y, p.x))          # rangé en (latitude, longitude), comme le reste du jeu
				rues.append([nom, ll])
	if couches.has("housenumber"):
		var c: Dictionary = couches["housenumber"]
		var et: int = c["etendue"]
		for o: Dictionary in c["objets"]:
			var texte := str((o["tags"] as Dictionary).get("housenumber", ""))
			if texte == "":
				continue
			for trace: PackedVector2Array in o["geometrie"]:
				for q: Vector2 in trace:
					var p := TUILES_OSM.en_lon_lat(q, t, et)
					numeros.append([texte, Vector2(p.y, p.x)])
	return {"rues": rues, "numeros": numeros}


## Point (lat, lon) → mètres (est, sud) autour de « centre » : assez juste sur quelques centaines de mètres.
static func en_metres(ll: Vector2, centre: Vector2) -> Vector2:
	var cos_lat := cos(deg_to_rad(centre.x))
	return Vector2((ll.y - centre.y) * GEO.METRES_PAR_DEGRE * cos_lat, (centre.x - ll.x) * GEO.METRES_PAR_DEGRE)


## Rue nommée la plus proche d'un point (lat, lon) : [nom, distance en m], ou ["", INF] au-delà de « portee ».
static func rue_proche(rues: Array, ll: Vector2, portee: float) -> Array:
	var meilleur := ""
	var d_min := portee
	var marge := portee / GEO.METRES_PAR_DEGRE * 3.0      # boîte rapide (en degrés, large aux hautes latitudes)
	for r: Array in rues:
		var trace: PackedVector2Array = r[1]
		for i in trace.size() - 1:
			var a := trace[i]
			var b := trace[i + 1]
			if minf(a.x, b.x) > ll.x + marge or maxf(a.x, b.x) < ll.x - marge or minf(a.y, b.y) > ll.y + marge or maxf(a.y, b.y) < ll.y - marge:
				continue                                  # tronçon loin : sauté sans calcul
			var q := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, en_metres(a, ll), en_metres(b, ll))
			if q.length() < d_min:
				d_min = q.length()
				meilleur = str(r[0])
	return [meilleur, d_min if meilleur != "" else INF]


## Adresse lisible au point (lat, lon). On préfère un numéro de la rue où l'on est ; sinon la rue seule ;
## sans rue nommée tout près, le numéro le plus proche avec sa rue.
static func adresse(rues: Array, numeros: Array, ll: Vector2) -> String:
	var rue: String = rue_proche(rues, ll, RUE_MAX)[0]
	var proches: Array = []                               # [distance, texte, position] des numéros à portée
	for n: Array in numeros:
		var d := en_metres(n[1] as Vector2, ll).length()
		if d <= NUMERO_MAX:
			proches.append([d, str(n[0]), n[1]])
	proches.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))   # plus proches d'abord
	for n: Array in proches:
		var sa_rue: String = rue_proche(rues, n[2] as Vector2, RUE_DU_NUMERO_MAX)[0]
		if rue == "" and sa_rue != "":
			return "%s, %s" % [n[1], sa_rue]              # pas de rue tout près : le numéro et sa rue
		if sa_rue == rue and rue != "":
			return "%s, %s" % [n[1], rue]                 # un numéro de la rue où l'on est
	return rue


## Numéros posés dans un contour ; contour et numéros en mètres du monde (x, z) : numéros = [[texte, Vector2]…].
static func numeros_dans(numeros: Array, contour: PackedVector2Array) -> PackedStringArray:
	var boite := Rect2(contour[0], Vector2.ZERO)
	for q: Vector2 in contour:
		boite = boite.expand(q)
	var trouves := PackedStringArray()
	for n: Array in numeros:
		var p: Vector2 = n[1]
		if boite.has_point(p) and Geometry2D.is_point_in_polygon(p, contour) and not trouves.has(str(n[0])):
			trouves.append(str(n[0]))                    # un même numéro n'est écrit qu'une fois
	return trouves


# --- Lecture des tuiles ---

## Rues et numéros des tuiles prêtes autour d'un point (lat, lon), sur « r » mètres ; lance la lecture des autres.
func autour(ll: Vector2, r: float) -> Dictionary:
	var dl := r / GEO.METRES_PAR_DEGRE                    # rayon en degrés de latitude
	var dg := dl / maxf(0.05, cos(deg_to_rad(ll.x)))      # en degrés de longitude
	var rect := Rect2(ll.y - dg, ll.x - dl, 2.0 * dg, 2.0 * dl)   # (longitude, latitude), comme tuiles_osm
	var rues: Array = []
	var numeros: Array = []
	for t: Vector2i in TUILES_OSM.tuiles_de(rect):
		if _lue(t):
			var d: Dictionary = _tuiles[t]
			rues.append_array(d["rues"])
			numeros.append_array(d["numeros"])
	return {"rues": rues, "numeros": numeros}


# Vrai si la tuile est lue ; lance sa lecture si elle est gardée sur le disque.
func _lue(t: Vector2i) -> bool:
	if _tuiles.has(t):
		return _tuiles[t] is Dictionary                   # sinon : lecture en cours (numéro de tâche)
	var e: int = _tuiles_osm.etat(t)                      # 0 en route, 1 gardée, 2 introuvable
	if e != 1:
		return false                                      # en route, ou introuvable : rien ici pour l'instant (redemandée plus tard)
	var fichier := TUILES_OSM.DOSSIER + "%d_%d_%d.pbf" % [TUILES_OSM.ZOOM, t.x, t.y]
	var boite: Array = []
	_boites[t] = boite
	_tuiles[t] = WorkerThreadPool.add_task(_tache_lire.bind(t, fichier, boite))
	return false


# (Fil) Rues et numéros d'une tuile.
static func _tache_lire(t: Vector2i, fichier: String, boite: Array) -> void:
	var octets := FileAccess.get_file_as_bytes(fichier)
	if octets.is_empty():
		boite.append({"rues": [], "numeros": []})
		return
	boite.append(lire_adresses(MVT.lire(octets, PackedStringArray(["transportation_name", "housenumber"])), t))


func _process(delta: float) -> void:
	for t: Vector2i in _boites.keys():                    # lectures finies : rangées
		var tache: int = _tuiles[t]
		if not WorkerThreadPool.is_task_completed(tache):
			continue
		WorkerThreadPool.wait_for_task_completion(tache)
		var boite: Array = _boites[t]
		_tuiles[t] = boite[0] if not boite.is_empty() else {"rues": [], "numeros": []}
		_boites.erase(t)
		_ordre.append(t)
		if _ordre.size() > GARDEES_MAX:                   # on oublie la plus ancienne (relue du disque au besoin)
			var vieille: Vector2i = _ordre.pop_front()
			if _tuiles.get(vieille) is Dictionary:
				_tuiles.erase(vieille)
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = 0.5                                        # deux fois par seconde suffit
	if _joueur.get("gele"):
		ici = ""                                          # pendant le chargement : rien
		return
	var ll := GEO.lat_lon(_joueur.global_position.x, _joueur.global_position.z)
	var d := autour(ll, RUE_DU_NUMERO_MAX + NUMERO_MAX)
	ici = adresse(d["rues"], d["numeros"], ll)


func _exit_tree() -> void:
	for t: Vector2i in _boites.keys():
		WorkerThreadPool.wait_for_task_completion(int(_tuiles[t]))   # aucun fil ne travaille encore en quittant


# « adresse ».
func _cmd_adresse(_mots: PackedStringArray) -> String:
	var ll := GEO.lat_lon(_joueur.global_position.x, _joueur.global_position.z)
	var d := autour(ll, 200.0)
	var rues: Array = d["rues"]
	var numeros: Array = d["numeros"]
	var rue: Array = rue_proche(rues, ll, 200.0)
	var texte := "Adresse : " + (ici if ici != "" else "aucune à moins de %d m" % roundi(RUE_MAX))
	if str(rue[0]) != "":
		texte += "\nRue nommée la plus proche : %s, à %d m." % [rue[0], roundi(float(rue[1]))]
	texte += "\nAutour (200 m) : %d tronçons de rues nommées, %d numéros (tuiles OpenStreetMap)." % [rues.size(), numeros.size()]
	return texte
