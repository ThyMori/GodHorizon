# Lacs, étangs et réservoirs réels : leurs vrais contours d'OpenStreetMap (service Overpass, gratuit,
# sans compte), par cases de 0,05° autour du personnage, comme le trait de côte (cotes.gd).
# Chaque case devient une carte de 512 × 512 points (environ 10 m) : 0 = pas de lac, sinon le numéro
# du lac le plus proche (dans le lac ou à moins de 25 m), et la distance au bord du lac (m, négative
# hors de l'eau), lue en douceur entre deux points : le bord de l'eau suit le contour, pas la grille.
# Chaque lac a son niveau d'eau (mètres), le même partout sur le lac.
# Niveau d'un lac : la médiane du relief réel (tuiles zoom 13) sur sa surface (les données de relief
# ont une surface plate sur les lacs), retenu une fois pour toutes par lac (user://lacs/niveaux.cfg),
# pour qu'un grand lac partagé entre plusieurs cases ait partout le même niveau.
# Tout est gardé sur le disque (user://lacs) pour le hors ligne. Les rivières (eau qui coule) viendront
# à part : les surfaces « river », « canal »… sont laissées de côté ici.
# Sans réponse d'Overpass (réseau, serveur occupé) : pas de lac dans la case, nouvel essai plus tard.
extends Node

const TRAIT := preload("res://noyau/trait_de_cote.gd")   # peinture pair-impair d'anneaux (logique pure)
const COTES := preload("res://noyau/cotes.gd")           # mêmes cases, même lecture des refus d'Overpass
const GEO := preload("res://noyau/geo.gd")               # mètres ↔ latitude / longitude

signal case_prete(k: Vector2i)                         # une case vient d'arriver : sol à refaire

const CASE := 0.05                                     # côté d'une case (degrés), comme cotes.gd
const PIXELS := 512                                    # points par côté de la carte d'une case (≈ 10 m)
const DOSSIER := "user://lacs/"                        # cartes gardées
const VERSION := "v2"                                  # change si le calcul change (tout est refait) ; v2 : berges
const FICHIER_NIVEAUX := "user://lacs/niveaux.cfg"     # niveau retenu de chaque lac (par identifiant OSM)
const RELANCE := 10.0                                  # après un échec : nouvel essai 10 s plus tard, puis 20, 40…
const RELANCE_MAX := 120.0                             # … jamais plus de 2 minutes
const ENTRE_DEUX := 1.0                                # 1 s entre deux demandes
const LOT_MAX := 25                                    # cases au plus dans une même demande
const ATTENTE_NIVEAU := 20.0                           # on attend le relief 20 s au plus pour le niveau d'un lac
const PROFONDEUR_MAX := 4.0                            # fond creusé de 4 m au plus sous l'eau (greybox ; forme dans altitude.sol_eau)
const PROFONDEUR_PAR_METRE := 0.25                     # le fond descend de 25 cm par mètre depuis le bord
const MARGE := 25.0                                    # berges : chaque point à moins de 25 m d'un lac connaît ce lac
const AGENT := "User-Agent: GodHorizon (jeu personnel, Godot ; lacs par cases)"
# Surfaces d'eau dormante : natural=water (sauf eau qui coule) et réservoirs.
const FILTRE := "[\"water\"!~\"^(river|canal|stream|ditch|drain|riverbank|fish_pass|moat|wastewater|stream_pool|rapids)$\"]"

enum { ATTENTE, PRETE, ABSENTE }                       # mêmes numéros que les tuiles : 0 attendue, 1 prête, 2 inconnue

var lieu := Vector2.ZERO                               # lieu du personnage (latitude, longitude), réglé par le monde
var hors_ligne := false                                # suit la commande « hors_ligne »
var erreur := ""                                       # dernier échec, "" si tout va bien

var _cartes := {}                                      # Vector2i → Image L8 (numéro du lac + 1, 0 = rien)
var _dedans := {}                                      # Vector2i → PackedFloat32Array : distance au bord (m, + dans le lac)
var _niveaux_case := {}                                # Vector2i → PackedFloat32Array : niveau de chaque lac de la case
var _etats := {}                                       # Vector2i → ATTENTE, PRETE ou ABSENTE
var _echecs := {}                                      # Vector2i → instant (s) du prochain essai permis
var _essais := {}                                      # Vector2i → échecs de suite
var _taches := {}                                      # Vector2i → [numéro de tâche, boîte du résultat, lacs]
var _a_niveler := {}                                   # Vector2i → [image, lacs, instant du début] : niveaux à calculer
var _niveaux := ConfigFile.new()                       # niveau retenu par lac (identifiant OSM → mètres)
var _requete := HTTPRequest.new()
var _demandees: Array[Vector2i] = []                   # cases du téléchargement en cours
var _demandee_a := 0.0                                 # instant (s) du début de ce téléchargement
var _derniere_demande := -INF                          # instant (s) de la dernière demande
var _serveur := 0                                      # serveur Overpass essayé
var _lot := LOT_MAX                                    # cases par demande (÷ 2 après un refus)
@onready var _tuiles: Node = get_node_or_null("../Tuiles")   # relief réel (niveau des lacs)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_niveaux.load(FICHIER_NIVEAUX)                     # absent la 1re fois : vide
	_requete.timeout = 90.0
	add_child(_requete)
	_requete.request_completed.connect(_recue)


static func cle(lat: float, lon: float) -> Vector2i:
	return Vector2i(floori(lat / CASE), floori(lon / CASE))


# Rectangle d'une case en (longitude, latitude) : ouest, sud, largeur, hauteur.
static func _rect(k: Vector2i) -> Rect2:
	return Rect2(k.y * CASE, k.x * CASE, CASE, CASE)


# Cases à garder autour du personnage, de chaque côté (comme le trait de côte).
func _rayon() -> int:
	return 1 if absf(lieu.x) < 60.0 else 2


## Lac près d'un point : Vector2(niveau, dedans) ; niveau NAN loin de tout lac (ou pas de carte).
## « dedans » > 0 dans l'eau (mètres jusqu'au bord), < 0 sur la berge.
func eau(lat: float, lon: float) -> Vector2:
	var k := cle(lat, lon)
	if _etats.get(k, ABSENTE) != PRETE:
		return Vector2(NAN, -INF)
	var carte: Image = _cartes[k]
	var fx := (lon - k.y * CASE) / CASE * PIXELS - 0.5    # position dans la carte (en points, centres à .0)
	var fy := ((k.x + 1) * CASE - lat) / CASE * PIXELS - 0.5   # ligne 0 au nord
	var i := roundi(carte.get_pixel(clampi(roundi(fx), 0, PIXELS - 1), clampi(roundi(fy), 0, PIXELS - 1)).r * 255.0) - 1   # lac le plus proche
	var niveaux: PackedFloat32Array = _niveaux_case[k]
	if i < 0 or i >= niveaux.size() or is_nan(niveaux[i]):
		return Vector2(NAN, -INF)
	var d: PackedFloat32Array = _dedans[k]
	var x0 := clampi(floori(fx), 0, PIXELS - 2)        # les 4 points qui entourent le lieu
	var y0 := clampi(floori(fy), 0, PIXELS - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)
	var ty := clampf(fy - y0, 0.0, 1.0)
	var haut := lerpf(d[y0 * PIXELS + x0], d[y0 * PIXELS + x0 + 1], tx)
	var bas := lerpf(d[(y0 + 1) * PIXELS + x0], d[(y0 + 1) * PIXELS + x0 + 1], tx)
	return Vector2(niveaux[i], lerpf(haut, bas, ty))   # distance au bord lue en douceur


## Niveau de l'eau du lac en ce point (mètres), ou NAN s'il n'y a pas de lac (ou pas de carte).
func niveau(lat: float, lon: float) -> float:
	var e := eau(lat, lon)
	return e.x if e.y > 0.0 else NAN


## Lac près d'un point du monde (x, z en mètres) : Vector2(niveau, dedans).
func eau_en(x: float, z: float) -> Vector2:
	var ll := GEO.lat_lon(x, z)
	return eau(ll.x, ll.y)


## Niveau du lac en un point du monde (x, z en mètres), ou NAN.
func niveau_en(x: float, z: float) -> float:
	var ll := GEO.lat_lon(x, z)
	return niveau(ll.x, ll.y)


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


## Résumé pour la commande « reseau ».
func detail() -> String:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var lacs := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var k := c + Vector2i(dy, dx)
			if _niveaux_case.has(k):
				lacs += (_niveaux_case[k] as PackedFloat32Array).size()
	var n := en_chargement()
	var texte := "Lacs : %s ; %d lac(s) autour de toi" % ["tout est là" if n == 0 else "%d case(s) pas encore chargée(s)" % n, lacs]
	if erreur != "":
		texte += " ; dernier échec : " + erreur
	return texte


func _process(_delta: float) -> void:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			_occuper(c + Vector2i(dy, dx))
	_suivre_taches()
	for k: Vector2i in _a_niveler.keys():
		_niveler(k)
	_telecharger(c, r)


# Première rencontre d'une case : carte gardée sur le disque, sinon à télécharger.
func _occuper(k: Vector2i) -> void:
	if _etats.has(k):
		return
	var f := FileAccess.open(DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y], FileAccess.READ)
	if f != null:
		var donnees: Variant = f.get_var()             # [niveaux, carte compressée, distances au bord compressées]
		if donnees is Array and (donnees as Array).size() == 3:
			var d: Array = donnees
			var octets: PackedByteArray = (d[1] as PackedByteArray).decompress(PIXELS * PIXELS, FileAccess.COMPRESSION_ZSTD)
			var distances: PackedByteArray = (d[2] as PackedByteArray).decompress(PIXELS * PIXELS * 4, FileAccess.COMPRESSION_ZSTD)
			if octets.size() == PIXELS * PIXELS and distances.size() == PIXELS * PIXELS * 4:
				_cartes[k] = Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_L8, octets)
				_dedans[k] = distances.to_float32_array()
				_niveaux_case[k] = d[0] as PackedFloat32Array
				_etats[k] = PRETE
				return
	_etats[k] = ABSENTE if hors_ligne else ATTENTE   # hors ligne : pas de lac connu ici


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
			if _etats.get(k, PRETE) == PRETE or _taches.has(k) or _a_niveler.has(k):
				continue                               # déjà là, ou en cours de calcul
			if maintenant < float(_echecs.get(k, -INF)):
				continue                               # échec récent : on attend son tour
			choix.append(k)
	if choix.is_empty():
		return
	choix.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	choix = choix.slice(0, _lot)
	var boite_rect := _rect(choix[0])
	for k: Vector2i in choix:
		boite_rect = boite_rect.merge(_rect(k))       # une boîte pour toutes les cases
	var boite := "(%.4f,%.4f,%.4f,%.4f)" % [boite_rect.position.y, boite_rect.position.x, boite_rect.end.y, boite_rect.end.x]   # sud, ouest, nord, est
	var requete := "[out:json][timeout:90];(way[\"natural\"=\"water\"]%s%s;relation[\"natural\"=\"water\"]%s%s;way[\"landuse\"=\"reservoir\"]%s;);out geom;" % [FILTRE, boite, FILTRE, boite, boite]
	var entetes := PackedStringArray(["Content-Type: application/x-www-form-urlencoded", AGENT])
	_derniere_demande = maintenant
	if _requete.request(COTES.SERVEURS[_serveur], entetes, HTTPClient.METHOD_POST, "data=" + requete.uri_encode()) == OK:
		_demandees = choix
		_demandee_a = maintenant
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
	var lacs: Variant = lire_lacs(texte)
	if lacs == null:
		_serveur = (_serveur + 1) % COTES.SERVEURS.size()
		if not COTES.panne_du_serveur(texte):
			_lot = maxi(1, cases.size() / 2)           # demande trop lourde : la suivante deux fois plus petite
		for k: Vector2i in cases:
			_echec(k, "Overpass : " + COTES.cause_refus(texte))
		return
	for k: Vector2i in cases:
		reponse_lacs(k, lacs as Array)                 # chaque case peint sa part des mêmes lacs
		_essais.erase(k)
	_lot = mini(LOT_MAX, _lot * 2)
	erreur = ""


## Logique pure : lacs d'une réponse d'Overpass, chacun [identifiant, anneaux en (longitude, latitude)] ;
## null si la réponse est refusée. Les morceaux d'une relation (grand lac, lac à îles) sont recollés.
static func lire_lacs(texte: String) -> Variant:
	if not texte.strip_edges().begins_with("{"):
		return null                                    # page d'erreur HTML ou XML
	var json: Variant = JSON.parse_string(texte)
	if not (json is Dictionary):
		return null
	var d: Dictionary = json
	if str(d.get("remark", "")).contains("error") or not d.has("elements"):
		return null                                    # Overpass a manqué de temps ou de mémoire
	var lacs: Array = []
	for el: Variant in d["elements"]:
		if not (el is Dictionary):
			continue
		var e: Dictionary = el
		var traces: Array = []                         # morceaux de contour (latitude, longitude)
		if str(e.get("type", "")) == "way":
			traces.append(_points(e.get("geometry", [])))
		else:
			for m: Variant in e.get("members", []):
				if m is Dictionary and str((m as Dictionary).get("type", "")) == "way":
					traces.append(_points((m as Dictionary).get("geometry", [])))
		var anneaux: Array = []
		for chaine: PackedVector2Array in TRAIT._chaines(traces.filter(func(t: PackedVector2Array) -> bool: return t.size() >= 2)):
			if chaine.size() < 4 or chaine[0] != chaine[chaine.size() - 1]:
				continue                               # contour pas refermé (lac coupé par les données) : ignoré
			var xy := PackedVector2Array()
			for p: Vector2 in chaine:
				xy.append(Vector2(p.y, p.x))           # (latitude, longitude) → (longitude, latitude)
			anneaux.append(xy)
		if not anneaux.is_empty():
			lacs.append([str(e.get("type", "")) + str(e.get("id", 0)), anneaux])   # « way123 » ou « relation456 »
	return lacs


# Points d'une géométrie d'Overpass en Vector2(latitude, longitude).
static func _points(geometrie: Variant) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if geometrie is Array:
		for g: Variant in geometrie:
			if g is Dictionary and (g as Dictionary).has("lat"):
				pts.append(Vector2(float(g["lat"]), float(g["lon"])))
	return pts


## Peint les lacs qui touchent la case (dans un fil), puis calcule leurs niveaux. Sert aussi aux essais.
func reponse_lacs(k: Vector2i, lacs: Array) -> void:
	var r := _rect(k)
	var dans: Array = []                               # lacs dont la boîte touche la case
	for lac: Array in lacs:
		var boite := Rect2()
		var premier := true
		for anneau: PackedVector2Array in lac[1]:
			for p: Vector2 in anneau:
				if premier:
					boite = Rect2(p, Vector2.ZERO)
					premier = false
				else:
					boite = boite.expand(p)
		if boite.intersects(r, true):
			dans.append(lac)
	if dans.size() > 254:
		dans = dans.slice(0, 254)                      # 254 lacs au plus par case (un octet)
	var boite_resultat: Array = [null]
	var tache := WorkerThreadPool.add_task(func() -> void:
		boite_resultat[0] = peindre_lacs(dans, r, PIXELS))
	_taches[k] = [tache, boite_resultat, dans]


## Logique pure : [carte, distances] de la case. Carte : 0 = rien, i + 1 = lac numéro i (pair-impair : les îles
## restent à sec), étendue à 25 m autour de chaque lac (le lac le plus proche) ; distances : mètres jusqu'au
## bord du lac, positives dans l'eau, négatives dehors.
static func peindre_lacs(lacs: Array, r: Rect2, n: int) -> Array:
	var octets := PackedByteArray()
	octets.resize(n * n)
	if lacs.is_empty():                                # pas de lac : carte vide, tout loin de l'eau
		var loin := PackedFloat32Array()
		loin.resize(n * n)
		loin.fill(-4.0 * MARGE)
		return [Image.create_from_data(n, n, false, Image.FORMAT_L8, octets), loin]
	for i: int in lacs.size():
		var lac: Array = lacs[i]
		var image := TRAIT.peindre(lac[1] as Array, r, n, false)   # 255 dans le lac
		var dedans := image.get_data()
		for p: int in n * n:
			if dedans[p] == 255:
				octets[p] = i + 1
	var masque := PackedByteArray()
	masque.resize(n * n)
	for p: int in n * n:
		masque[p] = 1 if octets[p] > 0 else 0
	var px := r.size.x * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(r.get_center().y)) / n   # taille d'un point (m)
	var py := r.size.y * GEO.METRES_PAR_DEGRE / n
	var d_dedans := TRAIT.distance(masque, 1, n, px, py, 4.0 * MARGE)   # jusqu'au bord, depuis l'eau
	var d_dehors := TRAIT.distance(masque, 0, n, px, py, 4.0 * MARGE)   # jusqu'à l'eau, depuis la terre
	var file := PackedInt32Array()                     # berges : numéro du lac le plus proche, de proche en proche
	for p: int in n * n:
		if octets[p] > 0:
			file.append(p)
	var tete := 0
	while tete < file.size():
		var p := file[tete]
		tete += 1
		var x := p % n
		var y := p / n
		for v: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
			if v.x < 0 or v.y < 0 or v.x >= n or v.y >= n:
				continue
			var q := v.y * n + v.x
			if octets[q] > 0 or d_dehors[q] >= MARGE:
				continue
			octets[q] = octets[p]
			file.append(q)
	var distances := PackedFloat32Array()
	distances.resize(n * n)
	for p: int in n * n:
		distances[p] = d_dedans[p] if masque[p] == 1 else -d_dehors[p]
	return [Image.create_from_data(n, n, false, Image.FORMAT_L8, octets), distances]


# Récupère les cartes peintes par les fils ; les niveaux se calculent ensuite (relief).
func _suivre_taches() -> void:
	for k: Vector2i in _taches.keys():
		var t: Array = _taches[k]
		var tache: int = t[0]
		if not WorkerThreadPool.is_task_completed(tache):
			continue
		WorkerThreadPool.wait_for_task_completion(tache)
		_taches.erase(k)
		var boite: Array = t[1]
		if boite[0] is Array:
			var resultat: Array = boite[0]
			_a_niveler[k] = [resultat[0], t[2], Time.get_ticks_msec() / 1000.0, resultat[1]]
		else:
			_echec(k, "carte des lacs non peinte")


# Niveau de chaque lac de la case : retenu s'il est déjà connu, sinon médiane du relief sur sa surface.
func _niveler(k: Vector2i) -> void:
	var a: Array = _a_niveler[k]
	var carte: Image = a[0]
	var lacs: Array = a[1]
	var distances: PackedFloat32Array = a[3]           # > 0 dans l'eau
	var patient := Time.get_ticks_msec() / 1000.0 - float(a[2]) < ATTENTE_NIVEAU
	var niveaux := PackedFloat32Array()
	niveaux.resize(lacs.size())
	var echantillons: Array = []                       # par lac : altitudes relevées (Array simple : un Packed lu dans un Array serait une copie)
	for i: int in lacs.size():
		echantillons.append([])
	var octets := carte.get_data()
	var manque := false
	for y: int in range(4, PIXELS, 8):                 # un point tous les 8 (≈ 85 m) ; les petits lacs ensuite
		for x: int in range(4, PIXELS, 8):
			var i := int(octets[y * PIXELS + x]) - 1
			if i < 0 or distances[y * PIXELS + x] <= 0.0 or _niveaux.has_section_key("niveaux", str((lacs[i] as Array)[0])):
				continue
			manque = _relever(k, x, y, echantillons, i) or manque
	for i: int in lacs.size():                         # petit lac sans point relevé : son premier point
		var id: String = (lacs[i] as Array)[0]
		if _niveaux.has_section_key("niveaux", id) or not (echantillons[i] as Array).is_empty():
			continue
		var p := octets.find(i + 1)
		while p >= 0 and distances[p] <= 0.0:
			p = octets.find(i + 1, p + 1)              # un point dans l'eau, pas sur la berge
		if p >= 0:
			manque = _relever(k, p % PIXELS, p / PIXELS, echantillons, i) or manque
	if manque and patient:
		return                                         # relief en route : on repassera
	_a_niveler.erase(k)
	for i: int in lacs.size():
		var id: String = (lacs[i] as Array)[0]
		if _niveaux.has_section_key("niveaux", id):
			niveaux[i] = float(_niveaux.get_value("niveaux", id))   # déjà retenu (lac partagé entre cases)
			continue
		var h: Array = echantillons[i]
		if h.is_empty():
			niveaux[i] = NAN                           # pas de relief : lac ignoré
			continue
		h.sort()
		niveaux[i] = float(h[h.size() / 2])            # médiane : le relief plat de la surface du lac
		_niveaux.set_value("niveaux", id, niveaux[i])
	_niveaux.save(FICHIER_NIVEAUX)
	_finir(k, carte, niveaux, distances)


# Relève l'altitude au point (x, y) de la carte de la case ; vrai si sa tuile n'est pas encore là.
func _relever(k: Vector2i, x: int, y: int, echantillons: Array, i: int) -> bool:
	if _tuiles == null:
		return false
	var lat := (k.x + 1.0 - (y + 0.5) / PIXELS) * CASE
	var lon := (k.y + (x + 0.5) / PIXELS) * CASE
	var e: int = _tuiles.etat_point(13, lat, lon)      # demande la tuile si elle manque
	if e == 0:
		return true
	var h: float = _tuiles.altitude(13, lat, lon)
	if not is_nan(h):
		(echantillons[i] as Array).append(h)           # altitude relevée sur ce lac
	return false


# Une case est prête : gardée sur le disque, sol à refaire.
func _finir(k: Vector2i, carte: Image, niveaux: PackedFloat32Array, distances: PackedFloat32Array) -> void:
	_cartes[k] = carte
	_dedans[k] = distances
	_niveaux_case[k] = niveaux
	_etats[k] = PRETE
	var f := FileAccess.open(DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y], FileAccess.WRITE)
	if f != null:
		f.store_var([niveaux, carte.get_data().compress(FileAccess.COMPRESSION_ZSTD), distances.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD)])
	case_prete.emit(k)


func _echec(k: Vector2i, cause: String) -> void:
	erreur = cause
	var n: int = int(_essais.get(k, 0)) + 1
	_essais[k] = n
	_echecs[k] = Time.get_ticks_msec() / 1000.0 + minf(RELANCE_MAX, RELANCE * pow(2.0, n - 1))   # 10, 20, 40, 80, 120 s
	if _etats.get(k, ABSENTE) == ATTENTE:
		_etats[k] = ABSENTE                            # le sol n'attend plus : sans lac en attendant
