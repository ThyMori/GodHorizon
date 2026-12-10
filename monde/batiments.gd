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
const STYLES := preload("res://noyau/styles_batiments.gd")  # (1.52.0) style des bâtiments selon la région du monde
const CLIMAT := preload("res://noyau/climat.gd")          # (1.52.0) climat du carreau (choix du style)
const MONUMENTS := preload("res://monde/monuments.gd")    # (1.58.0) clochers, tours et créneaux
const RUINES := preload("res://monde/ruines.gd")          # (1.59.0) bâtiments en ruine (brèches, toits percés)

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
var _materiau: ShaderMaterial                             # matière commune (couleur des sommets ; 1.60.0 : aspect des ruines)
var _materiau_vitres: StandardMaterial3D                  # (1.36.0) vitres : transparentes, brillantes
var _materiau_int: ShaderMaterial                         # (1.62.0) même shader pour les intérieurs (planchers, plafonds), `interieur` vrai
var _a_refaire := false                                   # vrai : tous les carreaux sont refaits (relief changé)


func _ready() -> void:
	_materiau = matiere_ruines()                          # (1.60.0) couleur des sommets + pierres, mousse, lierre des ruines
	var t0 := Time.get_ticks_usec()
	_materiau.set_shader_parameter("detail", textures_detail())   # (1.62.0) textures de près, partagées (une seule matière de plus)
	_materiau_int = matiere_ruines()
	_materiau_int.set_shader_parameter("detail", textures_detail())
	_materiau_int.set_shader_parameter("interieur", true)
	CHRONO.etape("Textures detail", t0)
	_materiau_vitres = StandardMaterial3D.new()
	_materiau_vitres.vertex_color_use_as_albedo = true    # teinte et transparence de la charte (alpha)
	_materiau_vitres.vertex_color_is_srgb = true
	_materiau_vitres.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # on voit à travers
	_materiau_vitres.roughness = 0.08                     # verre : reflets nets
	_materiau_vitres.metallic_specular = 0.9              # reflets marqués (le ciel s'y voit)
	_materiau_vitres.cull_mode = BaseMaterial3D.CULL_DISABLED   # vue des deux côtés


## (1.60.0) Matière des bâtiments (monde/batiment.gdshader) : la couleur de chaque face est dans ses sommets ;
## l'alpha des sommets choisit l'aspect des ruines (voir le shader). Couleurs de la charte. Aussi pour les intérieurs
## des ruines (même shader : rien de neuf à compiler).
static func matiere_ruines() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://monde/batiment.gdshader")
	m.set_shader_parameter("pierre", CHARTE.RUINE_PIERRE)
	m.set_shader_parameter("joint", CHARTE.RUINE_JOINT)
	m.set_shader_parameter("mousse", CHARTE.RUINE_MOUSSE)
	m.set_shader_parameter("lierre", CHARTE.RUINE_LIERRE)
	m.set_shader_parameter("suie", CHARTE.RUINE_SUIE)
	m.set_shader_parameter("bois", CHARTE.RUINE_BOIS)
	return m


## (1.60.0) La matière des bâtiments, partagée avec les intérieurs des ruines.
func matiere() -> ShaderMaterial:
	return _materiau


## (1.62.0) La matière des intérieurs intacts (même shader, textures de plancher et de plafond).
func matiere_interieur() -> ShaderMaterial:
	return _materiau_int


## (1.62.0) Les quatre textures de détail (monde/textures/*.png, 512 × 512, niveaux de gris fabriqués par
## outils/fabriquer_textures.py) rangées dans une seule texture à couches, avec mipmaps, compressées en BC1 (DXT1) :
## 4 × 170 Ko de mémoire graphique, un seul échantillonneur. Fait une fois. Sans fichier : tableau vide (couleur unie).
static var _detail: Texture2DArray = null
static func textures_detail() -> Texture2DArray:
	if _detail == null:
		_detail = tableau_textures(["platre", "facade", "tuiles", "plancher", "ardoise"])   # (1.62.2) 5e couche : ardoise
	return _detail


## (1.63.0) Range des textures de monde/textures/<nom>.png (512 × 512, niveaux de gris) dans une texture à couches avec
## mipmaps, compressée en BC1. Sans fichier ou en cas d'échec : null (couleur unie). Utilisé aussi par sol.gd et foret.gd.
static func tableau_textures(noms: Array) -> Texture2DArray:
	var images: Array[Image] = []
	for nom: String in noms:
		var octets := FileAccess.get_file_as_bytes("res://monde/textures/%s.png" % nom)   # lu tel quel (pas d'import à attendre)
		var image := Image.new()
		if octets.is_empty() or image.load_png_from_buffer(octets) != OK:
			return null
		image.convert(Image.FORMAT_RGB8)
		image.generate_mipmaps()
		image.compress(Image.COMPRESS_S3TC)               # BC1 : Intel Iris Xe, NVIDIA, AMD (échec : on garde le RGB8)
		images.append(image)
	var tableau := Texture2DArray.new()
	if tableau.create_from_images(images) != OK:
		return null
	return tableau


## (1.62.0) Règle les textures de détail des deux matières : force 0 à 1 (0 = sans), distance de disparition (m).
func regler_textures(force: float, distance_m: float) -> void:
	for m: ShaderMaterial in [_materiau, _materiau_int]:
		m.set_shader_parameter("detail_force", force)
		m.set_shader_parameter("detail_fin", distance_m)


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
	_chantier = {"cle": cle, "liste": liste, "debut": Time.get_ticks_usec(), "duree": 0, "interieurs": [],
		"fin": _distance_carreau(cle, Vector2(cible.position.x, cible.position.z)) <= distance_fenetres(),
		"centre": Vector3((cle.x + 0.5) * CARREAU, 0.0, (cle.y + 0.5) * CARREAU), "mesures": [], "groupe": -1,
		"style": style_en((cle.x + 0.5) * CARREAU, (cle.y + 0.5) * CARREAU)}   # (1.52.0) style de la région


## (1.52.0) Nom du style des bâtiments au point (x, z) du monde (région et climat réels).
static func style_en(x: float, z: float) -> String:
	var ll := GEO.lat_lon(x, z)                            # latitude, longitude
	return STYLES.style(ll.x, ll.y, CLIMAT.biome(ll.x, ll.y))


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
	# 3. (1.52.1) maillages des bâtiments ET pose préparés dans un fil : un grand bâtiment (toit en pente
	# découpé, fenêtres pièce par pièce) prenait jusqu'à 27 ms sur le fil principal (saccade « Batiments boite »).
	var boite: Array = []                                 # le fil y dépose maillages, triangles et nombre de vitres
	c["boite"] = boite
	c["pose"] = WorkerThreadPool.add_task(_tache_boites.bind(liste, mesures, centre, c["interieurs"], bool(c["fin"]), str(c.get("style", "")), boite), false, "Maillage des bâtiments")


# (Fil, 1.52.1) Toutes les boîtes d'un carreau puis leurs maillages ; rien d'autre que ses propres tableaux
# n'est touché (les intérieurs vont dans le tableau du chantier, lu seulement une fois la tâche finie).
static func _tache_boites(liste: Array, mesures: Array, centre: Vector3, interieurs: Array, fin: bool, style: String, boite: Array) -> void:
	var sommets := PackedVector3Array()                   # murs et toits
	var normales := PackedVector3Array()
	var couleurs := PackedColorArray()
	var vitres_s := PackedVector3Array()                  # vitres (maillage à part)
	var vitres_n := PackedVector3Array()
	var vitres_c := PackedColorArray()
	for k in liste.size():
		_boite(liste[k], mesures[k], centre, sommets, normales, couleurs, interieurs, fin, vitres_s, vitres_n, vitres_c, style)
	_preparer_pose(sommets, normales, couleurs, vitres_s, vitres_n, vitres_c, boite)
	boite.append(vitres_s.size() / 6)                     # nombre de vitres (commande batiments)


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
static func _boite(b: Array, mz: Dictionary, centre: Vector3, sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, interieurs: Array,
		fines: bool, vitres_s: PackedVector3Array, vitres_n: PackedVector3Array, vitres_c: PackedColorArray, style: String = "") -> void:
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
	var base_mur := CHARTE.BATI_MUR                       # greybox sans style
	var dessus := CHARTE.BATI_TOIT * lerpf(0.9, 1.1, FORET.alea(graine, 0, 72))
	var couleur_pente := dessus                           # (1.52.0) couleur des toits en pente
	var palette: Array = CHARTE.STYLES_BATI.get(style, [])
	if not palette.is_empty():                            # (1.52.0) couleurs de la région : une de mur, une de toit par bâtiment
		var murs_style: Array = palette[0]
		var toits_style: Array = palette[1]
		base_mur = murs_style[mini(int(FORET.alea(graine, 0, 73) * murs_style.size()), murs_style.size() - 1)]
		couleur_pente = toits_style[mini(int(FORET.alea(graine, 0, 74) * toits_style.size()), toits_style.size() - 1)]
		couleur_pente = couleur_pente * lerpf(0.9, 1.08, FORET.alea(graine, 0, 72))
		var terrasse: Color = palette[2]
		dessus = terrasse * lerpf(0.9, 1.1, FORET.alea(graine, 0, 72))
	var mur := Color(base_mur.r * nuance, base_mur.g * nuance, base_mur.b * nuance)
	# (1.59.0) Ruine : brèches dans les murs, bandes de toit manquantes, murs salis (selon l'époque et le quartier).
	var ruine := {}
	var centre_ll: Vector2 = b[3]                         # centre (longitude, latitude)
	var d_ruine := RUINES.degre(graine, type, centre_ll.x, centre_ll.y)
	if d_ruine > 0.0:
		var coupes_r: PackedByteArray = b[7] if b.size() > 7 else PackedByteArray()
		var mitoyens_r: Array = b[8] if b.size() > 8 else []
		ruine = RUINES.ruine(points, normales_murs, coupes_r, mitoyens_r, porte, bords, plancher, toit, graine, d_ruine, rectangle_serre(points))
		mur = mur.lerp(CHARTE.RUINE_SALISSURE, 0.2 * d_ruine)
		mur.a = RUINES.A_MUR                              # (1.60.0) aspect « mur de ruine » dans batiment.gdshader
		dessus.a = RUINES.A_TOIT
		couleur_pente.a = RUINES.A_TOIT
	if ruine.is_empty():
		dessus.a = 1.0
		couleur_pente.a = 1.0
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
		if not ruine.is_empty():                          # (1.59.0) fenêtres tombées avec le haut du mur
			fenetres = fenetres.filter(func(f: Array) -> bool: return not RUINES.fenetre_tombee(ruine, int(f[0]), f[1] as Rect2))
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
		ouvertures.append_array(RUINES.ouvertures(ruine, i))   # (1.59.0) brèches (de près comme de loin)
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
				if not balcon and ruine.is_empty():       # vitre en retrait du nu du mur (porte-fenêtre de balcon : ouverte ; ruine : cassée)
					var v0 := q0 - n2 * PLAN.VITRE_RETRAIT
					var v1 := q1 - n2 * PLAN.VITRE_RETRAIT
					_mur(vitres_s, vitres_n, vitres_c, v0, v1, y0, y1, nm, CHARTE.BATI_VITRE)
			else:
				_mur(sommets, normales, couleurs, q0 + n2 * 0.02, q1 + n2 * 0.02, y0, y1, nm, CHARTE.BATI_VITRE_LOIN)   # aplat sombre
			if balcon:
				_balcon(sommets, normales, couleurs, q0, q1, n2, y0)
	if not ruine.is_empty():
		var nue := mur                                    # (1.60.0) pierre nue des cassures et des gravats
		nue.a = RUINES.A_PIERRE
		_bords_ruine(ruine, points, normales_murs, toit, sommets, normales, couleurs, nue)   # (1.59.0) cassures et dessus des murs
		var bois := CHARTE.RUINE_BOIS
		bois.a = RUINES.A_BOIS
		for pt: Array in RUINES.poutres(points, ruine, toit, graine):   # (1.60.0) poutres brisées au bord des trous du toit
			RUINES.poutre(sommets, normales, couleurs, pt[0], pt[1], bois)
		var k_tas := 0
		for t: Array in RUINES.tas_dehors(points, normales_murs, ruine):   # (1.60.0) éboulis au pied des brèches
			var ct: Vector2 = t[0]
			k_tas += 1
			RUINES.tas(sommets, normales, couleurs, ct, t[1], t[2], pied + ENFOUI, graine + k_tas * 71, nue)
	if not bords.is_empty():
		var monde_pts := PackedVector2Array()             # contour en mètres du monde (x, z)
		for q: Vector2 in points:
			monde_pts.append(q + Vector2(centre.x, centre.z))
		interieurs.append({"points": monde_pts, "plancher": plancher, "toit": toit, "porte": porte,
			"bords": PackedVector2Array([bords[0] + Vector2(centre.x, centre.z), bords[1] + Vector2(centre.x, centre.z)]),
			"id": b[6], "graine": graine, "fenetres": fenetres, "type": type, "plan": mz.get("plan", {}),
			"ruine": RUINES.decalee(ruine, Vector2(centre.x, centre.z))})   # (1.59.0) mêmes brèches et trous dedans
	# Toit plat (1.59.0 : ruine, seulement les bandes qui restent).
	var tris := Geometry2D.triangulate_polygon(points)
	for morceau: PackedVector2Array in RUINES.morceaux_toit(points, ruine, true):
		var tm: PackedInt32Array = tris if ruine.is_empty() else Geometry2D.triangulate_polygon(morceau)
		for i in range(0, tm.size(), 3):
			var p0 := morceau[tm[i]]
			var p1 := morceau[tm[i + 1]]
			var p2 := morceau[tm[i + 2]]
			_triangle(sommets, normales, couleurs, Vector3(p0.x, toit, p0.y), Vector3(p1.x, toit, p1.y), Vector3(p2.x, toit, p2.y), Vector3.UP, dessus)
	if not style.is_empty():                              # (1.52.0) toit en pente posé sur le toit plat, selon la région
		_toit_style(b, points, normales_murs, toit, type, style, sommets, normales, couleurs, couleur_pente, mur, ruine)
	_monument(b, mz, type, sommets, normales, couleurs, mur, ruine)   # (1.58.0) clocher, clocheton, tours et créneaux
	if bas_osm > 0.0:                                     # dessous visible (bâtiment sur pilotis)
		for i in range(0, tris.size(), 3):
			var p0 := points[tris[i]]
			var p1 := points[tris[i + 1]]
			var p2 := points[tris[i + 2]]
			_triangle(sommets, normales, couleurs, Vector3(p0.x, pied, p0.y), Vector3(p1.x, pied, p1.y), Vector3(p2.x, pied, p2.y), Vector3.DOWN, mur)


# (1.58.0) Ce qui fait reconnaître de loin une église (clocher), une mairie (clocheton) ou un château (tours d'angle,
# créneaux) : de près comme de loin (repères dans le paysage).
static func _monument(b: Array, mz: Dictionary, type: int, sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, mur: Color, ruine: Dictionary = {}) -> void:
	if type != TYPES.EGLISE and type != TYPES.MAIRIE and type != TYPES.CHATEAU:
		return
	var points: PackedVector2Array = mz["points"]
	var toit: float = mz["toit"]
	var bords: PackedVector2Array = mz["bords"]
	var r := rectangle_serre(points)
	if type == TYPES.EGLISE:
		var porte := (bords[0] + bords[1]) * 0.5 if bords.size() == 2 else Vector2.INF
		MONUMENTS.clocher(points, r, porte, toit, float(b[1]), FORET.alea(int(b[4]), 0, 77), sommets, normales, couleurs, mur)
	elif type == TYPES.MAIRIE:
		MONUMENTS.clocheton(points, r, toit, sommets, normales, couleurs, mur)
	else:
		var places := MONUMENTS.places_tours(points, mz["normales_murs"], r, bords)
		MONUMENTS.tours(places, float(mz["pied"]), toit, sommets, normales, couleurs, mur)
		var sans: Array = (b[8] as Array).duplicate() if b.size() > 8 else []   # murs sans créneaux : mitoyens…
		for br: Dictionary in ruine.get("breches", []):   # (1.59.0) … et murs éventrés (ruine)
			var i_mur: int = br["mur"]
			while sans.size() <= i_mur:
				sans.append(PackedFloat32Array())
			sans[i_mur] = PackedFloat32Array([0.0])
		MONUMENTS.creneaux(points, mz["normales_murs"], sans, toit, sommets, normales, couleurs, mur)


# (1.59.0) Ruine : bords des brèches (tableaux, appui, palier de la cassure en escalier) et dessus des murs
# (chaperon, visible là où le toit manque), dans l'épaisseur du mur (PLAN.EPAISSEUR).
static func _bords_ruine(ruine: Dictionary, points: PackedVector2Array, normales_murs: PackedVector2Array, toit: float,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, mur: Color) -> void:
	var m := points.size()
	var e := PLAN.EPAISSEUR
	for i in m:
		var n2 := normales_murs[i]
		if n2 == Vector2.ZERO:
			continue
		var a := points[i]
		var longueur := a.distance_to(points[(i + 1) % m])
		if longueur < 0.01:
			continue
		var dir := (points[(i + 1) % m] - a) / longueur
		var cd := Vector3(dir.x, 0.0, dir.y)
		var hauts: Array[Vector2] = []                    # parties du haut du mur ouvertes (début, fin)
		for br: Dictionary in ruine.get("breches", []):
			if int(br["mur"]) != i:
				continue
			var rects: Array = br["rects"]                # (1.60.0) marches de la cassure, du bas vers le haut
			for o: Rect2 in rects:
				var y1 := minf(o.end.y, toit)
				var p0 := a + dir * clampf(o.position.x, 0.0, longueur)
				var p1 := a + dir * clampf(o.end.x, 0.0, longueur)
				_mur(sommets, normales, couleurs, p0, p0 - n2 * e, o.position.y, y1, cd, mur)    # tableau côté début
				_mur(sommets, normales, couleurs, p1, p1 - n2 * e, o.position.y, y1, -cd, mur)   # tableau côté fin
			var premier: Rect2 = rects[0]
			var b0 := a + dir * premier.position.x
			var b1 := a + dir * premier.end.x
			_quad_plat(sommets, normales, couleurs, b0, b1, b1 - n2 * e, b0 - n2 * e, premier.position.y, Vector3.UP, mur)   # appui
			for k in range(1, rects.size()):              # paliers entre deux marches
				var dessous: Rect2 = rects[k - 1]
				var haut: Rect2 = rects[k]
				var y := haut.position.y
				if y >= toit:
					continue
				var h0 := a + dir * clampf(haut.position.x, 0.0, longueur)
				var h1 := a + dir * clampf(haut.end.x, 0.0, longueur)
				var d0 := a + dir * clampf(dessous.position.x, 0.0, longueur)
				var d1 := a + dir * clampf(dessous.end.x, 0.0, longueur)
				_quad_plat(sommets, normales, couleurs, h0, d0, d0 - n2 * e, h0 - n2 * e, y, Vector3.UP, mur)
				_quad_plat(sommets, normales, couleurs, d1, h1, h1 - n2 * e, d1 - n2 * e, y, Vector3.UP, mur)
			var dernier: Rect2 = rects[-1]
			hauts.append(Vector2(dernier.position.x, dernier.end.x))
		hauts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
		var x := 0.0
		hauts.append(Vector2(longueur, longueur))         # (borne de fin)
		for h: Vector2 in hauts:                          # chaperon entre les brèches, un peu au-dessus du toit plat
			var x1 := clampf(h.x, 0.0, longueur)
			if x1 > x + 0.01:
				var q0 := a + dir * x
				var q1 := a + dir * x1
				_quad_plat(sommets, normales, couleurs, q0, q1, q1 - n2 * e, q0 - n2 * e, toit + 0.02, Vector3.UP, mur)
			x = maxf(x, clampf(h.y, 0.0, longueur))


# (1.52.0) Toit en pente d'un bâtiment, selon le style de la région : deux pans (pignons) ou quatre (croupe), sur
# le rectangle le plus serré autour du contour ; le faîte suit sa longueur, ou, pour une maison collée à ses voisines,
# va d'un mur mitoyen à l'autre (faîte parallèle à la rue). Le toit est découpé selon le contour réel (pans coupés
# par le contour) et les murs sont montés jusqu'au toit (pignons). Le toit plat reste dessous (plafond du grenier).
static func _toit_style(b: Array, points: PackedVector2Array, normales_murs: PackedVector2Array, toit: float, type: int, style: String,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_toit: Color, couleur_mur: Color, ruine: Dictionary = {}) -> void:
	var m := points.size()
	if m < 3:
		return
	var graine: int = b[4]
	var st := STYLES.reglages(style)
	if type == TYPES.CHATEAU:
		return                                            # (1.58.0) château : toit en terrasse derrière les créneaux
	var petit := type != TYPES.HANGAR and type != TYPES.COMMERCE   # hangars et grandes surfaces : toujours plats
	# Axe imposé par les murs mitoyens : le faîte leur est perpendiculaire.
	var axe := Vector2.ZERO
	var mitoyens: Array = b[8] if b.size() > 8 else []
	for i in mini(mitoyens.size(), m):
		var places: PackedFloat32Array = mitoyens[i]
		if not places.is_empty():
			var d := (points[(i + 1) % m] - points[i]).normalized()
			axe = Vector2(-d.y, d.x)                      # perpendiculaire au mur collé
			break
	var r := rectangle_serre(points, axe)
	if r.is_empty():
		return
	var l: float = r["l"]                                 # demi-longueur (le long du faîte)
	var w: float = r["w"]                                 # demi-largeur
	var surface := absf(aire(points))
	var remplissage := surface / maxf(4.0 * l * w, 0.01)
	var forme := STYLES.forme_toit(st, petit, surface, float(b[1]), remplissage, FORET.alea(graine, 0, 75), FORET.alea(graine, 0, 76))
	if type == TYPES.EGLISE and remplissage >= STYLES.REMPLISSAGE_MIN:
		forme = STYLES.PIGNONS                            # (1.58.0) église : toujours un toit à deux pans, même grande
	if forme == STYLES.PLAT:
		return
	var croupe := forme == STYLES.CROUPE and l > w        # quatre pans seulement si le faîte garde une longueur
	var facteur := 1.5 if type == TYPES.EGLISE else 1.0   # lieux de culte : toit plus raide
	if type == TYPES.EGLISE:
		croupe = false
	var s := STYLES.pente(st, w, facteur)
	var c: Vector2 = r["c"]
	var u: Vector2 = r["u"]
	var v := Vector2(-u.y, u.x)
	# Pans : zones du rectangle (un peu élargi) où un même plan fait le toit ; chacune coupée par le contour.
	var e := 0.2                                          # marge (le contour touche le rectangle)
	var lp := l + e
	var wp := w + e
	var faite := (l - w) if croupe else lp               # demi-longueur du faîte
	var pans: Array = [                                   # [zone en (du, dv), direction de la pente (du, dv)]
		[PackedVector2Array([Vector2(-lp, wp), Vector2(lp, wp), Vector2(faite, 0.0), Vector2(-faite, 0.0)]), Vector2(0.0, 1.0)],
		[PackedVector2Array([Vector2(-lp, -wp), Vector2(-faite, 0.0), Vector2(faite, 0.0), Vector2(lp, -wp)]), Vector2(0.0, -1.0)]]
	if croupe:
		pans.append([PackedVector2Array([Vector2(lp, wp), Vector2(lp, -wp), Vector2(faite, 0.0)]), Vector2(1.0, 0.0)])
		pans.append([PackedVector2Array([Vector2(-lp, wp), Vector2(-faite, 0.0), Vector2(-lp, -wp)]), Vector2(-1.0, 0.0)])
	for pan: Array in pans:
		var zone: PackedVector2Array = pan[0]
		var sens: Vector2 = pan[1]
		var monde_zone := PackedVector2Array()            # zone dans le repère du carreau
		for q: Vector2 in zone:
			monde_zone.append(c + u * q.x + v * q.y)
		var bas := u * sens.x + v * sens.y                # direction où le pan descend (x, z)
		var n := Vector3(bas.x * s, 1.0, bas.y * s).normalized()   # normale du pan (vers le haut et l'extérieur)
		var gardes: Array = []                            # (1.59.0) pans sous les bandes de toit qui restent (ruine)
		for brut: PackedVector2Array in Geometry2D.intersect_polygons(points, monde_zone):
			if Geometry2D.is_polygon_clockwise(brut) != Geometry2D.is_polygon_clockwise(points):
				continue                                  # (trou : impossible avec une zone convexe, par prudence)
			gardes.append_array(RUINES.morceaux_toit(brut, ruine, true))
		for morceau: PackedVector2Array in gardes:
			var tris := Geometry2D.triangulate_polygon(morceau)
			for k in range(0, tris.size(), 3):
				var trois: Array[Vector3] = []
				for t in 3:
					var p := morceau[tris[k + t]]
					var dp := p - c
					trois.append(Vector3(p.x, toit + STYLES.hauteur_toit(dp.dot(u), dp.dot(v), l, w, s, croupe), p.y))
				_triangle(sommets, normales, couleurs, trois[0], trois[1], trois[2], n, couleur_toit)
	# Pignons : chaque mur monte jusqu'au toit, découpé là où la hauteur du toit change de pente.
	for i in m:
		var n2 := normales_murs[i] if i < normales_murs.size() else Vector2.ZERO
		if n2 == Vector2.ZERO or not RUINES.ouvertures(ruine, i).is_empty():
			continue                                      # (1.59.0 : pignon tombé avec le mur éventré)
		var a := points[i]
		var f := points[(i + 1) % m]
		var da := Vector2((a - c).dot(u), (a - c).dot(v))   # bouts du mur dans le repère du rectangle
		var df := Vector2((f - c).dot(u), (f - c).dot(v))
		var coupures: Array[float] = [0.0, 1.0]           # fractions du mur où le toit change de pente
		for t: float in _coupures_toit(da, df, l, w, croupe):
			coupures.append(t)
		coupures.sort()
		var nm := Vector3(n2.x, 0.0, n2.y)
		for k in coupures.size() - 1:
			var t0: float = coupures[k]
			var t1: float = coupures[k + 1]
			if t1 - t0 < 1e-4:
				continue
			var p0 := a.lerp(f, t0)
			var p1 := a.lerp(f, t1)
			var q0 := da.lerp(df, t0)
			var q1 := da.lerp(df, t1)
			var h0 := STYLES.hauteur_toit(q0.x, q0.y, l, w, s, croupe)
			var h1 := STYLES.hauteur_toit(q1.x, q1.y, l, w, s, croupe)
			if h0 < 0.01 and h1 < 0.01:
				continue                                  # mur sous l'égout : rien à monter
			var b0 := Vector3(p0.x, toit, p0.y)
			var b1 := Vector3(p1.x, toit, p1.y)
			_triangle(sommets, normales, couleurs, b0, b1, Vector3(p1.x, toit + h1, p1.y), nm, couleur_mur)
			_triangle(sommets, normales, couleurs, b0, Vector3(p1.x, toit + h1, p1.y), Vector3(p0.x, toit + h0, p0.y), nm, couleur_mur)


## (1.52.0) Logique pure : fractions (0 à 1) du segment da → df (repère du rectangle) où la hauteur du toit change
## de pente : passage sous le faîte (dv = 0), au milieu (du = 0) et, à quatre pans, sur les arêtiers (|dv| − |du| = w − l).
static func _coupures_toit(da: Vector2, df: Vector2, l: float, w: float, croupe: bool) -> Array[float]:
	var t: Array[float] = []
	var lignes: Array[Vector3] = [Vector3(0.0, 1.0, 0.0)]   # droites a·du + b·dv = c, rangées en (a, b, c)
	if croupe:
		lignes.append(Vector3(1.0, 0.0, 0.0))
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				lignes.append(Vector3(-su, sv, w - l))     # sv·dv − su·du = w − l (arêtier)
	for li: Vector3 in lignes:
		var va := li.x * da.x + li.y * da.y - li.z        # valeur aux deux bouts
		var vf := li.x * df.x + li.y * df.y - li.z
		if (va < 0.0) != (vf < 0.0) and absf(va - vf) > 1e-6:
			var x := va / (va - vf)                        # où la valeur s'annule
			if x > 0.0 and x < 1.0:
				t.append(x)
	return t


## (1.52.0) Logique pure : rectangle le plus serré autour d'un contour (essai de chaque côté de l'enveloppe
## convexe), ou rectangle orienté selon « axe » s'il n'est pas nul. {c centre, u axe du faîte (le long), l
## demi-longueur, w demi-largeur} ; u suit le côté le plus long sauf si « axe » est imposé. Vide si dégénéré.
static func rectangle_serre(points: PackedVector2Array, axe: Vector2 = Vector2.ZERO) -> Dictionary:
	var directions: Array[Vector2] = []
	if axe != Vector2.ZERO:
		directions.append(axe.normalized())
	else:
		var enveloppe := Geometry2D.convex_hull(points)
		for i in enveloppe.size() - 1:
			var d := enveloppe[i + 1] - enveloppe[i]
			if d.length_squared() > 1e-4:
				directions.append(d.normalized())
	var meilleur := {}
	var meilleure_aire := INF
	for d: Vector2 in directions:
		var n := Vector2(-d.y, d.x)
		var min_u := INF
		var max_u := -INF
		var min_v := INF
		var max_v := -INF
		for p: Vector2 in points:
			min_u = minf(min_u, p.dot(d))
			max_u = maxf(max_u, p.dot(d))
			min_v = minf(min_v, p.dot(n))
			max_v = maxf(max_v, p.dot(n))
		var aire_r := (max_u - min_u) * (max_v - min_v)
		if aire_r < meilleure_aire and aire_r > 0.01:
			meilleure_aire = aire_r
			var lu := (max_u - min_u) * 0.5
			var lv := (max_v - min_v) * 0.5
			var centre := d * (min_u + max_u) * 0.5 + n * (min_v + max_v) * 0.5
			if lu >= lv or axe != Vector2.ZERO:
				meilleur = {"c": centre, "u": d, "l": lu, "w": lv}
			else:
				meilleur = {"c": centre, "u": n, "l": lv, "w": lu}   # le faîte suit le côté le plus long
	return meilleur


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
	_carreaux[cle] = {"noeud": noeud, "nombre": (c["liste"] as Array).size(), "complet": true, "faces": boite[2],
		"interieurs": c["interieurs"], "fin": bool(c["fin"]), "vitres": int(boite[3])}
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


## (1.59.0) Texte de la commande « ruines » : les bâtiments à porte en ruine les plus proches de p, et le compte.
func detail_ruines(p: Vector2) -> String:
	var total := 0
	var en_ruine: Array = []                              # [distance, texte]
	for cle: Vector2i in _carreaux:
		for d: Dictionary in _carreaux[cle].get("interieurs", []):
			total += 1
			var r: Dictionary = d.get("ruine", {})
			if r.is_empty():
				continue
			var dist := _distance_contour(p, d["points"] as PackedVector2Array)
			en_ruine.append([dist, "%s à %.0f m : %s" % [TYPES.nom(int(d.get("type", 0))), dist, RUINES.texte(r)]])
	en_ruine.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var lignes := PackedStringArray(["Ruines : %d bâtiments à porte sur %d chargés (quartier ici : %s)." % [en_ruine.size(), total,
		_nom_quartier(p)]])
	for k in mini(8, en_ruine.size()):
		lignes.append(str(en_ruine[k][1]))
	return "\n".join(lignes)


# État du quartier au point p du monde (commande « ruines »).
static func _nom_quartier(p: Vector2) -> String:
	var ll := GEO.lat_lon(p.x, p.y)
	var q := RUINES.quartier(ll.y, ll.x)
	if q < RUINES.QUARTIER_TRES:
		return "dévasté"
	if q < RUINES.QUARTIER_ABIME:
		return "abîmé"
	return "épargné"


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
