# Bâtiments en boîtes greybox (1.32.0) : chaque bâtiment des tuiles vectorielles OpenStreetMap (couche
# « building » des tuiles OpenMapTiles déjà gardées pour le sol réel) devient une boîte : murs droits sur son
# vrai contour, toit plat, à sa hauteur OSM (render_height, sinon height, sinon étages × 3 m, sinon 5 m).
# Choix de Thierry : formes simples d'abord ; les ruines et les détails viendront à la passe de beauté.
# - Lecture des tuiles dans un fil (une fois par tuile, gardée en mémoire en latitude / longitude : la
#   téléportation ne la rend pas fausse). Un bâtiment coupé par le bord d'une tuile n'en garde que sa part
#   (la tuile voisine donne l'autre) ; les cours intérieures (trous) sont couvertes pour l'instant.
# - Affichage par carreaux de CARREAU mètres : un maillage par carreau (un seul appel de dessin), construit
#   peu à peu dans BUDGET_MS par image, jusqu'à PROFIL « batiments ». Le pied suit le relief (enterré au
#   point le plus bas), le toit est à la hauteur du bâtiment au-dessus du sol moyen de ses coins.
# - Collisions : les murs bloquent (forme en triangles du carreau), seulement à moins de PROFIL « collisions ».
# - Portes (1.33.0) : chaque bâtiment assez grand a une porte (un trou dans le mur, PLAN.choisir_porte : le mur
#   tourné vers la route la plus proche de la couche « transportation », sinon le plus long). Son plancher est au
#   niveau du sol devant la porte. Ce qu'il faut pour l'intérieur (contour, plancher, toit, porte) est gardé par
#   carreau dans « interieurs » ; monde/interieurs.gd construit l'intérieur des bâtiments proches.
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distances (selon le déplacement)
const MVT := preload("res://noyau/mvt.gd")                # lecture des tuiles vectorielles
const TUILES_OSM := preload("res://noyau/tuiles_osm.gd")  # numéros, bornes et fichiers des tuiles
const CHARTE := preload("res://interface/charte.gd")      # couleurs des murs et des toits
const FORET := preload("res://monde/foret.gd")            # hasard fixe (nuance de chaque bâtiment)
const PLAN := preload("res://monde/plan_interieur.gd")    # porte et intérieurs (logique pure)
const TYPES := preload("res://monde/types_batiments.gd")  # (1.37.0) type deviné de chaque bâtiment
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # classes des voies (routes, chemins, rails)
const CHRONO := preload("res://monde/chrono.gd")          # (1.48.3) étapes lentes notées pour « saccades »

const CARREAU := 256.0                                    # côté d'un carreau de bâtiments (m)
const BUDGET_MS := 2                                      # temps de construction par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
const MORCEAU_COLLISION := 4000                           # (1.48.3) triangles donnés au moteur physique par image (≈ 2-4 ms)
const HAUTEUR_DEFAUT := 5.0                               # hauteur d'un bâtiment sans renseignement (m), comme OpenMapTiles
const HAUTEUR_ETAGE := 3.0                                # hauteur d'un étage (m)
const ENFOUI := 0.3                                       # le pied des murs descend sous le point le plus bas (m)
const COINS_RELEVES := 8                                  # nombre de coins dont on lit le relief au plus (pente)
const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de construire quand même
const AIRE_PORTE := 9.0                                   # pas de porte sous cette surface au sol (m²) : abris, cabanes
const SOUS_PLAFOND := 2.4                                 # pas de porte si le toit est à moins de ça au-dessus du plancher (m)
const DEVANT_PORTE := 0.6                                 # le plancher est au niveau du sol à cette distance devant la porte (m)

## Le nœud du relief (sol.gd) : altitude des pieds.
var sol: Node3D
## Les tuiles vectorielles (tuiles_osm.gd) : état des tuiles.
var tuiles_osm: Node
## Le joueur (on construit autour de lui).
var cible: Node3D
## Faux : bâtiments cachés (commande « batiments non »).
var active := true
## Distance voulue par la commande « batiments distance » (m) ; -1 = celle du profil.
var distance_voulue := -1.0
## Durée de calcul du dernier carreau (ms, commande « batiments »).
var duree_carreau := 0.0
## Augmente à chaque carreau posé ou retiré (monde/interieurs.gd revoit alors ses intérieurs).
var version := 0

var _tuiles := {}                                         # Vector2i → liste des bâtiments lus, ou numéro de la tâche en cours
var _boites := {}                                         # Vector2i (tuile) → tableau où le fil range sa liste
var _carreaux := {}                                       # Vector2i → {noeud, nombre, complet, corps, forme, faces}
var _chantier := {}                                       # carreau en cours ; vide = aucun
var _orphelins: Array[int] = []                           # (1.38.0) calculs de plans d'un carreau abandonné, à attendre
var _poses_orphelines: Array[int] = []                    # (1.48.3) maillages d'un carreau abandonné, à attendre
var _attente := {}                                        # Vector2i → instant (s) où le carreau a été voulu pour la 1re fois
var _materiau: StandardMaterial3D                         # matière commune (couleur des sommets)
var _materiau_vitres: StandardMaterial3D                  # (1.36.0) vitres : transparentes, brillantes
var _a_refaire := false                                   # vrai : tous les carreaux sont refaits (relief changé)


func _ready() -> void:
	_materiau = StandardMaterial3D.new()
	_materiau.vertex_color_use_as_albedo = true           # couleur de chaque mur et toit dans ses sommets
	_materiau.vertex_color_is_srgb = true                 # (couleurs de la charte, en sRGB)
	_materiau.roughness = 0.95                            # crépi, béton : mat
	_materiau.cull_mode = BaseMaterial3D.CULL_DISABLED    # (1.33.0) murs et toit vus aussi de l'intérieur, par la porte
	_materiau_vitres = StandardMaterial3D.new()
	_materiau_vitres.vertex_color_use_as_albedo = true    # teinte et transparence de la charte (alpha)
	_materiau_vitres.vertex_color_is_srgb = true
	_materiau_vitres.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # on voit à travers
	_materiau_vitres.roughness = 0.08                     # verre : reflets nets
	_materiau_vitres.metallic_specular = 0.9              # reflets marqués (le ciel s'y voit)
	_materiau_vitres.cull_mode = BaseMaterial3D.CULL_DISABLED   # vue des deux côtés


func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("batiments")


## (1.36.0) Distance jusqu'où les murs sont percés de vraies fenêtres (au-delà : aplats sombres).
func distance_fenetres() -> float:
	return PROFIL.valeur("fenetres")


## Efface tout (téléportation : l'origine change ; les tuiles lues restent, elles sont en latitude / longitude).
func vider() -> void:
	_abandonner()
	for cle: Vector2i in _carreaux.keys():
		_retirer(cle)
	_attente.clear()


## Refait peu à peu tous les carreaux (le relief a changé : côtes, lacs, rivières arrivés).
func refaire_tout() -> void:
	_a_refaire = true


func _process(_delta: float) -> void:
	if cible == null or sol == null or tuiles_osm == null:
		return
	visible = active
	_ranger_lectures()
	for g: int in _orphelins.duplicate():                 # (1.38.0) calculs abandonnés : attendus une fois finis
		if WorkerThreadPool.is_group_task_completed(g):
			WorkerThreadPool.wait_for_group_task_completion(g)
			_orphelins.erase(g)
	for t: int in _poses_orphelines.duplicate():          # (1.48.3) maillages abandonnés : attendus une fois finis
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			_poses_orphelines.erase(t)
	var d := distance()
	var p := Vector2(cible.position.x, cible.position.z)
	# 1. Carreaux trop loin (un carreau de marge) : retirés.
	for cle: Vector2i in _carreaux.keys():
		if _distance_carreau(cle, p) > d + CARREAU:
			_retirer(cle)
	# 1 bis (1.36.0). Carreaux à repercer : fin de près, simple de loin (demi-carreau de marge : pas de va-et-vient).
	var df := distance_fenetres()
	for cle: Vector2i in _carreaux:
		var b: Dictionary = _carreaux[cle]
		var dc := _distance_carreau(cle, p)
		var fin: bool = b.get("fin", false)
		if (fin and dc > df + CARREAU * 0.5) or (not fin and dc <= df):
			b["complet"] = false                          # refait à son tour avec l'autre finesse
	if _a_refaire:
		_a_refaire = false
		for cle: Vector2i in _carreaux:
			_carreaux[cle]["complet"] = false             # refait quand son tour revient
		_abandonner()
	_suivre_collisions(p)
	if not active:
		return
	if not _chantier.is_empty() and _distance_carreau(_chantier["cle"], p) > d:
		_abandonner()                                     # plus voulu
	var budget := BUDGET_CHARGEMENT_MS if bool(cible.get("gele")) else BUDGET_MS
	var fin_us := Time.get_ticks_usec() + budget * 1000
	# 2. Prochain carreau : le plus proche des absents ou incomplets dont les tuiles sont lues.
	if _chantier.is_empty():
		var centre := Vector2i(floori(p.x / CARREAU), floori(p.y / CARREAU))
		var r := int(ceil(d / CARREAU))
		var meilleur := Vector2i.MAX
		var meilleure_d := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cle := centre + Vector2i(dx, dz)
				var dc := _distance_carreau(cle, p)
				if dc > d or dc >= meilleure_d:
					continue
				if _carreaux.has(cle) and bool(_carreaux[cle]["complet"]):
					continue
				if not _pret(cle):
					continue
				meilleur = cle
				meilleure_d = dc
		if meilleur != Vector2i.MAX:
			_commencer(meilleur)
	# 3. Construction dans le temps permis.
	if not _chantier.is_empty():
		_avancer(fin_us)


# Distance (m) du joueur au plus proche point d'un carreau.
func _distance_carreau(cle: Vector2i, p: Vector2) -> float:
	var x0 := cle.x * CARREAU
	var z0 := cle.y * CARREAU
	var dx := maxf(0.0, maxf(x0 - p.x, p.x - (x0 + CARREAU)))
	var dz := maxf(0.0, maxf(z0 - p.y, p.y - (z0 + CARREAU)))
	return sqrt(dx * dx + dz * dz)


# Rectangle (longitude, latitude) d'un carreau.
func _rect(cle: Vector2i) -> Rect2:
	var no := GEO.lat_lon(cle.x * CARREAU, cle.y * CARREAU)              # coin nord-ouest (lat, lon)
	var se := GEO.lat_lon((cle.x + 1) * CARREAU, (cle.y + 1) * CARREAU)  # coin sud-est
	return Rect2(no.y, se.x, se.y - no.y, no.x - se.x)


# Vrai quand on peut construire ce carreau : ses tuiles OSM lues (ou introuvables), le relief là (ou attendu assez).
func _pret(cle: Vector2i) -> bool:
	for t: Vector2i in TUILES_OSM.tuiles_de(_rect(cle)):
		if not _lue(t):
			return false
	var t0: float = _attente.get_or_add(cle, Time.get_ticks_msec() / 1000.0)
	var x := (cle.x + 0.5) * CARREAU
	var z := (cle.y + 0.5) * CARREAU
	return int(sol.altitude.etat(x, z)) != 0 or Time.get_ticks_msec() / 1000.0 - t0 > ATTENTE_MAX


# Vrai si les bâtiments de cette tuile sont lus (ou s'il n'y en aura pas : tuile introuvable) ; lance la lecture sinon.
func _lue(t: Vector2i) -> bool:
	if _tuiles.has(t):
		return _tuiles[t] is Array                        # sinon : lecture en cours (numéro de tâche)
	var e: int = tuiles_osm.etat(t)                       # 0 en route, 1 gardée, 2 introuvable
	if e == 2:
		_tuiles[t] = []                                   # pas de tuile : pas de bâtiments ici
		return true
	if e == 0:
		return false
	var fichier := TUILES_OSM.DOSSIER + "%d_%d_%d.pbf" % [TUILES_OSM.ZOOM, t.x, t.y]
	var boite: Array = []
	_boites[t] = boite
	_tuiles[t] = WorkerThreadPool.add_task(_tache_lire.bind(t, fichier, boite))
	return false


# Lectures finies : rangées.
func _ranger_lectures() -> void:
	for t: Vector2i in _boites.keys():
		var tache: int = _tuiles[t]
		if not WorkerThreadPool.is_task_completed(tache):
			continue
		WorkerThreadPool.wait_for_task_completion(tache)
		var boite: Array = _boites[t]
		_tuiles[t] = boite[0] if not boite.is_empty() else []
		_boites.erase(t)


# (Fil) Bâtiments d'une tuile : [contour (longitude, latitude), hauteur, hauteur du bas, centre (lon, lat), graine].
func _tache_lire(t: Vector2i, fichier: String, boite: Array) -> void:
	var octets := FileAccess.get_file_as_bytes(fichier)
	if octets.is_empty():
		boite.append([])
		return
	boite.append(lire_batiments(MVT.lire(octets, PackedStringArray(["building", "transportation", "poi", "landuse"])), t))


## Logique pure : bâtiments d'une tuile déjà décodée. Chaque contour extérieur (les trous sont ignorés) est
## coupé aux bornes de la tuile (le reste vient de la tuile voisine). Élément : [contour en (longitude,
## latitude), hauteur (m), hauteur du bas (m), centre (longitude, latitude), graine, mur de la porte (numéro
## dans le contour, -1 = pas de porte), numéro OSM, murs de coupure de tuile (1 par mur, 1.36.0), voisins
## collés par mur (1.36.1, voir PLAN.murs_mitoyens), type (1.37.0, TYPES : d'après les points d'intérêt de la
## couche « poi » posés dedans, la zone « landuse » sous son centre et sa taille)].
static func lire_batiments(couches: Dictionary, t: Vector2i) -> Array:
	var liste: Array = []
	if not couches.has("building"):
		return liste
	var c: Dictionary = couches["building"]
	var et: int = c["etendue"]
	# Routes et chemins (pas les rails ni les tunnels), rangés par cases pour trouver vite la plus proche d'un mur.
	var lignes: Array = []
	if couches.has("transportation"):
		var tr: Dictionary = couches["transportation"]
		for o: Dictionary in tr["objets"]:
			var tags: Dictionary = o["tags"]
			var classe := str(tags.get("class", ""))
			if int(o["genre"]) != MVT.LIGNE or not SOL_REEL.VOIES.has(classe) or str(tags.get("brunnel", "")) == "tunnel":
				continue
			var voie: Array = SOL_REEL.VOIES[classe]
			if int(voie[1]) == SOL_REEL.RAIL:
				continue                                  # on n'entre pas par la voie ferrée
			var echelle := float(et) / float(int(tr["etendue"]))   # (même étendue en pratique)
			for l: PackedVector2Array in o["geometrie"]:
				var ligne := PackedVector2Array()
				for q: Vector2 in l:
					ligne.append(q * echelle)
				lignes.append(ligne)
	var routes := PLAN.ranger_routes(lignes)
	var lat_milieu := TUILES_OSM.en_lon_lat(Vector2(et * 0.5, et * 0.5), t, et).y
	var metres := 40075016.7 * cos(deg_to_rad(lat_milieu)) / float(1 << TUILES_OSM.ZOOM) / float(et)   # mètres par unité de tuile
	var carre := PackedVector2Array([Vector2(0, 0), Vector2(et, 0), Vector2(et, et), Vector2(0, et)])   # bornes de la tuile
	var morceaux: Array = []                              # [contour (unités de tuile), hauteur, bas, id] de chaque morceau
	for o: Dictionary in c["objets"]:
		if int(o["genre"]) != MVT.SURFACE:
			continue
		var tags: Dictionary = o["tags"]
		if str(tags.get("hide_3d", "")) == "true":
			continue                                      # morceau déjà compté dans un autre (OpenMapTiles)
		var haut := hauteur_osm(tags)
		var bas := minf(str(tags.get("render_min_height", "0")).to_float(), haut - 1.0)   # bâtiment sur pilotis (passage couvert)
		var anneaux: Array = o["geometrie"]
		if anneaux.is_empty():
			continue
		var sens_exterieur := signf(aire(anneaux[0] as PackedVector2Array))   # le 1er anneau est un contour ; les trous ont le sens inverse
		for anneau: PackedVector2Array in anneaux:
			if anneau.size() < 4 or signf(aire(anneau)) != sens_exterieur:
				continue                                  # trou (cour intérieure) ou anneau dégénéré
			for brut: PackedVector2Array in Geometry2D.intersect_polygons(anneau, carre):
				var morceau := PLAN.nettoyer(brut, 0.5 / metres)   # sans murs de moins de 0,5 m
				if morceau.size() >= 3:
					morceaux.append([morceau, haut, bas, int(o["id"]), TYPES.hauteur_absente(tags)])
	# (1.36.1) Murs collés à un autre bâtiment (maisons de ville, bâtiment en plusieurs parties) : ni porte ni
	# fenêtre de ce côté-là. Relevé tous les 0,5 m, voisin cherché à 0,8 m devant le mur.
	var contours: Array = []
	for m: Array in morceaux:
		contours.append(m[0])
	var mitoyens := PLAN.murs_mitoyens(contours, 0.5 / metres, PLAN.ECART_MITOYEN / metres)
	# (1.37.0) Indices du type : points d'intérêt [position, classe, sous-classe] et zones [anneaux, boîte, classe].
	var interets: Array = []
	if couches.has("poi"):
		var cp: Dictionary = couches["poi"]
		var echelle_p := float(et) / float(int(cp["etendue"]))
		for o: Dictionary in cp["objets"]:
			if int(o["genre"]) != MVT.POINT:
				continue
			var tags: Dictionary = o["tags"]
			for trace: PackedVector2Array in o["geometrie"]:
				for q: Vector2 in trace:
					interets.append([q * echelle_p, str(tags.get("class", "")), str(tags.get("subclass", ""))])
	var zones: Array = []
	if couches.has("landuse"):
		var cl: Dictionary = couches["landuse"]
		var echelle_l := float(et) / float(int(cl["etendue"]))
		for o: Dictionary in cl["objets"]:
			if int(o["genre"]) != MVT.SURFACE:
				continue
			var anneaux_l: Array = []
			var boite_l := Rect2()
			var premier := true                           # le premier point ouvre la boîte
			for anneau: PackedVector2Array in o["geometrie"]:
				var a2 := PackedVector2Array()
				for q: Vector2 in anneau:
					a2.append(q * echelle_l)              # même échelle que les bâtiments
					boite_l = Rect2(q * echelle_l, Vector2.ZERO) if premier else boite_l.expand(q * echelle_l)
					premier = false
				anneaux_l.append(a2)
			zones.append([anneaux_l, boite_l, str((o["tags"] as Dictionary).get("class", ""))])
	for k in morceaux.size():
		var morceau: PackedVector2Array = morceaux[k][0]
		var haut: float = morceaux[k][1]
		var bas: float = morceaux[k][2]
		var id: int = morceaux[k][3]
		var porte := -1
		if bas <= 0.0 and absf(aire(morceau)) * metres * metres >= AIRE_PORTE:
			porte = PLAN.choisir_porte(morceau, routes, float(et), metres, mitoyens[k])
		var ll := PackedVector2Array()
		var centre := Vector2.ZERO
		for q: Vector2 in morceau:
			var p := TUILES_OSM.en_lon_lat(q, t, et)
			ll.append(p)
			centre += p
		var surface := absf(aire(morceau)) * metres * metres   # surface au sol (m²)
		var interet := interet_dans(morceau, interets)
		var usage := zone_sous(morceau, zones)
		var type := TYPES.deviner(surface, haut, interet, usage)
		var inventee: bool = morceaux[k][4]
		if inventee:                                       # (1.38.1) hauteur absente d'OSM : inventée selon le type
			var collee := false
			for t_mur: PackedFloat32Array in (mitoyens[k] as Array):
				collee = collee or not t_mur.is_empty()
			haut = TYPES.hauteur_inventee(type, surface, id & 0xffff, collee)
			type = TYPES.deviner(surface, haut, interet, usage)
		liste.append([ll, haut, maxf(0.0, bas), centre / morceau.size(), id & 0xffff, porte, id,
			PLAN.murs_coupes(morceau, float(et)),          # (1.36.0) murs de coupure de tuile : pas de fenêtres
			mitoyens[k],                                   # (1.36.1) places des voisins collés, par mur
			type,                                          # (1.37.0) type deviné
			inventee])                                     # (1.38.1) hauteur inventée (absente d'OSM)
	return liste


## Logique pure (1.37.0) : [classe, sous-classe] du premier point d'intérêt posé dans le contour, sinon [].
## Un point d'intérêt reconnu par TYPES passe avant les autres (un café dans un hôtel : l'hôtel compte).
static func interet_dans(contour: PackedVector2Array, interets: Array) -> Array:
	var boite := Rect2(contour[0], Vector2.ZERO)
	for q: Vector2 in contour:
		boite = boite.expand(q)
	var r: Array = []
	for i: Array in interets:
		var p: Vector2 = i[0]
		if not boite.has_point(p) or not Geometry2D.is_point_in_polygon(p, contour):
			continue                                      # pas dans ce bâtiment
		if TYPES.POI.has(str(i[2])) or TYPES.POI.has(str(i[1])):
			return [i[1], i[2]]                           # indice utile : on s'arrête
		if r.is_empty():
			r = [i[1], i[2]]
	return r


## Logique pure (1.37.0) : classe de la zone « landuse » sous le centre du contour ("" sans). Anneaux pris en
## pair-impair (une cour exclue d'une zone n'en fait pas partie).
static func zone_sous(contour: PackedVector2Array, zones: Array) -> String:
	var c := Vector2.ZERO
	for q: Vector2 in contour:
		c += q
	c /= contour.size()
	for z: Array in zones:
		var boite: Rect2 = z[1]
		if not boite.grow(0.01).has_point(c):
			continue
		var dedans := false
		for anneau: PackedVector2Array in z[0]:
			if anneau.size() >= 3 and Geometry2D.is_point_in_polygon(c, anneau):
				dedans = not dedans
		if dedans:
			return z[2]
	return ""


## Logique pure : aire signée d'un anneau (formule du lacet) ; le signe donne le sens de parcours.
static func aire(anneau: PackedVector2Array) -> float:
	var s := 0.0
	var n := anneau.size()
	for i in n:
		var a := anneau[i]
		var b := anneau[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## Logique pure : hauteur d'un bâtiment d'après ses étiquettes (OpenMapTiles : render_height ; OSM : height,
## building:levels), sinon HAUTEUR_DEFAUT.
static func hauteur_osm(tags: Dictionary) -> float:
	for cle: String in ["render_height", "height"]:
		if tags.has(cle):
			var h := str(tags[cle]).replace("m", "").strip_edges().to_float()
			if h > 0.5:
				return h
	if tags.has("building:levels"):
		var n := str(tags["building:levels"]).to_float()
		if n > 0.0:
			return n * HAUTEUR_ETAGE + 1.0                # étages + toit
	return HAUTEUR_DEFAUT


# Prépare un carreau : les bâtiments dont le centre y tombe.
func _commencer(cle: Vector2i) -> void:
	var r := _rect(cle)
	var liste: Array = []
	for t: Vector2i in TUILES_OSM.tuiles_de(r):
		var lus: Array = _tuiles.get(t, [])
		for b: Array in lus:
			var c: Vector2 = b[3]
			if r.has_point(c):
				liste.append(b)
	_chantier = {"cle": cle, "liste": liste, "k": 0, "sommets": PackedVector3Array(), "normales": PackedVector3Array(),
		"couleurs": PackedColorArray(), "debut": Time.get_ticks_usec(), "duree": 0, "interieurs": [],
		"fin": _distance_carreau(cle, Vector2(cible.position.x, cible.position.z)) <= distance_fenetres(),
		"vitres_s": PackedVector3Array(), "vitres_n": PackedVector3Array(), "vitres_c": PackedColorArray(),
		"centre": Vector3((cle.x + 0.5) * CARREAU, 0.0, (cle.y + 0.5) * CARREAU), "mesures": [], "groupe": -1}


# Construit des bâtiments jusqu'à fin_us (µs), puis pose le carreau. Trois temps : mesures (relief), puis pour
# un carreau fin les plans et fenêtres pièce par pièce dans des fils (1.38.0), puis les maillages.
func _avancer(fin_us: int) -> void:
	var c := _chantier
	var t0 := Time.get_ticks_usec()
	var liste: Array = c["liste"]
	var mesures: Array = c["mesures"]
	var centre: Vector3 = c["centre"]
	if mesures.size() < liste.size():                     # 1. mesures
		while mesures.size() < liste.size():
			mesures.append(_mesurer(liste[mesures.size()], centre))
			if Time.get_ticks_usec() > fin_us:
				break
		c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
		if mesures.size() < liste.size() or not bool(c["fin"]):
			return
		c["groupe"] = WorkerThreadPool.add_group_task(_tache_plans.bind(liste, mesures, centre), liste.size())
		return
	if c.has("pose"):                                     # 4. (1.48.3) maillages faits dans un fil : posés une fois finis
		if WorkerThreadPool.is_task_completed(int(c["pose"])):
			WorkerThreadPool.wait_for_task_completion(int(c["pose"]))
			_poser()
		return
	if int(c["groupe"]) >= 0:                             # 2. plans dans les fils : on attend qu'ils aient fini
		if not WorkerThreadPool.is_group_task_completed(int(c["groupe"])):
			return
		WorkerThreadPool.wait_for_group_task_completion(int(c["groupe"]))
		c["groupe"] = -1
	var k: int = c["k"]                                   # 3. maillages
	var sommets: PackedVector3Array = c["sommets"]        # (copies locales, remises en place à la fin)
	var normales: PackedVector3Array = c["normales"]
	var couleurs: PackedColorArray = c["couleurs"]
	var vitres_s: PackedVector3Array = c["vitres_s"]
	var vitres_n: PackedVector3Array = c["vitres_n"]
	var vitres_c: PackedColorArray = c["vitres_c"]
	while k < liste.size():
		var tb := Time.get_ticks_usec()                   # (1.48.3) un bâtiment trop long est noté
		_boite(liste[k], mesures[k], centre, sommets, normales, couleurs, c["interieurs"], bool(c["fin"]), vitres_s, vitres_n, vitres_c)
		k += 1
		CHRONO.etape("Batiments boite", tb)
		if Time.get_ticks_usec() > fin_us:
			break
	c["k"] = k
	c["sommets"] = sommets
	c["normales"] = normales
	c["couleurs"] = couleurs
	c["vitres_s"] = vitres_s
	c["vitres_n"] = vitres_n
	c["vitres_c"] = vitres_c
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if k >= liste.size():
		var boite: Array = []                             # (1.48.3) le fil y dépose maillages et triangles
		c["boite"] = boite
		c["pose"] = WorkerThreadPool.add_task(_preparer_pose.bind(sommets, normales, couleurs, vitres_s, vitres_n, vitres_c, boite), false, "Maillage des bâtiments")


# (Fil) Plan du bâtiment i d'un carreau (chaque tâche n'écrit que dans ses propres mesures).
static func _tache_plans(i: int, liste: Array, mesures: Array, centre: Vector3) -> void:
	calculer_plan(liste[i], mesures[i], centre)


# Abandonne le carreau en cours ; ses plans encore en calcul seront attendus plus tard.
func _abandonner() -> void:
	if not _chantier.is_empty() and int(_chantier.get("groupe", -1)) >= 0:
		_orphelins.append(int(_chantier["groupe"]))
	if _chantier.has("pose"):
		_poses_orphelines.append(int(_chantier["pose"]))   # (1.48.3) maillages en calcul : attendus plus tard
	_chantier = {}


# Mesures d'un bâtiment (relief lu ici, sur le fil principal) : contour depuis le centre du carreau, pied, toit,
# porte et plancher. Vide si le relief manque.
func _mesurer(b: Array, centre: Vector3) -> Dictionary:
	var ll: PackedVector2Array = b[0]
	var haut: float = b[1]
	var bas_osm: float = b[2]
	var points := PackedVector2Array()                    # contour en mètres (x, z) depuis le centre du carreau
	for q: Vector2 in ll:
		var p := GEO.xz(q.y, q.x)
		points.append(Vector2(p.x - centre.x, p.y - centre.z))
	# Relief sous quelques coins : le plus bas (pied) et la moyenne (sol du toit).
	var pas_coins := maxi(1, ceili(points.size() / float(COINS_RELEVES)))
	var bas_sol := INF
	var somme := 0.0
	var n := 0
	for i in range(0, points.size(), pas_coins):
		var h: float = sol.altitude.hauteur(points[i].x + centre.x, points[i].y + centre.z)
		bas_sol = minf(bas_sol, h)
		somme += h
		n += 1
	if n == 0 or bas_sol < -50.0:
		return {}                                         # (relief absent)
	var sol_moyen := somme / n
	var toit := sol_moyen + haut
	var pied := bas_sol - ENFOUI if bas_osm <= 0.0 else sol_moyen + bas_osm
	# Porte : sur le mur choisi à la lecture, plancher au niveau du sol juste devant elle.
	var m := points.size()
	var porte: int = b[5] if b.size() > 5 else -1
	var normales_murs := PLAN.normales_dehors(points)     # normale vers l'extérieur de chaque mur
	var bords := PackedVector2Array()                     # extrémités de la porte (d0 côté du point « porte »)
	var plancher := pied
	if porte >= 0 and porte < m and normales_murs[porte] != Vector2.ZERO:
		bords = PLAN.ouverture(points[porte], points[(porte + 1) % m], PLAN.LARGEUR_PORTE)
		if not bords.is_empty():
			var devant := (bords[0] + bords[1]) * 0.5 + normales_murs[porte] * DEVANT_PORTE
			plancher = float(sol.altitude.hauteur(devant.x + centre.x, devant.y + centre.z)) + 0.02
			plancher = maxf(plancher, pied + 0.1)         # (jamais sous le pied des murs)
			if toit - plancher < SOUS_PLAFOND:
				bords = PackedVector2Array()              # trop bas sous le toit (relief en pente) : pas de porte
	return {"points": points, "toit": toit, "pied": pied, "plancher": plancher, "bords": bords, "porte": porte,
		"normales_murs": normales_murs}


## (Fil, 1.38.0) Plan et fenêtres pièce par pièce d'un bâtiment à porte (mesures « mz », complétées par
## « plan » et « fenetres »). Même calcul que l'intérieur (interieurs.gd), qui reprend ce plan.
static func calculer_plan(b: Array, mz: Dictionary, centre: Vector3) -> void:
	if mz.is_empty() or (mz["bords"] as PackedVector2Array).is_empty():
		return                                            # pas de porte : pas d'intérieur
	var decalage := Vector2(centre.x, centre.z)
	var pts := PackedVector2Array()                       # contour en mètres du monde
	for q: Vector2 in (mz["points"] as PackedVector2Array):
		pts.append(q + decalage)
	var bords: PackedVector2Array = mz["bords"]
	var bords_monde := PackedVector2Array([bords[0] + decalage, bords[1] + decalage])
	var dedans := PLAN.decaler(pts, PLAN.normales_dehors(pts), PLAN.EPAISSEUR)
	if Geometry2D.triangulate_polygon(dedans).is_empty():
		return                                            # contour emmêlé : pas de plan (comme l'intérieur)
	var type: int = b[9] if b.size() > 9 else TYPES.MAISON
	var plancher: float = mz["plancher"]
	var plafond: float = float(mz["toit"]) - PLAN.SOUS_TOIT
	var pl := PLAN.plan(dedans, bords_monde, int(b[4]), plafond - plancher, [], type)
	var coupes: PackedByteArray = b[7] if b.size() > 7 else PackedByteArray()
	var mitoyens: Array = b[8] if b.size() > 8 else []
	mz["fenetres"] = PLAN.fenetres_pieces(pts, dedans, coupes, int(mz["porte"]), bords_monde, plancher, int(b[4]), mitoyens, pl)
	mz["plan"] = pl


# Une boîte : murs sur le contour (du pied enterré au toit), toit plat triangulé. Coordonnées depuis le centre du carreau.
# Un bâtiment avec porte ajoute à « interieurs » ce qu'il faut pour construire son intérieur (voir _poser).
# fines (1.36.0) : fenêtres percées (vitres dans vitres_s/n/c, surface transparente à part) ; sinon aplats.
func _boite(b: Array, mz: Dictionary, centre: Vector3, sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, interieurs: Array,
		fines: bool, vitres_s: PackedVector3Array, vitres_n: PackedVector3Array, vitres_c: PackedColorArray) -> void:
	if mz.is_empty():
		return                                            # (relief absent)
	var graine: int = b[4]
	var type: int = b[9] if b.size() > 9 else TYPES.MAISON   # (1.37.0) type deviné
	var points: PackedVector2Array = mz["points"]
	var toit: float = mz["toit"]
	var pied: float = mz["pied"]
	var plancher: float = mz["plancher"]
	var bords: PackedVector2Array = mz["bords"]
	var porte: int = mz["porte"]
	var bas_osm: float = b[2]
	var m := points.size()
	var normales_murs: PackedVector2Array = mz["normales_murs"]
	var nuance := lerpf(0.88, 1.08, FORET.alea(graine, 0, 71))   # murs plus clairs ou plus sombres
	var mur := Color(CHARTE.BATI_MUR.r * nuance, CHARTE.BATI_MUR.g * nuance, CHARTE.BATI_MUR.b * nuance)
	var dessus := CHARTE.BATI_TOIT * lerpf(0.9, 1.1, FORET.alea(graine, 0, 72))
	dessus.a = 1.0
	# Fenêtres et balcons (1.36.0) : seulement sur les bâtiments à porte (ceux qui ont un intérieur), calculés
	# d'après le contour comme l'intérieur (mêmes étages). De près (carreau « fin »), les murs sont percés, avec
	# embrasures et vitres ; de loin, une fenêtre n'est qu'un aplat sombre posé sur le mur.
	var par_mur := {}                                     # numéro du mur → liste de [Rect2, balcon]
	var fenetres: Array = []
	if not bords.is_empty():
		var coupes: PackedByteArray = b[7] if b.size() > 7 else PackedByteArray()
		var mitoyens: Array = b[8] if b.size() > 8 else []
		if mz.has("fenetres"):                            # (1.38.0) posées pièce par pièce (carreau fin, calculées dans un fil)
			fenetres = mz["fenetres"]
		else:                                             # de loin : réparties régulièrement d'après le contour
			fenetres = PLAN.fenetres(points, coupes, porte, bords, plancher, toit - PLAN.SOUS_TOIT, graine, mitoyens, type)
		for f: Array in fenetres:
			var i_mur: int = f[0]
			if not par_mur.has(i_mur):
				par_mur[i_mur] = []
			(par_mur[i_mur] as Array).append([f[1], f[2]])
	# Murs : normale vers l'extérieur (vérifiée par un point juste devant le mur : le sens des contours varie).
	for i in m:
		var a := points[i]
		var e := points[(i + 1) % m]
		if normales_murs[i] == Vector2.ZERO:
			continue
		var n2 := normales_murs[i]
		var nm := Vector3(n2.x, 0.0, n2.y)
		var dir := (e - a).normalized()                   # le long du mur
		var longueur := a.distance_to(e)
		var ouvertures: Array = []                        # trous du mur : Rect2(début le long du mur, bas, largeur, hauteur)
		if i == porte and not bords.is_empty():
			ouvertures.append(Rect2(a.distance_to(bords[0]), plancher, bords[0].distance_to(bords[1]), PLAN.HAUTEUR_PORTE))
		var du_mur: Array = par_mur.get(i, [])
		if fines:
			for f: Array in du_mur:
				ouvertures.append(f[0])                   # de près : les fenêtres sont des trous
		for r: Rect2 in PLAN.pans(longueur, pied, toit, ouvertures):
			_mur(sommets, normales, couleurs, a + dir * r.position.x, a + dir * r.end.x, r.position.y, r.end.y, nm, mur)
		for f: Array in du_mur:
			var o: Rect2 = f[0]
			var balcon: bool = f[1]
			var q0 := a + dir * o.position.x              # bords de la fenêtre sur le nu du mur
			var q1 := a + dir * o.end.x
			var y0 := o.position.y
			var y1 := o.end.y
			if fines:
				var i0 := q0 - n2 * PLAN.EPAISSEUR        # mêmes bords sur le nu intérieur
				var i1 := q1 - n2 * PLAN.EPAISSEUR
				_mur(sommets, normales, couleurs, q0, i0, y0, y1, Vector3(dir.x, 0.0, dir.y), mur)     # tableau côté q0
				_mur(sommets, normales, couleurs, q1, i1, y0, y1, Vector3(-dir.x, 0.0, -dir.y), mur)   # tableau côté q1
				_quad_plat(sommets, normales, couleurs, q0, q1, i1, i0, y1, Vector3.DOWN, mur)        # dessous du linteau
				_quad_plat(sommets, normales, couleurs, q0, q1, i1, i0, y0, Vector3.UP, mur)          # appui (seuil d'un balcon)
				if not balcon:                            # vitre en retrait du nu du mur (porte-fenêtre de balcon : ouverte)
					var v0 := q0 - n2 * PLAN.VITRE_RETRAIT
					var v1 := q1 - n2 * PLAN.VITRE_RETRAIT
					_mur(vitres_s, vitres_n, vitres_c, v0, v1, y0, y1, nm, CHARTE.BATI_VITRE)
			else:
				_mur(sommets, normales, couleurs, q0 + n2 * 0.02, q1 + n2 * 0.02, y0, y1, nm, CHARTE.BATI_VITRE_LOIN)   # aplat sombre
			if balcon:
				_balcon(sommets, normales, couleurs, q0, q1, n2, y0)
	if not bords.is_empty():
		var monde_pts := PackedVector2Array()             # contour en mètres du monde (x, z)
		for q: Vector2 in points:
			monde_pts.append(q + Vector2(centre.x, centre.z))
		interieurs.append({"points": monde_pts, "plancher": plancher, "toit": toit, "porte": porte,
			"bords": PackedVector2Array([bords[0] + Vector2(centre.x, centre.z), bords[1] + Vector2(centre.x, centre.z)]),
			"id": b[6], "graine": graine, "fenetres": fenetres, "type": type, "plan": mz.get("plan", {})})
	# Toit plat.
	var tris := Geometry2D.triangulate_polygon(points)
	for i in range(0, tris.size(), 3):
		var p0 := points[tris[i]]
		var p1 := points[tris[i + 1]]
		var p2 := points[tris[i + 2]]
		_triangle(sommets, normales, couleurs, Vector3(p0.x, toit, p0.y), Vector3(p1.x, toit, p1.y), Vector3(p2.x, toit, p2.y), Vector3.UP, dessus)
	if bas_osm > 0.0:                                     # dessous visible (bâtiment sur pilotis)
		for i in range(0, tris.size(), 3):
			var p0 := points[tris[i]]
			var p1 := points[tris[i + 1]]
			var p2 := points[tris[i + 2]]
			_triangle(sommets, normales, couleurs, Vector3(p0.x, pied, p0.y), Vector3(p1.x, pied, p1.y), Vector3(p2.x, pied, p2.y), Vector3.DOWN, mur)


# Un pan de mur rectangulaire de a à e (x, z), de la hauteur y0 à y1, tourné vers « n ».
static func _mur(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector2, e: Vector2, y0: float, y1: float, n: Vector3, couleur: Color) -> void:
	if y1 - y0 < 0.001 or a.distance_squared_to(e) < 1e-6:
		return                                            # pan vide
	var a0 := Vector3(a.x, y0, a.y)
	var a1 := Vector3(a.x, y1, a.y)
	var e0 := Vector3(e.x, y0, e.y)
	var e1 := Vector3(e.x, y1, e.y)
	_triangle(sommets, normales, couleurs, a0, e0, e1, n, couleur)
	_triangle(sommets, normales, couleurs, a0, e1, a1, n, couleur)


# Un quadrilatère horizontal p0 p1 p2 p3 (x, z) à la hauteur y, tourné vers « n » (haut ou bas).
static func _quad_plat(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, y: float, n: Vector3, couleur: Color) -> void:
	_triangle(sommets, normales, couleurs, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), n, couleur)
	_triangle(sommets, normales, couleurs, Vector3(p0.x, y, p0.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y), n, couleur)


# Balcon (1.36.0) devant la porte-fenêtre q0 → q1 (nu du mur), dehors = n2, dessus de la dalle à y (plancher de
# l'étage) : dalle qui dépasse la porte-fenêtre de chaque côté, garde-corps plein sur trois côtés.
static func _balcon(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, q0: Vector2, q1: Vector2, n2: Vector2, y: float) -> void:
	var dir := (q1 - q0).normalized()                     # le long du mur
	var b0 := q0 - dir * PLAN.BALCON_DEBORD               # contre le mur
	var b1 := q1 + dir * PLAN.BALCON_DEBORD
	var f0 := b0 + n2 * PLAN.BALCON_PROFONDEUR            # devant
	var f1 := b1 + n2 * PLAN.BALCON_PROFONDEUR
	var yb := y - PLAN.BALCON_DALLE                       # dessous de la dalle
	var yh := y + PLAN.GARDE_CORPS                        # haut du garde-corps
	var nd := Vector3(n2.x, 0.0, n2.y)
	var cd := Vector3(dir.x, 0.0, dir.y)
	_quad_plat(sommets, normales, couleurs, b0, b1, f1, f0, y, Vector3.UP, CHARTE.BATI_BALCON)      # dessus
	_quad_plat(sommets, normales, couleurs, b0, b1, f1, f0, yb, Vector3.DOWN, CHARTE.BATI_BALCON)   # dessous
	_mur(sommets, normales, couleurs, f0, f1, yb, y, nd, CHARTE.BATI_BALCON)                        # chants
	_mur(sommets, normales, couleurs, b0, f0, yb, y, -cd, CHARTE.BATI_BALCON)
	_mur(sommets, normales, couleurs, b1, f1, yb, y, cd, CHARTE.BATI_BALCON)
	_mur(sommets, normales, couleurs, f0, f1, y, yh, nd, CHARTE.BATI_RAMBARDE)                      # garde-corps
	_mur(sommets, normales, couleurs, b0, f0, y, yh, -cd, CHARTE.BATI_RAMBARDE)
	_mur(sommets, normales, couleurs, b1, f1, y, yh, cd, CHARTE.BATI_RAMBARDE)


# Ajoute un triangle tourné vers « n » (Godot : face avant dans le sens des aiguilles d'une montre vue de devant).
static func _triangle(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, n: Vector3, couleur: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var e := b                                        # mauvais sens : on échange deux sommets
		b = c
		c = e
	for q: Vector3 in [a, b, c]:
		sommets.append(q)
		normales.append(n)
		couleurs.append(couleur)


# (Fil, 1.48.3) Maillages du carreau fini (murs et toits, vitres) et triangles de sa collision, rangés dans le
# chantier c : la mise en forme pour la carte graphique prenait jusqu'à 10 ms sur le fil principal.
static func _preparer_pose(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray,
		vitres_s: PackedVector3Array, vitres_n: PackedVector3Array, vitres_c: PackedColorArray, boite: Array) -> void:
	var maillage: ArrayMesh = null                        # murs et toits (null : carreau vide)
	if not sommets.is_empty():
		var tableaux := []
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = sommets
		tableaux[Mesh.ARRAY_NORMAL] = normales
		tableaux[Mesh.ARRAY_COLOR] = couleurs
		maillage = ArrayMesh.new()
		maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var maillage_vitres: ArrayMesh = null                 # (1.36.0) vitres : maillage à part, sans ombre (la lumière entre)
	if not vitres_s.is_empty():
		var tableaux := []
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = vitres_s
		tableaux[Mesh.ARRAY_NORMAL] = vitres_n
		tableaux[Mesh.ARRAY_COLOR] = vitres_c
		maillage_vitres = ArrayMesh.new()
		maillage_vitres.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var faces := sommets.duplicate()
	faces.append_array(vitres_s)                          # les vitres bloquent aussi
	boite.append_array([maillage, maillage_vitres, faces])   # repris par _poser sur le fil principal


# Carreau fini : un maillage au centre du carreau (remplace l'ancien), préparé dans un fil (_preparer_pose).
func _poser() -> void:
	var t0 := Time.get_ticks_usec()                       # (1.48.3) durée notée pour « saccades »
	var c := _chantier
	var cle: Vector2i = c["cle"]
	_retirer(cle)
	var boite: Array = c["boite"]                         # [maillage, maillage des vitres, triangles de la collision]
	var noeud := MeshInstance3D.new()
	noeud.position = c["centre"]
	if boite[0] != null:
		noeud.mesh = boite[0]
		noeud.material_override = _materiau
	if boite[1] != null:
		var vitres := MeshInstance3D.new()
		vitres.name = "Vitres"
		vitres.mesh = boite[1]
		vitres.material_override = _materiau_vitres
		vitres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(vitres)
	add_child(noeud)
	var vitres_s: PackedVector3Array = c["vitres_s"]
	_carreaux[cle] = {"noeud": noeud, "nombre": (c["liste"] as Array).size(), "complet": true, "faces": boite[2],
		"interieurs": c["interieurs"], "fin": bool(c["fin"]), "vitres": vitres_s.size() / 6}
	version += 1                                          # (les intérieurs déjà construits sont revus)
	duree_carreau = int(c["duree"]) / 1000.0
	_chantier = {}
	CHRONO.etape("Batiments pose", t0)


# Retire un carreau (maillage et collision).
func _retirer(cle: Vector2i) -> void:
	if not _carreaux.has(cle):
		return
	_retirer_collision(cle)
	(_carreaux[cle]["noeud"] as Node).queue_free()
	_carreaux.erase(cle)
	version += 1


# Collisions : les carreaux posés à moins de PROFIL « collisions » ont un corps statique (leurs triangles).
# (1.48.3) Une forme d'un seul tenant coûtait jusqu'à 40 ms (Jolt range tous les triangles d'un coup) : le corps
# reçoit maintenant ses triangles par morceaux de MORCEAU_COLLISION, un morceau par image (le carreau le plus
# proche d'abord), tous d'un coup derrière l'écran d'attente.
func _suivre_collisions(p: Vector2) -> void:
	var portee := PROFIL.valeur("collisions")
	var plus_proche := Vector2i.MAX                       # carreau à compléter en premier
	var plus_proche_d := INF
	for cle: Vector2i in _carreaux:
		var b: Dictionary = _carreaux[cle]
		var dc := _distance_carreau(cle, p)
		if b.has("corps") and dc > portee + CARREAU * 0.5:
			_retirer_collision(cle)                       # trop loin
			continue
		var faces: PackedVector3Array = b["faces"]
		if dc <= portee and int(b.get("fait", 0)) < faces.size() and dc < plus_proche_d:
			plus_proche = cle
			plus_proche_d = dc
	if plus_proche == Vector2i.MAX:
		return
	var tout := bool(cible.get("gele"))                   # écran d'attente : tout de suite
	var t0 := Time.get_ticks_usec()                       # durée notée pour « saccades »
	var b: Dictionary = _carreaux[plus_proche]
	if not b.has("corps"):
		var corps := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_space(corps, get_world_3d().space)
		PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), (b["noeud"] as Node3D).position))
		PhysicsServer3D.body_set_collision_layer(corps, 1)
		PhysicsServer3D.body_set_collision_mask(corps, 0)
		b["corps"] = corps
		b["formes"] = []                                  # morceaux de triangles déjà donnés au corps
		b["fait"] = 0                                     # sommets déjà donnés
	var toutes: PackedVector3Array = b["faces"]
	var fait: int = b["fait"]
	while fait < toutes.size():
		var fin := mini(fait + MORCEAU_COLLISION * 3, toutes.size())   # 3 sommets par triangle
		var forme := PhysicsServer3D.concave_polygon_shape_create()
		PhysicsServer3D.shape_set_data(forme, {"faces": toutes.slice(fait, fin), "backface_collision": true})   # (murs coupés au bord des tuiles : deux faces)
		PhysicsServer3D.body_add_shape(b["corps"], forme)
		(b["formes"] as Array).append(forme)
		fait = fin
		if not tout:
			break                                         # un morceau par image en jeu
	b["fait"] = fait
	CHRONO.etape("Batiments collision", t0)


func _retirer_collision(cle: Vector2i) -> void:
	var b: Dictionary = _carreaux[cle]
	if not b.has("corps"):
		return
	PhysicsServer3D.free_rid(b["corps"])
	for forme: RID in b["formes"]:
		PhysicsServer3D.free_rid(forme)
	b.erase("corps")
	b.erase("formes")
	b.erase("fait")


func _exit_tree() -> void:
	_abandonner()
	for g: int in _orphelins:
		WorkerThreadPool.wait_for_group_task_completion(g)   # aucun fil ne travaille encore en quittant
	_orphelins.clear()
	for t: int in _poses_orphelines:
		WorkerThreadPool.wait_for_task_completion(t)
	_poses_orphelines.clear()
	for cle: Vector2i in _carreaux.keys():
		_retirer_collision(cle)                           # rien ne reste dans le moteur physique en quittant


## Bâtiments à porte dont un point du contour est à moins de « r » mètres de p (x, z) : liste de
## [clé unique, description] (description : voir _boite).
func avec_porte_pres(p: Vector2, r: float) -> Array:
	var liste: Array = []
	for cle: Vector2i in _carreaux:
		if _distance_carreau(cle, p) > r:
			continue
		var interieurs: Array = _carreaux[cle].get("interieurs", [])
		for k in interieurs.size():
			var d: Dictionary = interieurs[k]
			var pts: PackedVector2Array = d["points"]
			if Geometry2D.is_point_in_polygon(p, pts) or _distance_contour(p, pts) <= r:
				liste.append(["%d_%d_%d" % [cle.x, cle.y, k], d])
	return liste


# Distance (m) de p au contour (le plus proche de ses murs).
static func _distance_contour(p: Vector2, pts: PackedVector2Array) -> float:
	var d := INF
	for i in pts.size():
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])
		d = minf(d, p.distance_to(q))
	return d


## Texte de la commande « batiments ».
func detail() -> String:
	var nombre := 0
	var corps := 0
	for cle: Vector2i in _carreaux:
		nombre += int(_carreaux[cle]["nombre"])
		corps += 1 if (_carreaux[cle] as Dictionary).has("corps") else 0
	var portes := 0
	for cle: Vector2i in _carreaux:
		portes += (_carreaux[cle].get("interieurs", []) as Array).size()
	var fins := 0                                         # (1.36.0) carreaux aux fenêtres percées
	var vitres := 0
	for cle: Vector2i in _carreaux:
		fins += 1 if bool(_carreaux[cle].get("fin", false)) else 0
		vitres += int(_carreaux[cle].get("vitres", 0))
	var par_type := {}                                    # (1.37.0) bâtiments à porte par type deviné
	for cle: Vector2i in _carreaux:
		for d: Dictionary in _carreaux[cle].get("interieurs", []):
			var nom := TYPES.nom(int(d.get("type", TYPES.MAISON)))
			par_type[nom] = int(par_type.get(nom, 0)) + 1
	var types := PackedStringArray()
	for nom: String in par_type:
		types.append("%s %d" % [nom, par_type[nom]])
	var total := 0                                        # (1.38.1) bâtiments lus et hauteurs inventées
	var inventees := 0
	for t: Vector2i in _tuiles:
		if _tuiles[t] is Array:
			for e: Array in (_tuiles[t] as Array):
				total += 1
				inventees += 1 if e.size() > 10 and bool(e[10]) else 0
	var lues := 0
	for t: Vector2i in _tuiles:
		lues += 1 if _tuiles[t] is Array else 0
	return "Bâtiments %s : %d carreaux de %d m, %d bâtiments (%d avec porte), jusqu'à %.0f m, dernier carreau en %.0f ms de calcul%s.\nTuiles OSM lues : %d. Collisions : %d carreaux (jusqu'à %.0f m).\nFenêtres percées : %d carreaux (jusqu'à %.0f m), %d vitres ; au-delà, aplats sombres.\nTypes (bâtiments à porte) : %s.\nHauteurs absentes d'OSM, inventées : %d sur %d bâtiments lus." % [
		"affichés" if active else "cachés", _carreaux.size(), int(CARREAU), nombre, portes, distance(), duree_carreau,
		" (construction en cours)" if not _chantier.is_empty() else "", lues, corps, PROFIL.valeur("collisions"), fins, distance_fenetres(), vitres, ", ".join(types) if not types.is_empty() else "aucun", inventees, total]
