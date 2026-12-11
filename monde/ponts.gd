# Ponts (1.73.0) : les vrais ponts d'OpenStreetMap (routes, voies ferrées, passerelles marquées « bridge » dans la
# couche « transportation » des tuiles vectorielles) posés au-dessus du relief : tablier qui suit le sol aux deux
# bouts, garde-corps, piles. Certains sont ruinés (tablier cassé au milieu ou à moitié emporté, garde-corps tombés).
# Toute la logique est dans monde/ponts_plan.gd ; ici : lecture des tuiles dans un fil, pose autour du joueur,
# collision (on marche sur le tablier), téléportation de test (commande « ponts »).
# Un pont n'est construit que là où le relief passe au moins 1,2 m dessous : une rivière doit être arrivée avant
# (le monde fait « refaire_tout » à chaque rivière, lac ou côte reçue).
extends Node3D

const GEO := preload("res://noyau/geo.gd")                # mètres ↔ latitude / longitude
const PROFIL := preload("res://noyau/profil.gd")          # distances (selon le déplacement)
const MVT := preload("res://noyau/mvt.gd")                # lecture des tuiles vectorielles
const TUILES_OSM := preload("res://noyau/tuiles_osm.gd")  # fichiers et bornes des tuiles
const PLAN := preload("res://monde/ponts_plan.gd")        # logique pure des ponts
const TUNNEL := preload("res://monde/tunnels_plan.gd")    # logique pure des tunnels (1.86.0)
const TERRASSEMENT := preload("res://noyau/terrassement.gd")   # tranchées des entrées de tunnel
const CHRONO := preload("res://monde/chrono.gd")          # étapes lentes notées pour « saccades »

const ATTENTE_MAX := 15.0                                 # secondes d'attente du relief réel avant de construire quand même
const MARGE := 200.0                                      # un pont n'est retiré qu'à cette distance de plus que celle de pose (m)
const COLLISION_MARGE := 60.0                             # la collision est retirée à cette distance de plus que celle des collisions (m)

## Le nœud du relief (sol.gd) : altitude du sol sous les ponts.
var sol: Node3D
## Les tuiles vectorielles (tuiles_osm.gd).
var tuiles_osm: Node
## Le joueur (on construit autour de lui).
var cible: Node3D
## Faux : ponts cachés (commande « ponts non »).
var active := true
## Augmente à chaque pont posé ou retiré.
var version := 0
## Ruine forcée pour l'essai : -1 d'après le quartier (normal), 0 aucun pont ruiné, 1 tous ruinés.
var ruine_forcee := -1

var _tuiles := {}                                         # Vector2i → liste des ponts lus, ou numéro de la tâche en cours
var _boites := {}                                         # Vector2i → tableau où le fil range sa liste
var _ponts := {}                                          # id → {classe, pts, graine, etat, noeud, corps, faces, attente, ruine}
var _file: Array[String] = []                             # ponts à construire, du plus proche au plus loin
var _origine := Vector2.INF                               # origine du monde lors du dernier passage
var _attente := 0.0                                       # secondes avant le prochain passage
var _materiau := StandardMaterial3D.new()                 # couleur des sommets, mat

enum { A_FAIRE, CONSTRUIT, INUTILE }                      # état d'un pont


func _ready() -> void:
	_materiau.vertex_color_use_as_albedo = true           # couleurs de la charte dans les sommets
	_materiau.vertex_color_is_srgb = true
	_materiau.roughness = 0.95
	_materiau.cull_mode = BaseMaterial3D.CULL_DISABLED    # vu des deux côtés (dessous des tabliers, tranches)
	get_parent().get_node("Interface/Console").ajouter("ponts",
		"ponts : où en sont les ponts (OSM) ; ponts aller [n] : au n-ième plus proche ; ponts non / oui : les cacher / montrer ; ponts ruine oui|non|auto : tous ruinés / aucun / selon le quartier", _cmd_ponts)


## Efface tout (téléportation : l'origine change ; les ponts lus restent, ils sont en latitude / longitude).
func vider() -> void:
	for id: String in _ponts.keys():
		_retirer(id)
	_file.clear()


## Refait tous les ponts à leur tour (le relief a changé : rivières, lacs, côtes arrivés).
func refaire_tout() -> void:
	for id: String in _ponts.keys():
		_retirer(id)
		(_ponts[id] as Dictionary)["attente"] = -1.0


func _exit_tree() -> void:
	vider()
	for t: Vector2i in _boites.keys():
		var tache: int = _tuiles[t]
		WorkerThreadPool.wait_for_task_completion(tache)


func distance() -> float:
	return PROFIL.valeur("batiments")


func _process(delta: float) -> void:
	if cible == null or sol == null or tuiles_osm == null:
		return
	visible = active
	if GEO.origine != _origine:
		vider()                                           # les positions en mètres changent : tout est reposé
		_origine = GEO.origine
	_ranger_lectures()
	_attente -= delta
	if _attente <= 0.0:
		_attente = 0.5                                    # on regarde deux fois par seconde
		_passer_en_revue()
	if active and not _file.is_empty():
		var id: String = _file.pop_front()
		if _ponts.has(id) and int((_ponts[id] as Dictionary)["etat"]) == A_FAIRE:
			var t0 := Time.get_ticks_usec()
			_construire(id)
			CHRONO.etape("Pont", t0)


# Lit les tuiles voisines, retire les ponts loin, dresse la file des ponts à construire, règle les collisions.
func _passer_en_revue() -> void:
	var p := Vector2(cible.position.x, cible.position.z)
	var d := distance()
	var no := GEO.lat_lon(p.x - d, p.y - d)               # coin nord-ouest (lat, lon)
	var se := GEO.lat_lon(p.x + d, p.y + d)
	for t: Vector2i in TUILES_OSM.tuiles_de(Rect2(no.y, se.x, se.y - no.y, no.x - se.x)):
		_lue(t)
	var portee_collision := PROFIL.valeur("collisions")
	var a_construire: Array = []
	for id: String in _ponts.keys():
		var b: Dictionary = _ponts[id]
		var distance_pont := _distance(b, p)
		if int(b["etat"]) == CONSTRUIT:
			if distance_pont > d + MARGE:
				_retirer(id)
				continue
			if not b.has("corps") and distance_pont <= portee_collision:
				_donner_collision(b)
			elif b.has("corps") and distance_pont > portee_collision + COLLISION_MARGE:
				_retirer_collision(b)
		elif int(b["etat"]) == A_FAIRE and distance_pont <= d and not _file.has(id):
			a_construire.append([distance_pont, id])
	a_construire.sort()
	for e: Array in a_construire:
		_file.append(str(e[1]))


# Distance (m) du joueur au point le plus proche du pont (ses points, mesurés dans le repère actuel).
func _distance(b: Dictionary, p: Vector2) -> float:
	var meilleur := INF
	for q: Vector2 in (b["pts"] as PackedVector2Array):
		var xz := GEO.xz(q.y, q.x)
		meilleur = minf(meilleur, xz.distance_to(p))
	return meilleur


# Vrai quand les ponts de cette tuile sont lus ; lance la lecture sinon. Les ponts lus rejoignent la liste.
func _lue(t: Vector2i) -> bool:
	if _tuiles.has(t):
		return _tuiles[t] is Array
	var e: int = tuiles_osm.etat(t)                       # 0 en route, 1 gardée, 2 introuvable
	if e == 2:
		_tuiles[t] = []
		return true
	if e == 0:
		return false
	var fichier := TUILES_OSM.DOSSIER + "%d_%d_%d.pbf" % [TUILES_OSM.ZOOM, t.x, t.y]
	var boite: Array = []
	_boites[t] = boite
	_tuiles[t] = WorkerThreadPool.add_task(_tache_lire.bind(t, fichier, boite))
	return false


# Lectures finies : les ponts nouveaux sont rangés.
func _ranger_lectures() -> void:
	for t: Vector2i in _boites.keys():
		var tache: int = _tuiles[t]
		if not WorkerThreadPool.is_task_completed(tache):
			continue
		WorkerThreadPool.wait_for_task_completion(tache)
		var boite: Array = _boites[t]
		var liste: Array = boite[0] if not boite.is_empty() else []
		_tuiles[t] = liste
		_boites.erase(t)
		for p: Dictionary in liste:
			var id := str(p["id"])
			if not _ponts.has(id):
				_ponts[id] = {"classe": p["classe"], "pts": p["pts"], "graine": hash(id) & 0x7fffffff, "etat": A_FAIRE, "attente": -1.0, "tunnel": bool(p.get("tunnel", false))}


# (Fil) Ponts d'une tuile.
func _tache_lire(t: Vector2i, fichier: String, boite: Array) -> void:
	var octets := FileAccess.get_file_as_bytes(fichier)
	if octets.is_empty():
		boite.append([])
		return
	boite.append(PLAN.lire(MVT.lire(octets, PackedStringArray(["transportation"])), t))


# Construit un pont : relief sous lui, tablier, état, maillage. Si le relief réel n'est pas encore là, on attend (15 s au plus).
func _construire(id: String) -> void:
	var b: Dictionary = _ponts[id]
	var pts_m := PackedVector2Array()
	for q: Vector2 in (b["pts"] as PackedVector2Array):
		pts_m.append(GEO.xz(q.y, q.x))
	var maintenant := Time.get_ticks_msec() / 1000.0
	if float(b["attente"]) < 0.0:
		b["attente"] = maintenant
	var a: Array = PLAN.recouper(pts_m)
	var longueur: float = a[2]
	if longueur < PLAN.LONGUEUR_MIN:
		b["etat"] = INUTILE
		return
	var xz: PackedVector2Array = a[0]
	var s: PackedFloat32Array = a[1]
	for point: Vector2 in [xz[0], xz[xz.size() / 2], xz[xz.size() - 1]]:
		if int(sol.altitude.etat(point.x, point.y)) == 0 and (bool(b.get("tunnel", false)) or maintenant - float(b["attente"]) < ATTENTE_MAX):   # (un tunnel creuse le sol : il attend le vrai relief, sans limite)
			_file.append(id)                              # relief pas encore là : on reviendra
			return
	if bool(b.get("tunnel", false)):
		_construire_tunnel(b, pts_m[0], xz, s, longueur)
		return
	var h := PackedFloat32Array()
	for q: Vector2 in xz:
		h.append(sol.altitude.hauteur(q.x, q.y))
	var y := PLAN.tablier(h, s)
	if not PLAN.utile(h, y, longueur):
		b["etat"] = INUTILE                               # le relief ne passe pas dessous : la route reste sur le sol
		return
	var milieu := GEO.lat_lon(xz[xz.size() / 2].x, xz[xz.size() / 2].y)   # (lat, lon)
	var r: Dictionary = PLAN.ruine(int(b["graine"]), milieu.y, milieu.x, str(b["classe"]), longueur)
	if ruine_forcee == 0:
		r = {"degre": 0.0, "trous": [], "garde": 0.0}
	elif ruine_forcee == 1 and float(r["degre"]) <= 0.0:
		r = PLAN.ruine(int(b["graine"]), milieu.y, milieu.x, str(b["classe"]), longueur, true)
	b["ruine"] = r
	# Coordonnées locales : le nœud est posé au premier point.
	var origine_pont := xz[0]
	var xz_local := PackedVector2Array()
	for q: Vector2 in xz:
		xz_local.append(q - origine_pont)
	var g: Dictionary = PLAN.construire(xz_local, s, y, h, str(b["classe"]), r, int(b["graine"]))
	var positions: PackedVector3Array = g["pos"]
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = positions
	tableaux[Mesh.ARRAY_NORMAL] = g["nor"]
	tableaux[Mesh.ARRAY_COLOR] = g["col"]
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var noeud := MeshInstance3D.new()
	noeud.mesh = maillage
	noeud.material_override = _materiau
	noeud.position = Vector3(origine_pont.x, 0.0, origine_pont.y)
	add_child(noeud)
	b["noeud"] = noeud
	b["faces"] = positions
	b["longueur"] = longueur
	b["etat"] = CONSTRUIT
	b["depart"] = pts_m[0]
	version += 1


# (1.86.0) Tunnel : plancher, tube sous le relief où le sol passe assez haut, tranchée creusée aux entrées.
func _construire_tunnel(b: Dictionary, depart: Vector2, xz: PackedVector2Array, s: PackedFloat32Array, longueur: float) -> void:
	var h := PackedFloat32Array()
	for q: Vector2 in xz:
		h.append(sol.altitude.hauteur_naturelle(q.x, q.y))   # le relief réel (la tranchée déjà creusée ne compte pas)
	var y := TUNNEL.plancher(h, s)
	if not TUNNEL.utile(h, y, longueur):
		b["etat"] = INUTILE                               # relief plat ou trop épais : la route reste sur le sol
		return
	var t := TUNNEL.tube(h, y)
	var demi: float = TUNNEL.demi_largeur(str(b["classe"])) + TUNNEL.MUR
	var rayon := demi + TUNNEL.FONDU + 1.5
	# Tranchée : chaque case proche de la voie où le sol est moins de COUVERT_CREUSE au-dessus du plancher.
	var meilleures := {}                                  # case → [distance à l'axe, hauteur du plancher]
	for i in xz.size():
		if h[i] - y[i] >= TUNNEL.COUVERT_CREUSE:
			continue
		var ll := GEO.lat_lon(xz[i].x, xz[i].y)
		for e: Array in TERRASSEMENT.autour(ll.x, ll.y, rayon):
			var c: Vector2i = e[0]
			var d: float = e[1]
			if not meilleures.has(c) or float((meilleures[c] as Array)[0]) > d:
				meilleures[c] = [d, y[i]]
	var creuses := 0
	for c: Vector2i in meilleures.keys():
		var m: Array = meilleures[c]
		var poids := TUNNEL.poids(float(m[0]), demi)
		if poids <= 0.0:
			continue
		var cc := TERRASSEMENT.centre(c)
		var p := GEO.xz(cc.x, cc.y)
		var ecart := (float(m[1]) - TUNNEL.CREUSE_SOUS) - float(sol.altitude.hauteur_naturelle(p.x, p.y))
		if ecart < 0.0 and TERRASSEMENT.creuser_jusqu_a(c, ecart * poids):
			creuses += 1
	# Trappes : le sol est percé là où il passerait à travers le tube (sinon la pente du sol barre l'entrée).
	var perces := 0
	for i in xz.size():
		var couvert := h[i] - y[i]
		if couvert < TUNNEL.COUVERT_TOIT or couvert >= TUNNEL.COUVERT_TRAPPE:
			continue
		var ll2 := GEO.lat_lon(xz[i].x, xz[i].y)
		for e: Array in TERRASSEMENT.autour(ll2.x, ll2.y, TUNNEL.demi_largeur(str(b["classe"])) + 0.5):
			if TERRASSEMENT.poser_trappe(e[0]):
				perces += 1
	if creuses > 0 or perces > 0:
		var monde := get_parent()
		for i in range(0, xz.size(), 3):
			if h[i] - y[i] < TUNNEL.COUVERT_TRAPPE:
				sol.refaire_en(xz[i].x, xz[i].y, rayon + 6.0)
				monde.get_node("Foret").replanter_pres(Vector3(xz[i].x, 0.0, xz[i].y))
				monde.get_node("Herbe").replanter_pres(Vector3(xz[i].x, 0.0, xz[i].y))
	var xz_local := PackedVector2Array()
	for q: Vector2 in xz:
		xz_local.append(q - xz[0])
	var g: Dictionary = TUNNEL.construire(xz_local, s, y, t, str(b["classe"]))
	var positions: PackedVector3Array = g["pos"]
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = positions
	tableaux[Mesh.ARRAY_NORMAL] = g["nor"]
	tableaux[Mesh.ARRAY_COLOR] = g["col"]
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var noeud := MeshInstance3D.new()
	noeud.mesh = maillage
	noeud.material_override = _materiau
	noeud.position = Vector3(xz[0].x, 0.0, xz[0].y)
	add_child(noeud)
	b["noeud"] = noeud
	b["faces"] = positions
	b["longueur"] = longueur
	b["ruine"] = {"degre": 0.0, "trous": [], "garde": 0.0}
	b["etat"] = CONSTRUIT
	b["depart"] = depart
	version += 1


# Collision : le tablier, les garde-corps et les piles en un seul corps statique (couche 1, comme les bâtiments).
func _donner_collision(b: Dictionary) -> void:
	var noeud: Node3D = b["noeud"]
	var corps := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(corps, get_world_3d().space)
	PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), noeud.position))
	PhysicsServer3D.body_set_collision_layer(corps, 1)
	PhysicsServer3D.body_set_collision_mask(corps, 0)
	var forme := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(forme, {"faces": b["faces"], "backface_collision": true})
	PhysicsServer3D.body_add_shape(corps, forme)
	b["corps"] = corps
	b["forme"] = forme


func _retirer_collision(b: Dictionary) -> void:
	if b.has("corps"):
		PhysicsServer3D.free_rid(b["corps"])
		PhysicsServer3D.free_rid(b["forme"])
		b.erase("corps")
		b.erase("forme")


# Retire le pont posé (maillage et collision) ; il pourra être refait.
func _retirer(id: String) -> void:
	var b: Dictionary = _ponts[id]
	_retirer_collision(b)
	if b.has("noeud"):
		(b["noeud"] as Node).queue_free()
		b.erase("noeud")
		b.erase("faces")
		version += 1
	b["etat"] = A_FAIRE
	_file.erase(id)


## Description pour la commande « ponts ».
func detail() -> String:
	var construits := 0
	var ruines := 0
	var inutiles := 0
	var collisions := 0
	var tunnels := 0
	for id: String in _ponts:
		var b: Dictionary = _ponts[id]
		match int(b["etat"]):
			CONSTRUIT:
				construits += 1
				ruines += 1 if float((b["ruine"] as Dictionary)["degre"]) > 0.0 else 0
				collisions += 1 if b.has("corps") else 0
				tunnels += 1 if bool(b.get("tunnel", false)) else 0
			INUTILE:
				inutiles += 1
	return "Ponts et tunnels : %d connus (OSM), %d construits dont %d tunnels et %d ruinés (%d avec collision), %d laissés au sol (relief plat dessous), %d à faire, jusqu'à %d m%s" % [
		_ponts.size(), construits, tunnels, ruines, collisions, inutiles, _file.size(), roundi(distance()),
		"" if active else " (cachés)"]


# Les ponts connus, du plus proche au plus loin : [[distance, id]…] (utile = ceux qu'on construit : état A_FAIRE ou CONSTRUIT).
func _proches() -> Array:
	var p := Vector2(cible.position.x, cible.position.z)
	var liste: Array = []
	for id: String in _ponts:
		var b: Dictionary = _ponts[id]
		if int(b["etat"]) == INUTILE:
			continue
		liste.append([_distance(b, p), id])
	liste.sort()
	return liste


# « ponts », « ponts aller 2 », « ponts non », « ponts ruine oui ».
func _cmd_ponts(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return detail()
	match mots[0]:
		"non", "oui":
			active = mots[0] == "oui"
			return detail()
		"ruine":
			if mots.size() < 2 or not (mots[1] in ["oui", "non", "auto"]):
				return "Utilisation : ponts ruine oui | non | auto."
			ruine_forcee = {"oui": 1, "non": 0, "auto": -1}[mots[1]]
			refaire_tout()
			return "Ponts refaits : ruine " + ("forcée sur tous" if ruine_forcee == 1 else ("aucune" if ruine_forcee == 0 else "d'après le quartier")) + "."
		"aller":
			var liste := _proches()
			if liste.is_empty():
				return "Aucun pont connu autour (tuiles OSM pas encore lues, ou pas de pont ici)."
			var rang := clampi((int(mots[1]) if mots.size() > 1 else 1) - 1, 0, liste.size() - 1)
			var b: Dictionary = _ponts[str(liste[rang][1])]
			var q: Vector2 = (b["pts"] as PackedVector2Array)[0]   # (longitude, latitude) du premier bout, au niveau du sol
			var refus := str(get_parent().teleporter(q.y, q.x))
			return "Pont %d/%d (%s, %d m) : %s" % [rang + 1, liste.size(), b["classe"], roundi(float(liste[rang][0])), "arrivé au premier bout" if refus == "" else refus]
	return "Utilisation : ponts | ponts aller [n] | ponts non / oui | ponts ruine oui|non|auto."
