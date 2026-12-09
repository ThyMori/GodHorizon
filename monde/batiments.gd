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
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # classes des voies (routes, chemins, rails)

const CARREAU := 256.0                                    # côté d'un carreau de bâtiments (m)
const BUDGET_MS := 2                                      # temps de construction par image (ms)
const BUDGET_CHARGEMENT_MS := 20                          # pendant l'écran d'attente (joueur gelé)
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
var _attente := {}                                        # Vector2i → instant (s) où le carreau a été voulu pour la 1re fois
var _materiau: StandardMaterial3D                         # matière commune (couleur des sommets)
var _a_refaire := false                                   # vrai : tous les carreaux sont refaits (relief changé)


func _ready() -> void:
	_materiau = StandardMaterial3D.new()
	_materiau.vertex_color_use_as_albedo = true           # couleur de chaque mur et toit dans ses sommets
	_materiau.vertex_color_is_srgb = true                 # (couleurs de la charte, en sRGB)
	_materiau.roughness = 0.95                            # crépi, béton : mat
	_materiau.cull_mode = BaseMaterial3D.CULL_DISABLED    # (1.33.0) murs et toit vus aussi de l'intérieur, par la porte


func distance() -> float:
	return distance_voulue if distance_voulue >= 0.0 else PROFIL.valeur("batiments")


## Efface tout (téléportation : l'origine change ; les tuiles lues restent, elles sont en latitude / longitude).
func vider() -> void:
	_chantier = {}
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
	var d := distance()
	var p := Vector2(cible.position.x, cible.position.z)
	# 1. Carreaux trop loin (un carreau de marge) : retirés.
	for cle: Vector2i in _carreaux.keys():
		if _distance_carreau(cle, p) > d + CARREAU:
			_retirer(cle)
	if _a_refaire:
		_a_refaire = false
		for cle: Vector2i in _carreaux:
			_carreaux[cle]["complet"] = false             # refait quand son tour revient
		_chantier = {}
	_suivre_collisions(p)
	if not active:
		return
	if not _chantier.is_empty() and _distance_carreau(_chantier["cle"], p) > d:
		_chantier = {}                                    # plus voulu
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
	boite.append(lire_batiments(MVT.lire(octets, PackedStringArray(["building", "transportation"])), t))


## Logique pure : bâtiments d'une tuile déjà décodée. Chaque contour extérieur (les trous sont ignorés) est
## coupé aux bornes de la tuile (le reste vient de la tuile voisine). Élément : [contour en (longitude,
## latitude), hauteur (m), hauteur du bas (m), centre (longitude, latitude), graine, mur de la porte (numéro
## dans le contour, -1 = pas de porte), numéro OSM].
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
				if morceau.size() < 3:
					continue
				var porte := -1
				if bas <= 0.0 and absf(aire(morceau)) * metres * metres >= AIRE_PORTE:
					porte = PLAN.choisir_porte(morceau, routes, float(et), metres)
				var ll := PackedVector2Array()
				var centre := Vector2.ZERO
				for q: Vector2 in morceau:
					var p := TUILES_OSM.en_lon_lat(q, t, et)
					ll.append(p)
					centre += p
				liste.append([ll, haut, maxf(0.0, bas), centre / morceau.size(), int(o["id"]) & 0xffff, porte, int(o["id"])])
	return liste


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
		"centre": Vector3((cle.x + 0.5) * CARREAU, 0.0, (cle.y + 0.5) * CARREAU)}


# Construit des bâtiments jusqu'à fin_us (µs), puis pose le carreau.
func _avancer(fin_us: int) -> void:
	var c := _chantier
	var t0 := Time.get_ticks_usec()
	var liste: Array = c["liste"]
	var k: int = c["k"]
	var sommets: PackedVector3Array = c["sommets"]        # (copies locales, remises en place à la fin)
	var normales: PackedVector3Array = c["normales"]
	var couleurs: PackedColorArray = c["couleurs"]
	var centre: Vector3 = c["centre"]
	while k < liste.size():
		_boite(liste[k], centre, sommets, normales, couleurs, c["interieurs"])
		k += 1
		if Time.get_ticks_usec() > fin_us:
			break
	c["k"] = k
	c["sommets"] = sommets
	c["normales"] = normales
	c["couleurs"] = couleurs
	c["duree"] = int(c["duree"]) + Time.get_ticks_usec() - t0
	if k >= liste.size():
		_poser()


# Une boîte : murs sur le contour (du pied enterré au toit), toit plat triangulé. Coordonnées depuis le centre du carreau.
# Un bâtiment avec porte ajoute à « interieurs » ce qu'il faut pour construire son intérieur (voir _poser).
func _boite(b: Array, centre: Vector3, sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, interieurs: Array) -> void:
	var ll: PackedVector2Array = b[0]
	var haut: float = b[1]
	var bas_osm: float = b[2]
	var graine: int = b[4]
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
		return                                            # (relief absent)
	var sol_moyen := somme / n
	var toit := sol_moyen + haut
	var pied := bas_sol - ENFOUI if bas_osm <= 0.0 else sol_moyen + bas_osm
	var nuance := lerpf(0.88, 1.08, FORET.alea(graine, 0, 71))   # murs plus clairs ou plus sombres
	var mur := Color(CHARTE.BATI_MUR.r * nuance, CHARTE.BATI_MUR.g * nuance, CHARTE.BATI_MUR.b * nuance)
	var dessus := CHARTE.BATI_TOIT * lerpf(0.9, 1.1, FORET.alea(graine, 0, 72))
	dessus.a = 1.0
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
	var haut_porte := plancher + PLAN.HAUTEUR_PORTE
	# Murs : normale vers l'extérieur (vérifiée par un point juste devant le mur : le sens des contours varie).
	for i in m:
		var a := points[i]
		var e := points[(i + 1) % m]
		if normales_murs[i] == Vector2.ZERO:
			continue
		var n2 := normales_murs[i]
		var nm := Vector3(n2.x, 0.0, n2.y)
		if i == porte and not bords.is_empty():
			var d0 := bords[0]
			var d1 := bords[1]
			_mur(sommets, normales, couleurs, a, d0, pied, toit, nm, mur)            # avant la porte
			_mur(sommets, normales, couleurs, d1, e, pied, toit, nm, mur)            # après la porte
			_mur(sommets, normales, couleurs, d0, d1, pied, plancher, nm, mur)       # sous le seuil
			_mur(sommets, normales, couleurs, d0, d1, haut_porte, toit, nm, mur)     # au-dessus (linteau)
		else:
			_mur(sommets, normales, couleurs, a, e, pied, toit, nm, mur)
	if not bords.is_empty():
		var monde_pts := PackedVector2Array()             # contour en mètres du monde (x, z)
		for q: Vector2 in points:
			monde_pts.append(q + Vector2(centre.x, centre.z))
		interieurs.append({"points": monde_pts, "plancher": plancher, "toit": toit, "porte": porte,
			"bords": PackedVector2Array([bords[0] + Vector2(centre.x, centre.z), bords[1] + Vector2(centre.x, centre.z)]),
			"id": b[6], "graine": graine})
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


# Carreau fini : un maillage au centre du carreau (remplace l'ancien).
func _poser() -> void:
	var c := _chantier
	var cle: Vector2i = c["cle"]
	var sommets: PackedVector3Array = c["sommets"]
	_retirer(cle)
	var noeud := MeshInstance3D.new()
	noeud.position = c["centre"]
	if not sommets.is_empty():
		var tableaux := []
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = sommets
		tableaux[Mesh.ARRAY_NORMAL] = c["normales"]
		tableaux[Mesh.ARRAY_COLOR] = c["couleurs"]
		var maillage := ArrayMesh.new()
		maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
		noeud.mesh = maillage
		noeud.material_override = _materiau
	add_child(noeud)
	_carreaux[cle] = {"noeud": noeud, "nombre": (c["liste"] as Array).size(), "complet": true, "faces": sommets,
		"interieurs": c["interieurs"]}
	version += 1                                          # (les intérieurs déjà construits sont revus)
	duree_carreau = int(c["duree"]) / 1000.0
	_chantier = {}


# Retire un carreau (maillage et collision).
func _retirer(cle: Vector2i) -> void:
	if not _carreaux.has(cle):
		return
	_retirer_collision(cle)
	(_carreaux[cle]["noeud"] as Node).queue_free()
	_carreaux.erase(cle)
	version += 1


# Collisions : les carreaux posés à moins de PROFIL « collisions » ont un corps statique (leurs triangles), un par image au plus.
func _suivre_collisions(p: Vector2) -> void:
	var portee := PROFIL.valeur("collisions")
	var cree := false
	for cle: Vector2i in _carreaux:
		var b: Dictionary = _carreaux[cle]
		var proche := _distance_carreau(cle, p) <= portee
		if b.has("corps") and _distance_carreau(cle, p) > portee + CARREAU * 0.5:
			_retirer_collision(cle)                       # trop loin
		elif proche and not b.has("corps") and not cree:
			var faces: PackedVector3Array = b["faces"]
			if faces.is_empty():
				continue
			var forme := PhysicsServer3D.concave_polygon_shape_create()
			PhysicsServer3D.shape_set_data(forme, {"faces": faces, "backface_collision": true})   # (murs coupés au bord des tuiles : deux faces)
			var corps := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(corps, get_world_3d().space)
			PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), (b["noeud"] as Node3D).position))
			PhysicsServer3D.body_set_collision_layer(corps, 1)
			PhysicsServer3D.body_set_collision_mask(corps, 0)
			PhysicsServer3D.body_add_shape(corps, forme)
			b["corps"] = corps
			b["forme"] = forme
			cree = true                                   # un seul par image (le moteur physique range les triangles)


func _retirer_collision(cle: Vector2i) -> void:
	var b: Dictionary = _carreaux[cle]
	if not b.has("corps"):
		return
	PhysicsServer3D.free_rid(b["corps"])
	PhysicsServer3D.free_rid(b["forme"])
	b.erase("corps")
	b.erase("forme")


func _exit_tree() -> void:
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
	var lues := 0
	for t: Vector2i in _tuiles:
		lues += 1 if _tuiles[t] is Array else 0
	return "Bâtiments %s : %d carreaux de %d m, %d bâtiments (%d avec porte), jusqu'à %.0f m, dernier carreau en %.0f ms de calcul%s.\nTuiles OSM lues : %d. Collisions : %d carreaux (jusqu'à %.0f m)." % [
		"affichés" if active else "cachés", _carreaux.size(), int(CARREAU), nombre, portes, distance(), duree_carreau,
		" (construction en cours)" if not _chantier.is_empty() else "", lues, corps, PROFIL.valeur("collisions")]
