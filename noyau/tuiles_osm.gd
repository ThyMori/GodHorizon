# Tuiles vectorielles d'OpenStreetMap toutes prêtes (OpenFreeMap, schéma OpenMapTiles, gratuites, sans compte),
# au zoom 14 (≈ 1,7 km de côté chez nous, précision ≈ 0,4 m). Elles donnent d'un coup la mer (polygones
# déjà fermés), les lacs, les rivières, et plus tard forêts, champs, routes et bâtiments. Bien plus sûres
# qu'Overpass (serveurs souvent occupés ou en panne), qui reste le secours de cotes.gd, lacs.gd et rivieres.gd.
# Téléchargées à la demande (4 à la fois au plus, comme le demande OpenFreeMap), gardées telles quelles sur
# le disque (user://osm/14_x_y.pbf : une zone visitée remarche hors ligne), lues dans un fil (mvt.gd).
# États comme les tuiles de relief : 0 = en attente, 1 = prête, 2 = échouée (on passe au secours).
extends Node

const MVT := preload("res://noyau/mvt.gd")              # lecture des tuiles (logique pure)

const SOURCE := "https://tiles.openfreemap.org/planet"  # description du jeu de tuiles (TileJSON) : adresse du jour
const ZOOM := 14                                        # le plus fin servi par OpenFreeMap
const SIMULTANEES := 4                                  # demandes en même temps (règle d'OpenFreeMap)
const DOSSIER := "user://osm/"                          # tuiles gardées (octets bruts : toutes les couches)
const FICHIER_SOURCE := "user://osm/source.cfg"         # dernière adresse des tuiles connue (pour le hors ligne)
const REESSAI := 60.0                                   # une tuile échouée est redemandée 1 min plus tard
const PANNE := 4                                        # 4 échecs de suite : le service est en panne (secours tout de suite)
const COUCHES := ["water", "waterway"]                  # couches lues pour l'instant (les autres restent sur le disque)
const AGENT := "User-Agent: GodHorizon/1.0 (jeu personnel, Godot ; eau et sol réels)"
const GARDEES_MAX := 600                                # tuiles lues gardées en mémoire au plus

enum { ABSENTE, PRETE, ECHOUEE }

var hors_ligne := false                                 # suit la commande « hors_ligne »
var erreur := ""                                        # dernier échec, "" si tout va bien
var en_panne := false                                   # vrai après PANNE échecs de suite (jusqu'à la prochaine réussite)

var _adresse := ""                                      # modèle d'adresse des tuiles ({z}, {x}, {y}), "" tant qu'inconnu
var _source_vue := false                               # adresse du jour déjà demandée dans cette partie
var _source_demandee := false                           # description du jeu de tuiles en cours de demande
var _source_echouee_a := -INF                           # instant (s) du dernier échec de cette description
var _tuiles := {}                                       # Vector2i → couches lues (Dictionary) ou false (échec)
var _echouee_a := {}                                    # Vector2i → instant (s) de l'échec
var _demandees := {}                                    # Vector2i → vrai : en lecture, en attente ou en téléchargement
var _a_telecharger: Array[Vector2i] = []
var _en_cours := {}                                     # HTTPRequest → Vector2i
var _libres: Array[HTTPRequest] = []
var _requete_source := HTTPRequest.new()
var _echecs_de_suite := 0
var _lectures := 0                                      # tuiles en cours de lecture dans un fil
var _finies: Array = []                                 # lectures terminées : [tuile, couches ou null, octets à garder ou vide]
var _verrou := Mutex.new()                              # protège _finies (écrit par les fils)
var _ordre: Array[Vector2i] = []                        # tuiles lues, de la plus ancienne à la plus récente (pour oublier)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var cfg := ConfigFile.new()
	if cfg.load(FICHIER_SOURCE) == OK:
		_adresse = str(cfg.get_value("source", "adresse", ""))   # adresse d'une autre fois (le hors ligne n'en a pas besoin)
	_requete_source.timeout = 20.0
	add_child(_requete_source)
	_requete_source.request_completed.connect(_source_recue)
	for i: int in SIMULTANEES:
		var r := HTTPRequest.new()
		r.timeout = 30.0
		add_child(r)
		r.request_completed.connect(_recue.bind(r))
		_libres.append(r)


## Logique pure : tuile (colonne, ligne) qui contient ce lieu, au zoom 14 (projection des cartes web).
static func tuile(lat: float, lon: float) -> Vector2i:
	var n := float(1 << ZOOM)
	var r := deg_to_rad(clampf(lat, -85.0, 85.0))
	return Vector2i(floori((lon + 180.0) / 360.0 * n), floori((1.0 - log(tan(r) + 1.0 / cos(r)) / PI) * 0.5 * n))


## Logique pure : bornes d'une tuile en (longitude, latitude) : Rect2(ouest, sud, largeur, hauteur).
static func bornes(t: Vector2i) -> Rect2:
	var ouest := _lon(t.x)
	var nord := _lat(t.y)
	var sud := _lat(t.y + 1)
	return Rect2(ouest, sud, _lon(t.x + 1) - ouest, nord - sud)


static func _lon(x: float) -> float:
	return x / float(1 << ZOOM) * 360.0 - 180.0


static func _lat(y: float) -> float:
	return rad_to_deg(atan(sinh(PI * (1.0 - 2.0 * y / float(1 << ZOOM)))))


## Logique pure : point d'une tuile (0 à étendue, y vers le sud) → (longitude, latitude).
static func en_lon_lat(p: Vector2, t: Vector2i, etendue: int) -> Vector2:
	return Vector2(_lon(t.x + p.x / etendue), _lat(t.y + p.y / etendue))


## Tuiles qui couvrent un rectangle (longitude, latitude).
static func tuiles_de(r: Rect2) -> Array[Vector2i]:
	var a := tuile(r.end.y, r.position.x)              # nord-ouest
	var b := tuile(r.position.y, r.end.x)              # sud-est
	var liste: Array[Vector2i] = []
	for y: int in range(a.y, b.y + 1):
		for x: int in range(a.x, b.x + 1):
			liste.append(Vector2i(x, y))
	return liste


## État des tuiles d'un rectangle (longitude, latitude) ; demande celles qui manquent.
## 0 = au moins une en attente, 1 = toutes prêtes, 2 = au moins une échouée (on passe au secours).
func etat_rect(r: Rect2) -> int:
	var attente := false
	for t: Vector2i in tuiles_de(r):
		var e := etat(t)
		if e == ECHOUEE:
			return ECHOUEE
		attente = attente or e == ABSENTE
	return ABSENTE if attente else PRETE


## État d'une tuile ; la demande (disque, sinon Internet) si elle manque.
func etat(t: Vector2i) -> int:
	if _tuiles.has(t):
		if _tuiles[t] is Dictionary:
			return PRETE
		if hors_ligne or en_panne or Time.get_ticks_msec() / 1000.0 - float(_echouee_a.get(t, 0.0)) < REESSAI:
			return ECHOUEE
		_tuiles.erase(t)                               # échec ancien : on réessaie
	if _demandees.has(t):
		return ABSENTE
	var fichier := DOSSIER + "%d_%d_%d.pbf" % [ZOOM, t.x, t.y]
	if FileAccess.file_exists(fichier):                # déjà gardée : lue dans un fil
		_demandees[t] = true
		_lectures += 1
		WorkerThreadPool.add_task(_lire_disque.bind(t, fichier))
		return ABSENTE
	if hors_ligne or en_panne:
		_echouer(t, "hors ligne" if hors_ligne else erreur)
		return ECHOUEE
	_demandees[t] = true
	_a_telecharger.append(t)
	return ABSENTE


## Objets d'une couche dans un rectangle (longitude, latitude), pris dans les tuiles prêtes qui le couvrent :
## [tags, genre, géométrie en (longitude, latitude), bornes de la tuile, id]. Une même rivière ou un même lac
## peut venir en plusieurs morceaux (un par tuile) : chaque morceau ne vaut que dans les bornes de sa tuile.
func objets(r: Rect2, couche: String) -> Array:
	var liste: Array = []
	for t: Vector2i in tuiles_de(r):
		if not (_tuiles.get(t, false) is Dictionary):
			continue
		var couches: Dictionary = _tuiles[t]
		if not couches.has(couche):
			continue
		var c: Dictionary = couches[couche]
		var etendue: int = c["etendue"]
		var b := bornes(t)
		for o: Dictionary in c["objets"]:
			var geometrie: Array = []
			for trace: PackedVector2Array in o["geometrie"]:
				var ll := PackedVector2Array()
				for p: Vector2 in trace:
					ll.append(en_lon_lat(p, t, etendue))
				geometrie.append(ll)
			liste.append([o["tags"], o["genre"], geometrie, b, o["id"]])
	return liste


## Tuiles en attente (pour la commande « reseau »).
func en_attente() -> int:
	return _demandees.size()


## Résumé pour la commande « reseau ».
func detail() -> String:
	var etat_source := "adresse connue" if _adresse != "" else "adresse pas encore connue"
	var texte := "Tuiles OSM (OpenFreeMap) : %s ; %d en mémoire, %d en attente" % [etat_source, _ordre.size(), en_attente()]
	if en_panne:
		texte += " ; EN PANNE (Overpass prend le relais)"
	if erreur != "":
		texte += " ; dernier échec : " + erreur
	return texte


func _process(_delta: float) -> void:
	_ranger_lectures()
	if not _source_vue and not hors_ligne:
		_source_vue = true
		_demander_source()                             # une fois par partie : l'adresse du jour
	if hors_ligne or _a_telecharger.is_empty():
		return
	if _adresse == "":
		_demander_source()                             # adresse inconnue : rien à télécharger sans elle
		return
	while not _a_telecharger.is_empty() and not _libres.is_empty():
		var t: Vector2i = _a_telecharger.pop_front()
		var r: HTTPRequest = _libres.pop_back()
		var adresse := _adresse.replace("{z}", str(ZOOM)).replace("{x}", str(t.x)).replace("{y}", str(t.y))
		if r.request(adresse, PackedStringArray([AGENT])) == OK:
			_en_cours[r] = t
		else:
			_libres.append(r)
			_echouer(t, "demande impossible")


# Description du jeu de tuiles (TileJSON) : donne l'adresse des tuiles du jour (elle change à chaque mise à jour).
func _demander_source() -> void:
	if _source_demandee:
		return
	if Time.get_ticks_msec() / 1000.0 - _source_echouee_a < REESSAI:
		if _adresse == "":
			for t: Vector2i in _a_telecharger:
				_echouer(t, erreur)                    # pas d'adresse : secours en attendant
			_a_telecharger.clear()
		return
	if _requete_source.request(SOURCE, PackedStringArray([AGENT])) == OK:
		_source_demandee = true


func _source_recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	_source_demandee = false
	var json: Variant = JSON.parse_string(corps.get_string_from_utf8()) if resultat == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if json is Dictionary and (json as Dictionary).get("tiles", []) is Array and not ((json as Dictionary)["tiles"] as Array).is_empty():
		_adresse = str(((json as Dictionary)["tiles"] as Array)[0])
		var cfg := ConfigFile.new()
		cfg.set_value("source", "adresse", _adresse)
		cfg.save(FICHIER_SOURCE)
		return
	_source_echouee_a = Time.get_ticks_msec() / 1000.0
	erreur = "OpenFreeMap ne répond pas (code %d / %d)" % [resultat, code]
	_compter_echec()


func _recue(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray, r: HTTPRequest) -> void:
	var t: Vector2i = _en_cours[r]
	_en_cours.erase(r)
	_libres.append(r)
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_echouer(t, "OpenFreeMap : %s" % ("pas de réseau (code %d)" % resultat if resultat != HTTPRequest.RESULT_SUCCESS else "répond %d" % code))
		_compter_echec()
		return
	_echecs_de_suite = 0
	en_panne = false
	_lectures += 1
	WorkerThreadPool.add_task(_lire_recue.bind(t, corps))


func _compter_echec() -> void:
	_echecs_de_suite += 1
	if _echecs_de_suite >= PANNE:
		en_panne = true                                # secours tout de suite pour la suite
		for t: Vector2i in _a_telecharger:
			_echouer(t, erreur)
		_a_telecharger.clear()


# (Fil) Lecture d'une tuile gardée.
func _lire_disque(t: Vector2i, fichier: String) -> void:
	var octets := FileAccess.get_file_as_bytes(fichier)
	_finir_lecture(t, MVT.lire(octets, PackedStringArray(COUCHES)) if not octets.is_empty() else null, PackedByteArray())


# (Fil) Lecture d'une tuile téléchargée (gardée ensuite sur le disque si elle se lit).
func _lire_recue(t: Vector2i, octets: PackedByteArray) -> void:
	_finir_lecture(t, MVT.lire(octets, PackedStringArray(COUCHES)), octets)


func _finir_lecture(t: Vector2i, couches: Variant, octets: PackedByteArray) -> void:
	_verrou.lock()
	_finies.append([t, couches, octets])
	_verrou.unlock()


# Range les tuiles lues par les fils (à chaque image).
func _ranger_lectures() -> void:
	_verrou.lock()
	var finies := _finies
	_finies = []
	_verrou.unlock()
	for f: Array in finies:
		_lectures -= 1
		var t: Vector2i = f[0]
		_demandees.erase(t)
		if not (f[1] is Dictionary):
			_echouer(t, "tuile illisible")
			continue
		_tuiles[t] = f[1]
		_ordre.append(t)
		var octets: PackedByteArray = f[2]
		if not octets.is_empty():
			var fichier := FileAccess.open(DOSSIER + "%d_%d_%d.pbf" % [ZOOM, t.x, t.y], FileAccess.WRITE)
			if fichier != null:
				fichier.store_buffer(octets)
	while _ordre.size() > GARDEES_MAX:                 # trop de tuiles en mémoire : les plus anciennes (relues du disque au besoin)
		_tuiles.erase(_ordre.pop_front())


func _echouer(t: Vector2i, cause: String) -> void:
	_demandees.erase(t)
	_tuiles[t] = false
	_echouee_a[t] = Time.get_ticks_msec() / 1000.0
	if cause != "":
		erreur = cause


## Pour la commande « hors_ligne » : réseau revenu, on oublie les échecs.
func oublier_echecs() -> void:
	en_panne = false
	_echecs_de_suite = 0
	_source_echouee_a = -INF
	for t: Vector2i in _tuiles.keys():
		if not (_tuiles[t] is Dictionary):
			_tuiles.erase(t)
