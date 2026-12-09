# Rivières, ruisseaux et canaux réels : leur vrai tracé d'OpenStreetMap (service Overpass) avec leur
# largeur (étiquette « width », sinon une largeur type), plus les surfaces des grandes rivières
# (natural=water + water=river, riverbank), par cases de 0,05° autour du personnage (cases_overpass.gd).
# Niveau de l'eau : le relief réel (tuiles zoom 13) relevé tous les 25 m le long du tracé, lissé, puis
# « toujours en descendant » dans le sens du courant (sens du tracé dans OpenStreetMap), 30 cm sous le relief.
# Ce profil est retenu par tracé (user://rivieres/niveaux.cfg) : le même d'une case à l'autre.
# Chaque case devient une carte de 512 × 512 points (≈ 10 m), 3 nombres par point :
#   niveau de l'eau (m, NAN = loin de toute rivière),
#   écart au milieu du tracé (m, signé : + d'un côté, - de l'autre ; 0 dans une surface),
#   demi-largeur (m) ; dans une surface : distance au bord (négative hors de l'eau).
# « Dedans » = demi-largeur − |écart| : > 0 dans l'eau, < 0 sur la berge. Le lit est creusé (altitude.gd),
# l'eau suit la pente (sol.gd). Cartes gardées sur le disque (user://rivieres) pour le hors ligne.
# Près de la mer (1.15.1) : une 2e carte, la « part de mer » (1 au contact de la mer, 0 à 600 m en
# remontant l'eau), fait rejoindre la mer à son niveau (la marée) ; le bord d'une surface de rivière
# contre la mer n'est pas une berge (distance au bord comptée jusqu'à la terre seulement).
extends "res://noyau/cases_overpass.gd"

const TRAIT := preload("res://noyau/trait_de_cote.gd")   # peinture pair-impair et recollage des tracés
const LACS := preload("res://noyau/lacs.gd")             # lecture des points d'une géométrie d'Overpass
const GEO := preload("res://noyau/geo.gd")               # mètres ↔ latitude / longitude

const PIXELS := 512                                    # points par côté de la carte d'une case (≈ 10 m)
const DOSSIER := "user://rivieres/"                    # cartes gardées
const VERSION := "v3"                                  # change si le calcul change (tout est refait)
const FICHIER_NIVEAUX := "user://rivieres/niveaux.cfg" # profil retenu de chaque tracé (par identifiant OSM)
const LARGEURS := {"river": 12.0, "canal": 10.0, "stream": 3.0}   # largeur type sans étiquette « width » (m)
const MARGE := 25.0                                    # berges peintes jusqu'à 25 m du bord de l'eau
const PROFONDEUR_MAX := 3.0                            # lit creusé de 3 m au plus (greybox ; forme dans altitude.sol_eau)
const PROFONDEUR_PAR_METRE := 0.6                      # le lit descend de 60 cm par mètre depuis le bord
const SOUS_RELIEF := 0.3                               # l'eau coule 30 cm sous le relief des données
const PAS_RELEVE := 25.0                               # un relevé du relief tous les 25 m le long du tracé
const ATTENTE_NIVEAU := 20.0                           # on attend le relief 20 s au plus pour un profil
const BUDGET_MS := 3                                   # temps des profils par image (ms)
const FENETRE_TUILES := 20                            # tuiles : l'eau ne remonte jamais par rapport aux 500 m d'amont (20 relevés)
const AUTOUR_TUILES := 600.0                           # tuiles : on lit 600 m autour de la case (assez d'amont)
const RACCORD := 3.0                                   # tuiles : deux morceaux d'un tracé se suivent s'ils se touchent à 3 m près
const PORTEE_MER := 600.0                             # la marée remonte l'eau sur 600 m (fondu vers le niveau de la rivière)
const MAREE_BASSE := 2.5                               # près de la mer, le lit descend encore de 2,5 m (marée basse)
const ATTENTE_COTES := 30.0                            # on attend la carte terre / mer 30 s au plus avant de peindre
const POINTS_MER := 256                                # points par côté de la grille de la part de mer (≈ 20 m)
const AGENT_RIVIERES := "User-Agent: GodHorizon (jeu personnel, Godot ; rivières par cases)"

var _donnees := {}                                     # Vector2i → PackedFloat32Array (3 nombres par point), absente = pas de rivière
var _courant := {}                                     # Vector2i → PackedFloat32Array : courant de chaque point (est, sud ; m/s, sans la marée)
## Courant de marée dans les estuaires (m/s, > 0 vers l'aval : la mer descend), réglé par le monde.
var courant_maree := 0.0
var _mer := {}                                         # Vector2i → PackedFloat32Array : part de mer de chaque point (absente = loin de la mer)
## Niveau de la mer affiché (marée), réglé par le monde : la rivière y rejoint la mer.
var niveau_mer := 0.0
var _attente_cotes := {}                               # Vector2i → instant (s) où la case a commencé d'attendre la carte terre / mer
var _nombre := {}                                      # Vector2i → nombre de tracés et de surfaces de la case
var _profils := {}                                     # identifiant du tracé → niveaux à ses points (vide = ignoré)
var _lignes := {}                                      # identifiant → tracé [id, genre, demi-largeur, points (lon, lat)] dont le profil est à faire
var _file: Array[String] = []                          # tracés à profiler, dans l'ordre
var _fins := {}                                        # identifiant → dernier point du tracé (lon, lat), pour les raccords
var _debut := {}                                       # identifiant → instant (s) du premier essai de profil
var _a_peindre := {}                                   # Vector2i → [tracés, surfaces] : attend les profils
var _taches := {}                                      # Vector2i → [numéro de tâche, boîte du résultat, nombre]
var _retenus := ConfigFile.new()                       # profils retenus (identifiant → niveaux)
@onready var _tuiles: Node = get_node_or_null("../Tuiles")   # relief réel (niveau de l'eau)
@onready var _cotes: Node = get_node_or_null("../Cotes")     # carte terre / mer (embouchures)


func _ready() -> void:
	super._ready()
	agent = AGENT_RIVIERES
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_retenus.load(FICHIER_NIVEAUX)                     # absent la 1re fois : vide


# --- Lecture (pour le sol, le joueur, la console) ---

## Eau de rivière près d'un point : Vector2(niveau, dedans) ; niveau NAN loin de toute rivière.
## « dedans » > 0 dans l'eau (mètres jusqu'au bord), < 0 sur la berge.
func eau(lat: float, lon: float) -> Vector2:
	var k := cle(lat, lon)
	if not _donnees.has(k):
		return Vector2(NAN, -INF)
	var d: PackedFloat32Array = _donnees[k]
	var fx := (lon - k.y * CASE) / CASE * PIXELS - 0.5    # position dans la carte (en points, centres à .0)
	var fy := ((k.x + 1) * CASE - lat) / CASE * PIXELS - 0.5   # ligne 0 au nord
	if is_nan(d[(clampi(roundi(fy), 0, PIXELS - 1) * PIXELS + clampi(roundi(fx), 0, PIXELS - 1)) * 3]):
		return Vector2(NAN, -INF)                      # loin de toute rivière (le cas le plus courant : rapide)
	var x0 := clampi(floori(fx), 0, PIXELS - 2)        # coin nord-ouest des 4 points qui entourent le lieu
	var y0 := clampi(floori(fy), 0, PIXELS - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)                # part du point de droite
	var ty := clampf(fy - y0, 0.0, 1.0)                # part du point du dessous
	var somme := Vector3.ZERO                          # niveau, écart, demi-largeur pondérés
	var poids := 0.0
	for c: Vector3 in [Vector3(0, 0, (1.0 - tx) * (1.0 - ty)), Vector3(1, 0, tx * (1.0 - ty)), Vector3(0, 1, (1.0 - tx) * ty), Vector3(1, 1, tx * ty)]:
		var i := ((y0 + int(c.y)) * PIXELS + x0 + int(c.x)) * 3
		if is_nan(d[i]):
			continue                                   # coin sans rivière : on fait avec les autres
		somme += Vector3(d[i], d[i + 1], d[i + 2]) * c.z
		poids += c.z
	if poids <= 0.0:
		return Vector2(NAN, -INF)
	somme /= poids
	return Vector2(somme.x, somme.z - absf(somme.y))   # niveau, dedans = demi-largeur − |écart|


## Même chose en un point du monde (x, z en mètres).
func eau_en(x: float, z: float) -> Vector2:
	var ll := GEO.lat_lon(x, z)
	return eau(ll.x, ll.y)


## Part de mer en un point (0 à 1) : 1 là où la rivière touche la mer, 0 à PORTEE_MER en amont ou loin.
func part_mer(lat: float, lon: float) -> float:
	var k := cle(lat, lon)
	if not _mer.has(k):
		return 0.0
	var d: PackedFloat32Array = _mer[k]
	var fx := (lon - k.y * CASE) / CASE * PIXELS - 0.5    # même lecture que eau()
	var fy := ((k.x + 1) * CASE - lat) / CASE * PIXELS - 0.5
	var x0 := clampi(floori(fx), 0, PIXELS - 2)
	var y0 := clampi(floori(fy), 0, PIXELS - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)
	var ty := clampf(fy - y0, 0.0, 1.0)
	var i := y0 * PIXELS + x0
	return lerpf(lerpf(d[i], d[i + 1], tx), lerpf(d[i + PIXELS], d[i + PIXELS + 1], tx), ty)


## Courant de l'eau en un point du monde (x, z en mètres) : Vector2(vers l'est, vers le sud) en m/s.
## Près de la mer, la marée s'y ajoute : elle remonte la rivière quand la mer monte, la descend quand
## elle baisse (même calcul que eau_douce.gdshader, qui fait défiler la surface).
func courant_en(x: float, z: float) -> Vector2:
	return avec_maree(courant_riviere_en(x, z), part_mer_en(x, z), courant_maree)


## Courant de la rivière seule (sans la marée) en un point du monde : Vector2(est, sud) en m/s.
func courant_riviere_en(x: float, z: float) -> Vector2:
	var ll := GEO.lat_lon(x, z)
	var k := cle(ll.x, ll.y)
	if not _courant.has(k):
		return Vector2.ZERO
	var d: PackedFloat32Array = _courant[k]
	var fx := (ll.y - k.y * CASE) / CASE * PIXELS - 0.5    # même lecture que eau()
	var fy := ((k.x + 1) * CASE - ll.x) / CASE * PIXELS - 0.5
	var x0 := clampi(floori(fx), 0, PIXELS - 2)
	var y0 := clampi(floori(fy), 0, PIXELS - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)
	var ty := clampf(fy - y0, 0.0, 1.0)
	var i := y0 * PIXELS + x0
	var v := Vector2(d[i * 2], d[i * 2 + 1]).lerp(Vector2(d[i * 2 + 2], d[i * 2 + 3]), tx).lerp(
		Vector2(d[(i + PIXELS) * 2], d[(i + PIXELS) * 2 + 1]).lerp(Vector2(d[(i + PIXELS + 1) * 2], d[(i + PIXELS + 1) * 2 + 1]), tx), ty)
	return v


## Logique pure : courant de marée d'un estuaire (m/s, > 0 vers l'aval) d'après la vitesse de la marée
## (m/h, > 0 montante) : la mer qui monte remonte l'estuaire, la mer qui baisse le vide. Environ 1 m/s
## pour 0,5 m/h (marée moyenne), 2,5 m/s au plus.
static func courant_de_maree(montee: float) -> float:
	return clampf(-2.0 * montee, -2.5, 2.5)


## Logique pure : courant de la rivière v (m/s) avec la marée, selon la part de mer : au contact de la mer,
## il ne reste que 30 % du courant de la rivière, plus la marée dans l'axe du lit (« maree » > 0 vers l'aval).
static func avec_maree(v: Vector2, part: float, maree: float) -> Vector2:
	if part <= 0.0 or v.length_squared() < 1e-6:
		return v
	return v.lerp(v * 0.3 + v.normalized() * maree, part)


## Même chose en un point du monde (x, z en mètres).
func part_mer_en(x: float, z: float) -> float:
	var ll := GEO.lat_lon(x, z)
	return part_mer(ll.x, ll.y)


## Niveau de l'eau de la rivière en ce point, ou NAN s'il n'y a pas d'eau (berge ou loin).
## Près de la mer, il suit la marée (comme l'eau dessinée, eau_douce.gdshader).
func niveau(lat: float, lon: float) -> float:
	var e := eau(lat, lon)
	return lerpf(e.x, niveau_mer, part_mer(lat, lon)) if e.y > 0.0 else NAN


## Même chose en un point du monde (x, z en mètres).
func niveau_en(x: float, z: float) -> float:
	var ll := GEO.lat_lon(x, z)
	return niveau(ll.x, ll.y)


## Résumé pour la commande « reseau ».
func detail() -> String:
	var c := cle(lieu.x, lieu.y)
	var r := _rayon()
	var nombre := 0
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			nombre += int(_nombre.get(c + Vector2i(dy, dx), 0))
	var n := en_chargement()
	var texte := "Rivières : %s ; %d tracé(s) ou surface(s) autour de toi" % ["tout est là" if n == 0 else "%d case(s) pas encore chargée(s)" % n, nombre]
	if not _file.is_empty():
		texte += " ; %d profil(s) en calcul" % _file.size()
	if erreur != "":
		texte += " ; dernier échec : " + erreur
	return texte


# --- Téléchargement (cases_overpass.gd s'occupe du réseau) ---

func _requete_overpass(boite: String) -> String:
	return ("[out:json][timeout:90];(way[\"waterway\"~\"^(river|stream|canal)$\"]B;"
		+ "way[\"natural\"=\"water\"][\"water\"~\"^(river|canal|riverbank)$\"]B;"
		+ "relation[\"natural\"=\"water\"][\"water\"~\"^(river|canal|riverbank)$\"]B;"
		+ "way[\"waterway\"=\"riverbank\"]B;);out geom;").replace("B", boite)


func _lire(texte: String) -> Variant:
	return lire_rivieres(texte)


## Logique pure : [tracés, surfaces] d'une réponse d'Overpass, null si elle est refusée.
## Tracé = [identifiant, genre, demi-largeur (m), points (longitude, latitude)] ;
## surface = [identifiant, anneaux (longitude, latitude)].
static func lire_rivieres(texte: String) -> Variant:
	if not texte.strip_edges().begins_with("{"):
		return null                                    # page d'erreur HTML ou XML
	var json: Variant = JSON.parse_string(texte)
	if not (json is Dictionary):
		return null
	var d: Dictionary = json
	if str(d.get("remark", "")).contains("error") or not d.has("elements"):
		return null                                    # Overpass a manqué de temps ou de mémoire
	var lignes: Array = []
	var surfaces: Array = []
	for el: Variant in d["elements"]:
		if not (el is Dictionary):
			continue
		var e: Dictionary = el
		var tags: Dictionary = e.get("tags", {}) if e.get("tags", {}) is Dictionary else {}
		var id := str(e.get("type", "")) + str(int(e.get("id", 0)))   # « way123 » ou « relation456 »
		var genre := str(tags.get("waterway", ""))
		if str(e.get("type", "")) == "way" and LARGEURS.has(genre):
			var pts := LACS._points(e.get("geometry", []))
			if pts.size() < 2:
				continue
			var xy := PackedVector2Array()
			for p: Vector2 in pts:
				xy.append(Vector2(p.y, p.x))           # (latitude, longitude) → (longitude, latitude)
			lignes.append([id, genre, largeur(str(tags.get("width", "")), genre) / 2.0, xy])
			continue
		var traces: Array = []                         # surface : morceaux de contour (latitude, longitude)
		if str(e.get("type", "")) == "way":
			traces.append(LACS._points(e.get("geometry", [])))
		else:
			for m: Variant in e.get("members", []):
				if m is Dictionary and str((m as Dictionary).get("type", "")) == "way":
					traces.append(LACS._points((m as Dictionary).get("geometry", [])))
		var anneaux: Array = []
		for chaine: PackedVector2Array in TRAIT._chaines(traces.filter(func(t: PackedVector2Array) -> bool: return t.size() >= 2)):
			if chaine.size() < 4 or chaine[0] != chaine[chaine.size() - 1]:
				continue                               # contour pas refermé : ignoré
			var xy := PackedVector2Array()
			for p: Vector2 in chaine:
				xy.append(Vector2(p.y, p.x))
			anneaux.append(xy)
		if not anneaux.is_empty():
			surfaces.append([id, anneaux])
	return [lignes, surfaces]


## Logique pure : largeur (m) d'après l'étiquette « width » (« 12 », « 12.5 m », « 12,5 »), sinon la largeur type.
static func largeur(etiquette: String, genre: String) -> float:
	var t := etiquette.strip_edges().replace(",", ".").split(" ")[0].trim_suffix("m")
	if t.is_valid_float():
		var l := t.to_float()
		if l >= 0.5 and l <= 2000.0:
			return l                                   # valeur crédible
	return float(LARGEURS.get(genre, 3.0))


# Une case reçoit sa part des tracés et des surfaces ; elle attend les profils de ses tracés.
func _traiter(k: Vector2i, donnees: Variant) -> void:
	var tout: Array = donnees
	var r := rect(k)
	var lignes: Array = []
	for l: Array in tout[0]:
		if _boite(l[3] as PackedVector2Array, MARGE + float(l[2])).intersects(r, true):
			lignes.append(l)
			var id: String = l[0]
			if not _profils.has(id) and not _lignes.has(id):
				var retenu: Variant = _retenus.get_value("niveaux", id) if _retenus.has_section_key("niveaux", id) else null
				if retenu is PackedFloat32Array and (retenu as PackedFloat32Array).size() == (l[3] as PackedVector2Array).size():
					_profils[id] = retenu              # déjà calculé (tracé partagé entre cases)
					_fins[id] = (l[3] as PackedVector2Array)[(l[3] as PackedVector2Array).size() - 1]
				else:
					_lignes[id] = l                    # profil à faire
					_file.append(id)
	var surfaces: Array = []
	for s: Array in tout[1]:
		var boite := Rect2()
		var premier := true
		for anneau: PackedVector2Array in s[1]:
			var b := _boite(anneau, MARGE)
			boite = b if premier else boite.merge(b)
			premier = false
		if boite.intersects(r, true):
			surfaces.append(s)
	_a_peindre[k] = [lignes, surfaces, tout[0], tout[1]]   # + tout ce qui a été lu (chemin de l'eau vers la mer)


# Boîte (longitude, latitude) de points, agrandie de « marge » mètres.
static func _boite(points: PackedVector2Array, marge: float) -> Rect2:
	var b := Rect2(points[0], Vector2.ZERO)
	for p: Vector2 in points:
		b = b.expand(p)
	var m := marge / GEO.METRES_PAR_DEGRE
	return b.grow_individual(m / maxf(0.05, cos(deg_to_rad(b.get_center().y))), m, m / maxf(0.05, cos(deg_to_rad(b.get_center().y))), m)


# (1.48.3) Les cases gardées sont relues dans un fil (jusqu'à 35 ms par case sur le fil principal avant).
func _lit_en_fil() -> bool:
	return true


# (Fil) Relit la case k gardée sur le disque : [nombre, rivières, part de mer, courant] dans boite (rien si absente
# ou abîmée). Ne touche à rien du jeu : _ranger range le résultat sur le fil principal.
func _relire(k: Vector2i, boite: Array) -> void:
	var f := FileAccess.open(DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y], FileAccess.READ)
	if f == null:
		return
	var lu: Variant = f.get_var()                      # [nombre, octets compressés] ou [0] pour une case sans rivière
	if not (lu is Array) or (lu as Array).is_empty():
		return
	var a: Array = lu
	var resultat: Array = [int(a[0]), null, null, null]   # nombre, puis les trois cartes (null : absente)
	if a.size() >= 2:
		var octets: PackedByteArray = (a[1] as PackedByteArray).decompress(PIXELS * PIXELS * 12, FileAccess.COMPRESSION_ZSTD)
		if octets.size() != PIXELS * PIXELS * 12:
			return                                     # abîmée : refaite comme une case nouvelle
		resultat[1] = octets.to_float32_array()
	if a.size() >= 3 and not (a[2] as PackedByteArray).is_empty():
		var mer: PackedByteArray = (a[2] as PackedByteArray).decompress(PIXELS * PIXELS * 4, FileAccess.COMPRESSION_ZSTD)
		if mer.size() == PIXELS * PIXELS * 4:
			resultat[2] = mer.to_float32_array()
	if a.size() >= 4:
		var courant: PackedByteArray = (a[3] as PackedByteArray).decompress(PIXELS * PIXELS * 8, FileAccess.COMPRESSION_ZSTD)
		if courant.size() == PIXELS * PIXELS * 8:
			resultat[3] = courant.to_float32_array()
	boite.append(resultat)


# Range une case relue (fil principal) : mêmes cartes qu'avant 1.48.3.
func _ranger(k: Vector2i, lu: Variant) -> bool:
	var r: Array = lu
	_nombre[k] = int(r[0])
	if r[1] != null:
		_donnees[k] = r[1]
	if r[2] != null:
		_mer[k] = r[2]
	if r[3] != null:
		_courant[k] = r[3]
	return true


# --- Calculs (à chaque image) ---

func _avancer() -> void:
	_profiler()
	for k: Vector2i in _a_peindre.keys():
		_lancer_peinture(k)
	_suivre_taches()


# Profils des tracés en attente, quelques millisecondes par image ; un tracé dont le relief n'est pas
# encore là repasse en fin de file (20 s au plus, ensuite on fait avec les relevés qu'on a).
func _profiler() -> void:
	var fin := Time.get_ticks_msec() + BUDGET_MS
	var tours := _file.size()
	while tours > 0 and not _file.is_empty() and Time.get_ticks_msec() < fin:
		tours -= 1
		var id: String = _file.pop_front()
		var l: Array = _lignes[id]
		var maintenant := Time.get_ticks_msec() / 1000.0
		if not _debut.has(id):
			_debut[id] = maintenant
		var patient: bool = maintenant - float(_debut[id]) < ATTENTE_NIVEAU
		var releves: Variant = _relever(l[3] as PackedVector2Array, patient)
		if releves == null:
			_file.append(id)                           # relief en route : plus tard
			continue
		var r: Array = releves
		var tuiles := id.begins_with("t")              # tracé venu des tuiles : profil sur 500 m d'amont (même résultat d'une case à l'autre)
		var niveaux := profil(r[0] as PackedFloat32Array, r[1] as PackedInt32Array, str(l[1]) == "canal", FENETRE_TUILES if tuiles else 0)
		niveaux = _raccorder(l, niveaux)
		_profils[id] = niveaux
		_fins[id] = (l[3] as PackedVector2Array)[(l[3] as PackedVector2Array).size() - 1]
		_lignes.erase(id)
		_debut.erase(id)
		if not niveaux.is_empty() and not tuiles:
			_retenus.set_value("niveaux", id, niveaux)
			_retenus.save(FICHIER_NIVEAUX)


# Relief tous les PAS_RELEVE mètres le long du tracé : [altitudes (NAN si inconnue), place de chaque point
# du tracé dans les relevés] ; null si une tuile manque encore et qu'on peut attendre.
func _relever(points: PackedVector2Array, patient: bool) -> Variant:
	var hauteurs := PackedFloat32Array()
	var places := PackedInt32Array()
	var manque := false
	for i: int in points.size():
		places.append(hauteurs.size())                 # ce point du tracé = ce relevé
		var a := points[i]
		var etapes := 1                                # relevés entre ce point et le suivant
		if i + 1 < points.size():
			var b := points[i + 1]
			var m := Vector2((b.x - a.x) * GEO.METRES_PAR_DEGRE * cos(deg_to_rad(a.y)), (b.y - a.y) * GEO.METRES_PAR_DEGRE)
			etapes = maxi(1, ceili(m.length() / PAS_RELEVE))
		for e: int in etapes:
			var p := a if e == 0 else a.lerp(points[i + 1], float(e) / etapes)
			var h := NAN
			if _tuiles != null:
				var etat: int = _tuiles.etat_point(13, p.y, p.x)   # demande la tuile si elle manque
				if etat == 0:
					manque = true
				else:
					h = _tuiles.altitude(13, p.y, p.x)
			hauteurs.append(h)
	if manque and patient:
		return null
	return [hauteurs, places]


## Logique pure : niveaux de l'eau aux points d'un tracé d'après le relief relevé le long du tracé
## (places = numéro du relevé de chaque point). Rivière : lissé, puis toujours en descendant dans le sens
## du courant (le sens du tracé, retourné s'il monte nettement) ; canal : plat (médiane).
## fenetre > 0 : seulement par rapport aux « fenetre » relevés d'amont (tracé coupé en morceaux par les tuiles :
## le résultat ne dépend pas de la longueur du morceau). Vide si aucun relief n'est connu.
static func profil(hauteurs: PackedFloat32Array, places: PackedInt32Array, canal: bool, fenetre_amont: int = 0) -> PackedFloat32Array:
	var n := hauteurs.size()
	var lisse := PackedFloat32Array()
	lisse.resize(n)
	var connus := 0
	for i: int in n:                                   # médiane sur 5 relevés : efface ponts et trous isolés
		var fenetre: Array = []
		for j: int in range(maxi(0, i - 2), mini(n, i + 3)):
			if not is_nan(hauteurs[j]):
				fenetre.append(hauteurs[j])
		if fenetre.is_empty():
			lisse[i] = NAN
		else:
			fenetre.sort()
			lisse[i] = float(fenetre[fenetre.size() / 2])
			connus += 1
	var sortie := PackedFloat32Array()
	if connus == 0:
		return sortie                                  # rien de connu : tracé ignoré
	var dernier := NAN                                 # relevés inconnus : le plus proche avant (puis après)
	for i: int in n:
		if is_nan(lisse[i]):
			lisse[i] = dernier
		else:
			dernier = lisse[i]
	dernier = NAN
	for i: int in range(n - 1, -1, -1):
		if is_nan(lisse[i]):
			lisse[i] = dernier
		else:
			dernier = lisse[i]
	if canal:
		var tous: Array = Array(lisse)
		tous.sort()
		lisse.fill(float(tous[n / 2]))                 # canal : eau plate
	else:
		var sens := 1 if lisse[n - 1] <= lisse[0] + 2.0 else -1   # tracé à l'envers (il monte) : on descend depuis la fin
		var source := lisse.duplicate()
		var bas := INF
		for j: int in n:
			var i := j if sens == 1 else n - 1 - j
			if fenetre_amont > 0:
				bas = INF
				for a: int in range(maxi(0, j - fenetre_amont), j + 1):   # les relevés d'amont dans la fenêtre
					bas = minf(bas, source[a if sens == 1 else n - 1 - a])
			else:
				bas = minf(bas, source[i])             # jamais plus haut qu'en amont
			lisse[i] = bas
	for p: int in places:
		sortie.append(maxf(0.0, lisse[p] - SOUS_RELIEF))   # 30 cm sous le relief, jamais sous la mer
	return sortie


# Un tracé qui part de la fin d'un tracé déjà profilé ne commence pas plus haut que lui (confluents, suites).
func _raccorder(l: Array, niveaux: PackedFloat32Array) -> PackedFloat32Array:
	if niveaux.is_empty() or str(l[1]) == "canal" or str(l[0]).begins_with("t"):
		return niveaux                                 # canal plat ; tracé des tuiles : profil sur sa fenêtre seulement
	var debut: Vector2 = (l[3] as PackedVector2Array)[0]
	for autre: String in _fins:
		var a: PackedFloat32Array = _profils.get(autre, PackedFloat32Array())
		if a.is_empty() or not (_fins[autre] as Vector2).is_equal_approx(debut):
			continue
		var bas := a[a.size() - 1]                     # niveau à la fin du tracé d'amont
		for i: int in niveaux.size():
			bas = minf(bas, niveaux[i])
			niveaux[i] = bas
		break
	return niveaux


# Quand tous les profils de la case sont là : peinture dans un fil.
func _lancer_peinture(k: Vector2i) -> void:
	var a: Array = _a_peindre[k]
	var lignes: Array = []
	for l: Array in a[0]:
		var id: String = l[0]
		if not _profils.has(id):
			return                                     # un profil manque encore
		var niveaux: PackedFloat32Array = _profils[id]
		if not niveaux.is_empty():
			lignes.append([l[3], niveaux, l[2], l[1]])   # points, niveaux, demi-largeur, genre
	var surfaces: Array = []
	for s: Array in a[1]:
		surfaces.append([s[1], _bornes(s)])            # anneaux, bornes (tuile)
	var nombre: int = (a[0] as Array).size() + surfaces.size()
	if lignes.is_empty() and surfaces.is_empty():
		_a_peindre.erase(k)
		_finir(k, PackedFloat32Array(), nombre)        # pas de rivière dans la case
		return
	# Cartes terre / mer de la case et de ses voisines : la rivière rejoint-elle la mer ?
	var mers := {}                                     # Vector2i → octets de la carte (255 = mer)
	if _cotes != null:
		var maintenant := Time.get_ticks_msec() / 1000.0
		var patient: bool = maintenant - float(_attente_cotes.get_or_add(k, maintenant)) < ATTENTE_COTES
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var v := k + Vector2i(dy, dx)
				var centre := rect(v).get_center()
				if patient and int(_cotes.etat_point(centre.y, centre.x)) == 0:
					return                             # carte terre / mer en route : on attend
				var octets: PackedByteArray = _cotes.octets_case(v)
				if not octets.is_empty():
					mers[v] = octets
	_a_peindre.erase(k)
	_attente_cotes.erase(k)
	var traces: Array = []                             # tout ce qui a été lu : [points, demi-largeur]
	for l: Array in a[2]:
		traces.append([l[3], l[2]])
	var etendues: Array = []                           # [anneaux, bornes]
	for s: Array in a[3]:
		etendues.append([s[1], _bornes(s)])
	var r := rect(k)
	var boite: Array = [null, null]
	var tache := WorkerThreadPool.add_task(func() -> void:
		boite[0] = peindre(lignes, surfaces, r, PIXELS, mers.get(k, PackedByteArray()) as PackedByteArray)   # [carte, courant]
		boite[1] = carte_part_mer(traces, etendues, mers, k, PIXELS))
	_taches[k] = [tache, boite, nombre]


# Bornes d'une surface : celles de sa tuile (tuiles vectorielles), sinon tout le monde (Overpass).
static func _bornes(s: Array) -> Rect2:
	return s[2] if s.size() > 2 else Rect2(-1000.0, -1000.0, 2000.0, 2000.0)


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
			var cartes: Array = boite[0]
			_finir(k, cartes[0] as PackedFloat32Array, int(t[2]), boite[1] as PackedFloat32Array, cartes[1] as PackedFloat32Array)
		else:
			_echec(k, "carte des rivières non peinte")


## Logique pure : cartes d'une case : [carte (n × n points, 3 nombres par point, voir en tête du fichier),
## courant (n × n points, 2 nombres : vitesse vers l'est et vers le sud, m/s, sans la marée)].
## lignes = [points (lon, lat), niveaux aux points, demi-largeur, genre] ; surfaces = [anneaux (lon, lat), bornes].
## Sens du courant : vers où les niveaux descendent (le sens du tracé OSM si l'eau est plate).
static func peindre(lignes: Array, surfaces: Array, r: Rect2, n: int, mer: PackedByteArray = PackedByteArray()) -> Array:
	var carte := PackedFloat32Array()
	carte.resize(n * n * 3)
	carte.fill(NAN)
	var courant := PackedFloat32Array()                # vitesse de l'eau (est, sud) en chaque point
	courant.resize(n * n * 2)
	var plein := PackedFloat32Array()                  # même chose sans le ralentissement des berges (pour les surfaces)
	plein.resize(n * n * 2)
	var meilleur := PackedFloat32Array()               # « dedans » retenu en chaque point
	meilleur.resize(n * n)
	meilleur.fill(-INF)
	var mx := GEO.METRES_PAR_DEGRE * cos(deg_to_rad(r.get_center().y))   # mètres par degré de longitude
	var my := GEO.METRES_PAR_DEGRE
	var px := r.size.x * mx / n                        # taille d'un point (m), est-ouest
	var py := r.size.y * my / n                        # nord-sud
	for ligne: Array in lignes:                        # tracés : segment par segment
		var pts: PackedVector2Array = ligne[0]
		var niv: PackedFloat32Array = ligne[1]
		var dl: float = ligne[2]
		var genre: String = ligne[3] if ligne.size() > 3 else "river"
		var vitesse := vitesse_type(genre, dl)        # vitesse au milieu du lit (m/s)
		var sens := -1.0 if niv[niv.size() - 1] > niv[0] else 1.0   # l'eau va vers le bas (sinon dans le sens du tracé)
		for s: int in pts.size() - 1:
			var a := Vector2((pts[s].x - r.position.x) * mx, (r.end.y - pts[s].y) * my)   # en mètres, depuis le coin nord-ouest
			var b := Vector2((pts[s + 1].x - r.position.x) * mx, (r.end.y - pts[s + 1].y) * my)
			var ab := b - a
			var l2 := maxf(ab.length_squared(), 0.0001)
			var portee := dl + MARGE
			var x0 := maxi(0, floori((minf(a.x, b.x) - portee) / px))
			var x1 := mini(n - 1, floori((maxf(a.x, b.x) + portee) / px))
			var y0 := maxi(0, floori((minf(a.y, b.y) - portee) / py))
			var y1 := mini(n - 1, floori((maxf(a.y, b.y) + portee) / py))
			for y: int in range(y0, y1 + 1):
				for x: int in range(x0, x1 + 1):
					var p := Vector2((x + 0.5) * px, (y + 0.5) * py)
					var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
					var ecart := (p - (a + ab * t)).length()
					var dedans := dl - ecart
					var i := y * n + x
					if dedans <= meilleur[i] or dedans < -MARGE:
						continue
					meilleur[i] = dedans
					carte[i * 3] = lerpf(niv[s], niv[s + 1], t)
					carte[i * 3 + 1] = ecart * (1.0 if ab.cross(p - a) >= 0.0 else -1.0)   # signé : se lisse bien d'un point à l'autre
					carte[i * 3 + 2] = dl
					var milieu := 1.0 - 0.7 * clampf(ecart / maxf(dl, 0.1), 0.0, 1.0) ** 2   # plus lent près des berges
					var v := ab.normalized() * sens * vitesse
					courant[i * 2] = v.x * milieu
					courant[i * 2 + 1] = v.y * milieu
					plein[i * 2] = v.x
					plein[i * 2 + 1] = v.y
	if surfaces.is_empty():
		return [carte, courant]
	# Surfaces des grandes rivières : masque (pair-impair, îles au sec), distance au bord des deux côtés,
	# niveau pris au tracé le plus proche (propagé dans la surface).
	var masque := PackedByteArray()
	masque.resize(n * n)
	for s: Array in surfaces:                          # [anneaux, bornes] : pair-impair (îles au sec) dans ses bornes
		masque = TRAIT.peindre_dans(masque, s[0] as Array, r, n, 1, s[1] as Rect2)
	var eau_ou_mer := masque                           # pour la distance au bord : la mer n'est pas un bord (embouchure)
	if mer.size() == n * n:
		eau_ou_mer = masque.duplicate()
		for i: int in n * n:
			if mer[i] > 127:
				eau_ou_mer[i] = 1
	var d_dedans := TRAIT.distance(eau_ou_mer, 1, n, px, py, 4.0 * MARGE)    # jusqu'au bord (la terre), depuis l'eau
	var d_dehors := TRAIT.distance(masque, 0, n, px, py, 4.0 * MARGE)    # jusqu'à l'eau, depuis la terre
	var signe := PackedFloat32Array()                  # « dedans » de chaque point : > 0 dans l'eau, < 0 sur la terre
	signe.resize(n * n)
	for i: int in n * n:
		signe[i] = d_dedans[i] if masque[i] == 1 else -d_dehors[i]
	signe = TRAIT.affiner_bords(signe, surfaces, eau_ou_mer, r, n, MARGE)   # exact près des vrais bords (pas d'escalier)
	var niveaux := PackedFloat32Array()                # niveau propagé depuis les tracés
	niveaux.resize(n * n)
	niveaux.fill(NAN)
	var courants := PackedFloat32Array()               # courant propagé depuis les tracés (pleine vitesse)
	courants.resize(n * n * 2)
	var file := PackedInt32Array()
	for i: int in n * n:
		if (masque[i] == 1 or d_dehors[i] < MARGE) and not is_nan(carte[i * 3]):
			niveaux[i] = carte[i * 3]
			courants[i * 2] = plein[i * 2]
			courants[i * 2 + 1] = plein[i * 2 + 1]
			file.append(i)
	var tete := 0
	while tete < file.size():                          # de proche en proche dans l'eau et sur ses berges
		var i := file[tete]
		tete += 1
		var x := i % n
		var y := i / n
		for v: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
			if v.x < 0 or v.y < 0 or v.x >= n or v.y >= n:
				continue
			var j := v.y * n + v.x
			if not is_nan(niveaux[j]) or not (masque[j] == 1 or d_dehors[j] < MARGE):
				continue
			niveaux[j] = niveaux[i]
			courants[j * 2] = courants[i * 2]
			courants[j * 2 + 1] = courants[i * 2 + 1]
			file.append(j)
	for i: int in n * n:
		if is_nan(niveaux[i]):
			continue                                   # surface sans tracé connu : laissée de côté
		var dedans := signe[i]
		if dedans <= meilleur[i] or dedans < -MARGE:
			continue
		meilleur[i] = dedans
		carte[i * 3] = niveaux[i]
		carte[i * 3 + 1] = 0.0
		carte[i * 3 + 2] = dedans
		var bord := clampf(dedans / 15.0, 0.3, 1.0)    # plus lent près des berges
		courant[i * 2] = courants[i * 2] * bord
		courant[i * 2 + 1] = courants[i * 2 + 1] * bord
	return [carte, courant]


## Logique pure : vitesse type du courant au milieu du lit (m/s) d'après le genre et la demi-largeur :
## un ruisseau court vite mais pas fort, une grande rivière à environ 1 m/s, un canal presque pas.
static func vitesse_type(genre: String, demi_largeur: float) -> float:
	match genre:
		"canal":
			return 0.15
		"stream":
			return 0.5
	return clampf(0.6 + 0.02 * demi_largeur, 0.6, 1.2)  # rivière : plus large, plus fort


## Logique pure : part de mer de chaque point de la case k (n × n, ligne 0 au nord) : 1 là où l'eau touche
## la mer, puis de moins en moins en remontant l'eau, 0 à PORTEE_MER ; 0 aussi pour l'eau qui ne mène pas
## à la mer (canal derrière une digue). Calculée sur une grille plus grossière qui déborde de la case de
## PORTEE_MER (deux cases voisines trouvent la même chose sur leur bord commun), puis lissée.
## traces = [points (lon, lat), demi-largeur] ; surfaces = [anneaux, bornes] ; mers = case → octets de sa
## carte terre / mer (255 = mer). Vide si aucune eau ne touche la mer.
static func carte_part_mer(traces: Array, surfaces: Array, mers: Dictionary, k: Vector2i, n: int) -> PackedFloat32Array:
	if mers.is_empty():
		return PackedFloat32Array()                    # pas de carte terre / mer : pas de mer connue
	var r := rect(k)
	var cos_lat := maxf(0.05, cos(deg_to_rad(r.get_center().y)))
	var mx := GEO.METRES_PAR_DEGRE * cos_lat           # mètres par degré de longitude
	var my := GEO.METRES_PAR_DEGRE
	var g := r.grow_individual(PORTEE_MER / mx, PORTEE_MER / my, PORTEE_MER / mx, PORTEE_MER / my)   # case + 600 m
	var nc := POINTS_MER
	var cx := g.size.x * mx / nc                       # taille d'un point de la grille (m), est-ouest
	var cy := g.size.y * my / nc                       # nord-sud
	var eau := PackedByteArray()                       # 0 terre, 1 eau douce, 2 mer
	eau.resize(nc * nc)
	for s: Array in surfaces:                          # surfaces des rivières
		eau = TRAIT.peindre_dans(eau, s[0] as Array, g, nc, 1, s[1] as Rect2)
	for t: Array in traces:                            # tracés : les points à moins d'une demi-largeur (au moins le point traversé)
		var pts: PackedVector2Array = t[0]
		var dl: float = t[1]
		var rx := ceili(dl / cx)                       # demi-largeur en points de la grille
		var ry := ceili(dl / cy)
		for i: int in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var longueur := Vector2((b.x - a.x) * mx, (b.y - a.y) * my).length()
			var etapes := maxi(1, ceili(longueur / (0.5 * minf(cx, cy))))   # un relevé tous les demi-points
			for e: int in etapes + 1:
				var p := a.lerp(b, float(e) / etapes)
				var px := floori((p.x - g.position.x) / g.size.x * nc)
				var py := floori((g.end.y - p.y) / g.size.y * nc)
				for y: int in range(py - ry, py + ry + 1):
					for x: int in range(px - rx, px + rx + 1):
						if x >= 0 and y >= 0 and x < nc and y < nc:
							eau[y * nc + x] = 1
	var file := PackedInt32Array()                     # départs : les points de mer
	var dist := PackedFloat32Array()
	dist.resize(nc * nc)
	dist.fill(INF)
	for y: int in nc:
		for x: int in nc:
			var lon := g.position.x + (x + 0.5) / nc * g.size.x
			var lat := g.end.y - (y + 0.5) / nc * g.size.y
			var v := cle(lat, lon)                     # case de ce point
			if not mers.has(v):
				continue
			var octets: PackedByteArray = mers[v]
			var ix := clampi(int((lon - v.y * CASE) / CASE * PIXELS), 0, PIXELS - 1)
			var iy := clampi(int(((v.x + 1) * CASE - lat) / CASE * PIXELS), 0, PIXELS - 1)
			if octets.size() == PIXELS * PIXELS and octets[iy * PIXELS + ix] > 127:
				eau[y * nc + x] = 2
				dist[y * nc + x] = 0.0
				file.append(y * nc + x)
	if file.is_empty():
		return PackedFloat32Array()                    # pas de mer autour
	var tete := 0
	var touche := false                                # de l'eau douce touche-t-elle la mer ?
	while tete < file.size():                          # de proche en proche, seulement dans l'eau douce
		var i := file[tete]
		tete += 1
		var x := i % nc
		var y := i / nc
		for v: Vector3i in [Vector3i(x - 1, y, 0), Vector3i(x + 1, y, 0), Vector3i(x, y - 1, 1), Vector3i(x, y + 1, 1)]:
			if v.x < 0 or v.y < 0 or v.x >= nc or v.y >= nc:
				continue
			var j := v.y * nc + v.x
			var d := dist[i] + (cx if v.z == 0 else cy)
			if eau[j] != 1 or d >= dist[j] or d > PORTEE_MER:
				continue
			dist[j] = d
			file.append(j)
			touche = true
	if not touche:
		return PackedFloat32Array()                    # aucune eau douce ne mène à la mer
	var part := PackedFloat32Array()                   # part de mer sur la grille : 1 en mer, fondu dans l'eau douce
	part.resize(nc * nc)
	for i: int in nc * nc:
		part[i] = 1.0 - smoothstep(0.0, PORTEE_MER, dist[i]) if dist[i] < INF else 0.0
	for _passe: int in 2:                              # débordée de 2 points sur les berges (les bords de l'eau en ont besoin)
		var avant := part.duplicate()
		for y: int in nc:
			for x: int in nc:
				var i := y * nc + x
				if eau[i] != 0:
					continue
				var m := avant[i]
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var xx := x + dx
						var yy := y + dy
						if xx >= 0 and yy >= 0 and xx < nc and yy < nc and eau[yy * nc + xx] != 2:
							m = maxf(m, avant[yy * nc + xx])   # depuis l'eau douce (pas depuis la mer : le rivage n'en a pas besoin)
				part[i] = m
	var carte := PackedFloat32Array()                  # la case, lue en douceur dans la grille
	carte.resize(n * n)
	for y: int in n:
		var lat := r.end.y - (y + 0.5) / n * r.size.y
		var v := (g.end.y - lat) / g.size.y * nc - 0.5
		var y0 := clampi(floori(v), 0, nc - 2)
		var ty := clampf(v - y0, 0.0, 1.0)
		for x: int in n:
			var lon := r.position.x + (x + 0.5) / n * r.size.x
			var u := (lon - g.position.x) / g.size.x * nc - 0.5
			var x0 := clampi(floori(u), 0, nc - 2)
			var tx := clampf(u - x0, 0.0, 1.0)
			var i := y0 * nc + x0
			carte[y * n + x] = lerpf(lerpf(part[i], part[i + 1], tx), lerpf(part[i + nc], part[i + nc + 1], tx), ty)
	return carte


# Une case est prête : gardée sur le disque, sol à refaire.
func _finir(k: Vector2i, carte: PackedFloat32Array, nombre: int, mer: PackedFloat32Array = PackedFloat32Array(), courant: PackedFloat32Array = PackedFloat32Array()) -> void:
	_nombre[k] = nombre
	if carte.is_empty():
		_donnees.erase(k)
	else:
		_donnees[k] = carte
	if mer.is_empty():
		_mer.erase(k)
	else:
		_mer[k] = mer
	if courant.is_empty() or carte.is_empty():
		_courant.erase(k)
	else:
		_courant[k] = courant
	var f := FileAccess.open(DOSSIER + "%s_%d_%d.bin" % [VERSION, k.x, k.y], FileAccess.WRITE)
	if f != null:
		var a: Array = [nombre]                        # [nombre, carte, part de mer (vide si loin de la mer), courant], compressés
		if not carte.is_empty():
			a.append(carte.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
			a.append(PackedByteArray() if mer.is_empty() else mer.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
			a.append(courant.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
		f.store_var(a)
	_marquer_prete(k)


## Pour les essais (réponse fabriquée) : comme une réponse d'Overpass pour la case k.
func reponse(k: Vector2i, texte: String) -> void:
	var donnees: Variant = lire_rivieres(texte)
	if donnees != null:
		_occupees[k] = true
		_etats[k] = ATTENTE
		_traiter(k, donnees)


# --- Source principale : tuiles vectorielles (couches « waterway » et « water », classe river) ---

func _zone_tuiles(k: Vector2i) -> Rect2:
	return rect(k).grow(AUTOUR_TUILES / GEO.METRES_PAR_DEGRE)   # la case et 600 m autour (amont des tracés)


# Tracés et surfaces des tuiles de la zone, au même format que la réponse d'Overpass.
func _traiter_tuiles(k: Vector2i, zone: Rect2) -> void:
	var morceaux: Array = []                           # [genre, points coupés aux bornes de leur tuile]
	var surfaces: Array = []
	for o: Array in _osm.objets(zone, "waterway"):
		var genre := str((o[0] as Dictionary).get("class", ""))
		if not LARGEURS.has(genre) or int(o[1]) != 2:
			continue                                   # fossés, drains : trop petits
		for trace: PackedVector2Array in o[2]:
			for m: PackedVector2Array in couper_ligne(trace, o[3] as Rect2):
				morceaux.append([genre, m])
	for o: Array in _osm.objets(zone, "water"):
		if str((o[0] as Dictionary).get("class", "")) == "river" and int(o[1]) == 3:
			surfaces.append(["osm" + str(o[4]), o[2], o[3]])   # surface d'une grande rivière, bornes de sa tuile
	var lignes: Array = []
	for t: Array in recoller(morceaux, RACCORD / GEO.METRES_PAR_DEGRE):
		var pts: PackedVector2Array = t[1]
		var id := "t%d_%d_%d_%d" % [roundi(pts[0].x * 1e5), roundi(pts[0].y * 1e5), roundi(pts[pts.size() - 1].x * 1e5), roundi(pts[pts.size() - 1].y * 1e5)]
		lignes.append([id, t[0], float(LARGEURS[t[0]]) / 2.0, pts])
	_traiter(k, [lignes, surfaces])


## Logique pure : parties d'un tracé dans un rectangle (les tuiles se recouvrent un peu : chaque morceau
## n'est gardé que dans sa tuile, pour que les morceaux voisins se suivent sans doublon).
static func couper_ligne(pts: PackedVector2Array, r: Rect2) -> Array:
	var parties: Array = []
	var courant := PackedVector2Array()
	for i: int in range(1, pts.size()):
		var t := TRAIT._traverse(pts[i - 1], pts[i], r)   # (entrée, sortie) le long du segment, ou (-1, -1)
		if t.x < 0.0:
			if courant.size() >= 2:
				parties.append(courant)
			courant = PackedVector2Array()
			continue
		var a := pts[i - 1].lerp(pts[i], t.x)
		var b := pts[i - 1].lerp(pts[i], t.y)
		if courant.is_empty() or not courant[courant.size() - 1].is_equal_approx(a):
			if courant.size() >= 2:
				parties.append(courant)
			courant = PackedVector2Array([a])
		courant.append(b)
	if courant.size() >= 2:
		parties.append(courant)
	return parties


## Logique pure : recolle bout à bout les morceaux [genre, points] d'un même genre dont la fin touche
## le début d'un autre (à « tolerance » degrés près) ; renvoie les tracés recollés.
static func recoller(morceaux: Array, tolerance: float) -> Array:
	var restants: Array = morceaux.duplicate()
	var traces: Array = []
	while not restants.is_empty():
		var m: Array = restants.pop_back()
		var genre: String = m[0]
		var pts: PackedVector2Array = m[1]
		var progres := true
		while progres:
			progres = false
			for i: int in restants.size():
				var autre: Array = restants[i]
				var p: PackedVector2Array = autre[1]
				if str(autre[0]) != genre:
					continue
				if p[0].distance_to(pts[pts.size() - 1]) <= tolerance:     # continue après la fin
					pts.append_array(p.slice(1))
				elif p[p.size() - 1].distance_to(pts[0]) <= tolerance:   # vient avant le début
					var avant := p.slice(0, p.size() - 1)
					avant.append_array(pts)
					pts = avant
				else:
					continue
				restants.remove_at(i)
				progres = true
				break
		traces.append([genre, pts])
	return traces
