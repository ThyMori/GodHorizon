# Intérieurs des bâtiments (1.33.0 ; pièces et couloirs en 1.34.0 ; étages et escalier en 1.35.0).
# Les bâtiments à porte (monde/batiments.gd) proches du joueur (PROFIL « interieurs ») reçoivent un intérieur :
# plancher au niveau du seuil, plafond sous le toit, murs intérieurs épais (contour décalé de PLAN.EPAISSEUR)
# avec l'embrasure de la porte (tableaux, linteau, seuil). Tout vient de la forme OSM : le même bâtiment a
# toujours le même intérieur, rien n'est sauvegardé. Un intérieur s'en va quand on s'éloigne.
# Étages (1.35.0) : planchers percés d'une trémie au-dessus de l'escalier, garde-corps autour, cloisons propres à
# chaque étage. L'escalier a des marches à l'œil, mais une pente lisse pour la collision (une marche arrête la
# capsule du joueur, voir 1.33.1).
# Collision : planchers, murs intérieurs, cloisons, embrasure, pente de l'escalier, garde-corps (les murs
# extérieurs bloquent déjà, voir batiments.gd).
extends Node3D

const PROFIL := preload("res://noyau/profil.gd")          # distance des intérieurs (selon le déplacement)
const PLAN := preload("res://monde/plan_interieur.gd")    # décalage des murs, porte (logique pure)
const CHARTE := preload("res://interface/charte.gd")      # couleurs du dedans
const FORET := preload("res://monde/foret.gd")            # hasard fixe (nuance de chaque bâtiment)
const CHRONO := preload("res://monde/chrono.gd")          # (1.48.3) étapes lentes notées pour « saccades »
const RUINES := preload("res://monde/ruines.gd")          # (1.59.0) brèches et trous du toit des ruines

const PAR_IMAGE := 1                                      # intérieurs construits au plus par image
const PAR_IMAGE_ATTENTE := 3                              # (1.99.1) ... et pendant l'écran d'attente (arrivée, téléportation) : le plus proche d'abord, vite
const CALCULS_MAX := 4                                    # plans calculés en même temps dans des fils (1.35.0)
const MARGE := 10.0                                       # un intérieur part au-delà de la distance + MARGE (m) : pas de va-et-vient
const REVUE := 0.25                                       # secondes entre deux recherches des bâtiments proches

## Les bâtiments (monde/batiments.gd), réglé par le monde.
var batiments: Node3D
## Le joueur, réglé par le monde.
var cible: Node3D
## Faux : intérieurs coupés (commande « interieurs non »).
var active := true
## Durée de construction du dernier intérieur (ms, commande « interieurs »).
var duree := 0.0

var _poses := {}                                          # clé → {noeud, corps, forme}
var _calculs := {}                                        # clé → {b, tache, puis dedans, plan…} : plans en calcul dans un fil
var _attente := 0.0                                       # temps depuis la dernière recherche (s)
var _version := -1                                        # version des bâtiments lors de la dernière recherche


func distance() -> float:
	return PROFIL.valeur("interieurs")


## Efface tout (téléportation : l'origine change).
func vider() -> void:
	for cle: String in _poses.keys():
		_retirer(cle)
	_attendre_calculs()
	_version = -1


# Attend la fin de tous les calculs en cours et les oublie (chaque tâche lancée doit être attendue).
func _attendre_calculs() -> void:
	for cle: String in _calculs:
		WorkerThreadPool.wait_for_task_completion(int(_calculs[cle]["tache"]))
	_calculs.clear()


func _process(delta: float) -> void:
	if batiments == null or cible == null:
		return
	_attente += delta
	var changement := int(batiments.version) != _version
	if _attente < REVUE and not changement:
		return
	_attente = 0.0
	if not active:
		vider()
		return
	_version = int(batiments.version)
	var p := Vector2(cible.position.x, cible.position.z)
	var d := distance()
	var voulus := {}                                      # clé → description
	for e: Array in batiments.avec_porte_pres(p, d + MARGE):
		voulus[e[0]] = e[1]
	for cle: String in _poses.keys():
		if not voulus.has(cle) or not is_same(voulus[cle], _poses[cle]["description"]):
			_retirer(cle)                                 # trop loin, ou carreau refait (relief arrivé) : parti
	for cle: String in _calculs.keys():
		var c: Dictionary = _calculs[cle]
		if (not voulus.has(cle) or not is_same(voulus[cle], c["b"])) and WorkerThreadPool.is_task_completed(int(c["tache"])):
			WorkerThreadPool.wait_for_task_completion(int(c["tache"]))
			_calculs.erase(cle)                           # plus voulu (ou bâtiment refait) : résultat jeté
	# Le plan (étages, escalier, pièces : jusqu'à 10 ms pour un grand bâtiment) est calculé dans un fil ;
	# le maillage est fait ici quand il est prêt, un par image.
	var construits := 0
	var en_route := false
	var par_image := PAR_IMAGE_ATTENTE if bool(cible.get("gele")) else PAR_IMAGE
	var proches: Array = batiments.avec_porte_pres(p, d)
	var vit: Vector3 = cible.get("velocity")
	trier_par_priorite(proches, p, Vector2(vit.x, vit.z))   # (1.99.1) le plus proche et le plus en face d'abord
	for e: Array in proches:
		var cle: String = e[0]
		var b: Dictionary = e[1]
		if _poses.has(cle):
			continue
		if _calculs.has(cle):
			var c: Dictionary = _calculs[cle]
			if not is_same(c["b"], b):
				continue                                  # ancien calcul : jeté quand il aura fini
			if construits >= par_image or not WorkerThreadPool.is_task_completed(int(c["tache"])):
				en_route = true
				continue
			WorkerThreadPool.wait_for_task_completion(int(c["tache"]))
			_calculs.erase(cle)
			_construire(cle, b, c["resultat"])
			construits += 1
		elif _calculs.size() < CALCULS_MAX:
			var resultat := {"b": b}                      # (1.48.3) à part : seul le fil y écrit (pas de lecture croisée)
			var c := {"b": b, "resultat": resultat}
			c["tache"] = WorkerThreadPool.add_task(_calculer.bind(resultat), false, "Plan d'un intérieur")
			_calculs[cle] = c
			en_route = true
	if construits > 0 or en_route:
		_attente = REVUE                                  # il en reste peut-être : on revient à l'image suivante


## (1.99.1) Priorité d'un intérieur (plus petit = plus pressé) : distance du joueur à la porte du bâtiment (0 dedans),
## réduite de 30 % quand on marche vers lui (l'intérieur arrive à l'approche de l'entrée, pas derrière soi).
static func priorite(p: Vector2, vitesse: Vector2, b: Dictionary) -> float:
	var pts: PackedVector2Array = b["points"]
	if Geometry2D.is_point_in_polygon(p, pts):
		return 0.0                                        # on est dedans : c'est le plus pressé
	var bords: PackedVector2Array = b["bords"]
	var porte := (bords[0] + bords[1]) * 0.5 if bords.size() == 2 else pts[0]
	var ecart := porte - p
	var dist := ecart.length()
	if vitesse.length() > 0.5 and dist > 0.01:
		dist *= 1.0 - 0.3 * maxf(0.0, vitesse.normalized().dot(ecart / dist))   # en face : jusqu'à 30 % plus pressé
	return dist


## (1.99.1) Trie la liste [clé, description] de batiments.avec_porte_pres par priorité croissante.
static func trier_par_priorite(liste: Array, p: Vector2, vitesse: Vector2) -> void:
	var notes := {}                                       # clé → priorité (calculée une fois)
	for e: Array in liste:
		notes[e[0]] = priorite(p, vitesse, e[1])
	liste.sort_custom(func(a: Array, b: Array) -> bool: return float(notes[a[0]]) < float(notes[b[0]]))


# Dans un fil : murs intérieurs et plan du bâtiment (logique pure, rien du jeu n'est touché). Résultat dans c.
static func _calculer(c: Dictionary) -> void:
	var b: Dictionary = c["b"]
	var points: PackedVector2Array = b["points"]
	var porte: int = b["porte"]
	var bords: PackedVector2Array = b["bords"]
	var plancher: float = b["plancher"]
	var plafond: float = float(b["toit"]) - PLAN.SOUS_TOIT   # sous l'épaisseur du toit
	var normales_dehors := PLAN.normales_dehors(points)
	var dedans := PLAN.decaler(points, normales_dehors, PLAN.EPAISSEUR)   # pied des murs intérieurs
	var forme := dedans                                   # plancher : contour intérieur, sinon extérieur s'il est emmêlé
	if Geometry2D.triangulate_polygon(forme).is_empty():
		forme = points
	# Fenêtres (1.36.0) sur le nu intérieur : aucune cloison n'y aboutit (une par place, tous étages confondus).
	var vitres: Array = []
	var vues := {}
	for f: Array in b.get("fenetres", []):
		var i_mur: int = f[0]
		var o: Rect2 = f[1]
		var cle := "%d_%d" % [i_mur, roundi(o.position.x * 100.0)]
		if vues.has(cle):
			continue                                      # même place à un autre étage
		vues[cle] = true
		var a := points[i_mur]
		var dir := (points[(i_mur + 1) % points.size()] - a).normalized()
		var vers_dedans := -normales_dehors[i_mur] * PLAN.EPAISSEUR
		vitres.append([a + dir * o.position.x + vers_dedans, a + dir * o.end.x + vers_dedans])
	var plan: Dictionary = b.get("plan", {})              # (1.38.0) déjà calculé avec les fenêtres pièce par pièce
	if plan.is_empty() and forme == dedans and porte >= 0 and bords.size() == 2:
		plan = PLAN.plan(dedans, bords, int(b["graine"]), plafond - plancher, vitres, int(b.get("type", 0)))   # (1.37.0) gabarit du type
	c["normales_dehors"] = normales_dehors
	c["dedans"] = dedans
	c["forme"] = forme
	c["plan"] = plan
	_geometrie(b, c)                                      # (1.48.3) maillage préparé ici aussi, dans le fil


# (Fil, 1.48.3) Géométrie de l'intérieur (murs, embrasure, rampe, planchers, cloisons, volées) : faite dans le
# fil du plan, pour que le fil principal n'ait plus qu'à poser le maillage et la collision. Résultat dans calcul.
static func _geometrie(b: Dictionary, calcul: Dictionary) -> void:
	var points: PackedVector2Array = b["points"]
	var plancher: float = b["plancher"]
	var plafond: float = float(b["toit"]) - PLAN.SOUS_TOIT   # sous l'épaisseur du toit
	var porte: int = b["porte"]
	var bords: PackedVector2Array = b["bords"]
	var normales_dehors: PackedVector2Array = calcul["normales_dehors"]
	var dedans: PackedVector2Array = calcul["dedans"]     # pied des murs intérieurs
	var origine := points[0]                              # le maillage est posé là (nombres petits)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var couleurs := PackedColorArray()
	var m := points.size()
	var haut_porte := plancher + PLAN.HAUTEUR_PORTE
	var nuance := lerpf(0.9, 1.06, FORET.alea(int(b["graine"]), 0, 73))   # pas deux maisons du même blanc
	var c_mur := CHARTE.BATI_INTERIEUR * nuance
	c_mur.a = 1.0
	var c_cloison := CHARTE.BATI_CLOISON * nuance           # cloisons un peu plus sombres : on lit les pièces
	c_cloison.a = 1.0
	# Murs intérieurs : tournés vers le dedans, percés de la porte et des fenêtres (1.36.0 : mêmes places que
	# dehors, ramenées le long du mur intérieur ; les embrasures et les vitres sont dans batiments.gd).
	var ouvertures_par_mur := {}                          # numéro du mur → Rect2 (début depuis points[i], bas, largeur, hauteur)
	for f: Array in b.get("fenetres", []):
		var i_mur: int = f[0]
		if not ouvertures_par_mur.has(i_mur):
			ouvertures_par_mur[i_mur] = []
		(ouvertures_par_mur[i_mur] as Array).append(f[1])
	var ruine: Dictionary = b.get("ruine", {})            # (1.59.0) mêmes brèches que dehors
	for br: Dictionary in ruine.get("breches", []):
		var i_mur: int = br["mur"]
		if not ouvertures_par_mur.has(i_mur):
			ouvertures_par_mur[i_mur] = []
		(ouvertures_par_mur[i_mur] as Array).append_array(br["rects"])
	var haut_murs := float(b["toit"]) if not ruine.is_empty() else plafond   # ruine : murs jusqu'au chaperon (pas de jour au-dessus)
	if porte >= 0 and bords.size() == 2:
		if not ouvertures_par_mur.has(porte):
			ouvertures_par_mur[porte] = []
		(ouvertures_par_mur[porte] as Array).append(Rect2(points[porte].distance_to(bords[0]), plancher, bords[0].distance_to(bords[1]), PLAN.HAUTEUR_PORTE))
	for i in m:
		if normales_dehors[i] == Vector2.ZERO:
			continue
		var a := dedans[i] - origine
		var e := dedans[(i + 1) % m] - origine
		var n := -normales_dehors[i]                      # vers l'intérieur
		var nm := Vector3(n.x, 0.0, n.y)
		var dir := (e - a).normalized()                   # le long du mur
		var longueur := a.distance_to(e)
		if longueur < 0.001:
			continue                                      # mur intérieur nul
		var decalage := (points[i] + n * PLAN.EPAISSEUR - dedans[i]).dot(dir)   # début du mur dehors, compté le long du mur dedans
		var ouvertures: Array = []
		if dir.dot(points[(i + 1) % m] - points[i]) > 0.0:   # (mur retourné par un angle très aigu : plein)
			for o: Rect2 in ouvertures_par_mur.get(i, []):
				ouvertures.append(Rect2(o.position.x + decalage, o.position.y, o.size.x, o.size.y))
		for r: Rect2 in PLAN.pans(longueur, plancher, haut_murs, ouvertures):
			_mur(sommets, normales, couleurs, a + dir * r.position.x, a + dir * r.end.x, r.position.y, r.end.y, nm, c_mur)
	# Embrasure de la porte : deux tableaux, le dessous du linteau et le seuil (entre le mur extérieur et le dedans).
	if porte >= 0 and bords.size() == 2:
		var n := -normales_dehors[porte]
		var o0 := bords[0] - origine                      # bords côté extérieur
		var o1 := bords[1] - origine
		var i0 := o0 + n * PLAN.EPAISSEUR                 # bords côté intérieur
		var i1 := o1 + n * PLAN.EPAISSEUR
		var dir := (o1 - o0).normalized()                 # le long du mur
		_mur(sommets, normales, couleurs, o0, i0, plancher, haut_porte, Vector3(dir.x, 0.0, dir.y), c_mur)    # tableau côté d0 (regarde la porte)
		_mur(sommets, normales, couleurs, o1, i1, plancher, haut_porte, Vector3(-dir.x, 0.0, -dir.y), c_mur)  # tableau côté d1
		var y := haut_porte
		_triangle(sommets, normales, couleurs, Vector3(o0.x, y, o0.y), Vector3(o1.x, y, o1.y), Vector3(i1.x, y, i1.y), Vector3.DOWN, c_mur)   # dessous du linteau
		_triangle(sommets, normales, couleurs, Vector3(o0.x, y, o0.y), Vector3(i1.x, y, i1.y), Vector3(i0.x, y, i0.y), Vector3.DOWN, c_mur)
		y = plancher
		_triangle(sommets, normales, couleurs, Vector3(o0.x, y, o0.y), Vector3(o1.x, y, o1.y), Vector3(i1.x, y, i1.y), Vector3.UP, CHARTE.BATI_PLANCHER)   # seuil
		_triangle(sommets, normales, couleurs, Vector3(o0.x, y, o0.y), Vector3(i1.x, y, i1.y), Vector3(i0.x, y, i0.y), Vector3.UP, CHARTE.BATI_PLANCHER)
	# Rampe devant la porte (1.33.1) : le plancher est réglé sur le relief exact, mais le sol où l'on marche est
	# simplifié (points tous les 4 m : jusqu'à 30 cm d'écart). Une marche de plus de 9 cm arrête la capsule du
	# joueur ; la rampe (18°) rattrape l'écart. Plus basse que le sol, elle est cachée dessous.
	if porte >= 0 and bords.size() == 2:
		var dehors := normales_dehors[porte]              # vers l'extérieur
		var dir := (bords[1] - bords[0]).normalized()     # le long du mur
		var h0 := bords[0] - dir * PLAN.RAMPE_DEBORD - origine   # haut de la rampe, contre le mur
		var h1 := bords[1] + dir * PLAN.RAMPE_DEBORD - origine
		var b0 := h0 + dehors * PLAN.RAMPE_LONGUEUR       # bas de la rampe
		var b1 := h1 + dehors * PLAN.RAMPE_LONGUEUR
		var yb := plancher - PLAN.RAMPE_DESCENTE
		var haut0 := Vector3(h0.x, plancher, h0.y)
		var haut1 := Vector3(h1.x, plancher, h1.y)
		var bas0 := Vector3(b0.x, yb, b0.y)
		var bas1 := Vector3(b1.x, yb, b1.y)
		var pente := (bas0 - haut0).cross(haut1 - haut0).normalized()   # normale de la rampe
		if pente.y < 0.0:
			pente = -pente                                # tournée vers le haut
		_triangle(sommets, normales, couleurs, haut0, haut1, bas1, pente, CHARTE.BATI_RAMPE)
		_triangle(sommets, normales, couleurs, haut0, bas1, bas0, pente, CHARTE.BATI_RAMPE)
		_triangle(sommets, normales, couleurs, haut0, Vector3(h0.x, yb, h0.y), bas0, Vector3(-dir.x, 0.0, -dir.y), CHARTE.BATI_RAMPE)   # flancs
		_triangle(sommets, normales, couleurs, haut1, bas1, Vector3(h1.x, yb, h1.y), Vector3(dir.x, 0.0, dir.y), CHARTE.BATI_RAMPE)
	# Plancher du rez-de-chaussée et plafond du dernier étage : le contour intérieur triangulé (contour extérieur
	# si le décalage l'a emmêlé : alors ni étages ni cloisons).
	var forme: PackedVector2Array = calcul["forme"]
	_aplat(sommets, normales, couleurs, forme, origine, plancher, Vector3.UP, CHARTE.BATI_PLANCHER)
	for morceau: PackedVector2Array in RUINES.morceaux_toit(forme, ruine, true):   # (1.59.0) ruine : plafond percé comme le toit
		_aplat(sommets, normales, couleurs, morceau, origine, plafond, Vector3.DOWN, CHARTE.BATI_PLAFOND)
	# Plan (1.35.0) : étages, escalier et pièces inventés d'après la forme.
	var plan: Dictionary = calcul["plan"]                 # calculé dans un fil (_calculer)
	var niveaux: int = plan.get("niveaux", 1)
	var etage: float = plan.get("etage", plafond - plancher)
	var esc: Dictionary = plan.get("escalier", {})
	var par_niveau: Array = plan.get("cloisons", [])
	# Planchers des étages : percés au-dessus de la volée qui y monte, bord de la trémie, garde-corps.
	for k in range(1, niveaux):
		var y := plancher + k * etage
		var v := PLAN.volee(esc, k - 1)                   # la volée qui arrive à cet étage
		for morceau: PackedVector2Array in PLAN.dalle(dedans, v):
			_aplat(sommets, normales, couleurs, morceau, origine, y, Vector3.UP, CHARTE.BATI_PLANCHER)
			_aplat(sommets, normales, couleurs, morceau, origine, y - PLAN.EPAISSEUR_DALLE, Vector3.DOWN, CHARTE.BATI_PLAFOND)
		_tremie(sommets, normales, couleurs, v, origine, y)
	# Cloisons de chaque étage, du plancher au dessous du plancher suivant (au plafond pour le dernier).
	var nb_cloisons := 0
	for k in mini(niveaux, par_niveau.size()):
		var bas := plancher + k * etage
		var haut := plafond if k == niveaux - 1 else bas + etage - PLAN.EPAISSEUR_DALLE
		for c: Array in par_niveau[k]:
			var ca: Vector2 = c[0]
			var cb: Vector2 = c[1]
			_cloison(sommets, normales, couleurs, ca - origine, cb - origine, c[2] as PackedVector2Array, bas, haut, c_cloison)
			nb_cloisons += 1
	# (1.58.0) Mobilier fixe du plan (bancs, autel, pupitres, tables, tableau) : des pavés, avec collision.
	for d: Dictionary in plan.get("decor", []):
		_meuble_fixe(sommets, normales, couleurs, d, origine, plancher + int(d.get("k", 0)) * etage)
	# Collision : tout ce qui précède ; puis les volées (marches à l'œil seulement, pente pour la collision).
	var physique := sommets.duplicate()
	if not esc.is_empty():
		for k in range(niveaux - 1):
			_volee(sommets, normales, couleurs, physique, PLAN.volee(esc, k), origine, plancher + k * etage, etage)
	if not ruine.is_empty():                              # (1.60.0) tout l'intérieur d'une ruine : enduit écaillé, taches
		for k in couleurs.size():
			var col := couleurs[k]                        # (un élément de PackedColorArray se recopie)
			col.a = RUINES.A_MUR
			couleurs[k] = col
	if not ruine.is_empty():                              # (1.59.0) gravats sous les trous du toit, à l'œil seulement
		_gravats(sommets, normales, couleurs, ruine, forme, origine, plancher, int(b["graine"]), bords, esc, niveaux)
	calcul["sommets"] = sommets                           # rangés pour _construire (fil principal)
	calcul["normales"] = normales
	calcul["couleurs"] = couleurs
	calcul["physique"] = physique
	calcul["cloisons"] = nb_cloisons
	calcul["niveaux"] = niveaux
	calcul["origine"] = origine


# Construit l'intérieur d'un bâtiment : pose le maillage et la collision préparés dans un fil (_geometrie).
func _construire(cle: String, b: Dictionary, calcul: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var sommets: PackedVector3Array = calcul.get("sommets", PackedVector3Array())   # (1.48.3) faits dans le fil
	var normales: PackedVector3Array = calcul.get("normales", PackedVector3Array())
	var couleurs: PackedColorArray = calcul.get("couleurs", PackedColorArray())
	var physique: PackedVector3Array = calcul.get("physique", PackedVector3Array())   # faces de la collision
	var origine: Vector2 = calcul.get("origine", Vector2.ZERO)   # le maillage est posé là (nombres petits)
	var plan: Dictionary = calcul["plan"]
	var nb_cloisons: int = calcul.get("cloisons", 0)
	var niveaux: int = calcul.get("niveaux", 1)
	if sommets.is_empty():
		return
	var noeud := MeshInstance3D.new()
	noeud.position = Vector3(origine.x, 0.0, origine.y)
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	noeud.mesh = maillage
	noeud.material_override = batiments.matiere_interieur() if (b.get("ruine", {}) as Dictionary).is_empty() else batiments.matiere()   # (1.62.0) même shader que dehors : suie (1.61.0), textures de plancher et plafond ; ruine : aspect 1.60.0
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # le toit et les murs font déjà l'ombre
	add_child(noeud)
	# Collision (voir « physique » plus haut).
	var forme_physique := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(forme_physique, {"faces": physique, "backface_collision": true})
	var corps := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(corps, get_world_3d().space)
	PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), noeud.position))
	PhysicsServer3D.body_set_collision_layer(corps, 1)
	PhysicsServer3D.body_set_collision_mask(corps, 0)
	PhysicsServer3D.body_add_shape(corps, forme_physique)
	_poses[cle] = {"description": b, "cloisons": nb_cloisons, "niveaux": niveaux, "plan": plan, "noeud": noeud, "corps": corps, "forme": forme_physique, "triangles": sommets.size() / 3}
	duree = CHRONO.etape("Interieurs pose", t0)


# Un polygone horizontal (monde x, z) à la hauteur y, tourné vers n (plancher, plafond).
static func _aplat(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, poly: PackedVector2Array, origine: Vector2, y: float, n: Vector3, couleur: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	for k in range(0, tris.size(), 3):
		var p0 := poly[tris[k]] - origine
		var p1 := poly[tris[k + 1]] - origine
		var p2 := poly[tris[k + 2]] - origine
		_triangle(sommets, normales, couleurs, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), n, couleur)


# Trémie au-dessus de la volée v, dans le plancher posé à y : chant de la dalle sur les quatre côtés, garde-corps
# sur les deux longs côtés et au départ de la volée (on arrive par l'autre bout, laissé ouvert).
static func _tremie(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, v: Dictionary, origine: Vector2, y: float) -> void:
	var o: Vector2 = v["pied"] - origine                  # coins de la trémie
	var d: Vector2 = v["dir"]
	var c: Vector2 = v["cote"]
	var l: float = v["largeur"]
	var lg: float = v["longueur"]
	var p00 := o
	var p01 := o + c * l
	var p10 := o + d * lg
	var p11 := o + d * lg + c * l
	var bas := y - PLAN.EPAISSEUR_DALLE
	_mur(sommets, normales, couleurs, p00, p10, bas, y, Vector3(c.x, 0.0, c.y), CHARTE.BATI_PLAFOND)     # chants, tournés vers le vide
	_mur(sommets, normales, couleurs, p01, p11, bas, y, Vector3(-c.x, 0.0, -c.y), CHARTE.BATI_PLAFOND)
	_mur(sommets, normales, couleurs, p00, p01, bas, y, Vector3(d.x, 0.0, d.y), CHARTE.BATI_PLAFOND)
	_mur(sommets, normales, couleurs, p10, p11, bas, y, Vector3(-d.x, 0.0, -d.y), CHARTE.BATI_PLAFOND)
	var e := 0.025                                        # demi-épaisseur du garde-corps
	var haut := y + PLAN.GARDE_CORPS
	for cote: Array in [[p00, p10], [p01, p11], [p00, p01]]:
		var a: Vector2 = cote[0]
		var b: Vector2 = cote[1]
		var dir := (b - a).normalized()
		var n := Vector2(-dir.y, dir.x)
		_plein(sommets, normales, couleurs, a, dir, n, e, 0.0, a.distance_to(b), y, haut, CHARTE.BATI_GARDE_CORPS)
		var q0 := a + n * e                               # dessus de la lisse
		var q1 := b + n * e
		var q2 := b - n * e
		var q3 := a - n * e
		_triangle(sommets, normales, couleurs, Vector3(q0.x, haut, q0.y), Vector3(q1.x, haut, q1.y), Vector3(q2.x, haut, q2.y), Vector3.UP, CHARTE.BATI_GARDE_CORPS)
		_triangle(sommets, normales, couleurs, Vector3(q0.x, haut, q0.y), Vector3(q2.x, haut, q2.y), Vector3(q3.x, haut, q3.y), Vector3.UP, CHARTE.BATI_GARDE_CORPS)


# Une volée d'escalier v posée à y0, qui monte de h : marches pleines (dessus, contremarche, flancs, dos) à
# l'œil ; pour la collision (« physique »), une pente lisse du pied au palier, les flancs et le dos.
static func _volee(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, physique: PackedVector3Array, v: Dictionary, origine: Vector2, y0: float, h: float) -> void:
	var o: Vector2 = v["pied"] - origine
	var d: Vector2 = v["dir"]
	var c: Vector2 = v["cote"]
	var l: float = v["largeur"]
	var lg: float = v["longueur"]
	var n: int = v["marches"]
	var montee := h / n                                   # hauteur d'une marche
	var giron := lg / n                                   # profondeur d'une marche
	var bois := CHARTE.BATI_ESCALIER
	var d3 := Vector3(d.x, 0.0, d.y)
	var c3 := Vector3(c.x, 0.0, c.y)
	for i in n:
		var a0 := o + d * (i * giron)                     # avant de la marche, côté 0
		var a1 := a0 + c * l                              # avant, côté largeur
		var b0 := o + d * ((i + 1) * giron)               # arrière de la marche
		var b1 := b0 + c * l
		var dessus := y0 + (i + 1) * montee
		_triangle(sommets, normales, couleurs, Vector3(a0.x, dessus, a0.y), Vector3(b0.x, dessus, b0.y), Vector3(b1.x, dessus, b1.y), Vector3.UP, bois)   # dessus
		_triangle(sommets, normales, couleurs, Vector3(a0.x, dessus, a0.y), Vector3(b1.x, dessus, b1.y), Vector3(a1.x, dessus, a1.y), Vector3.UP, bois)
		_mur(sommets, normales, couleurs, a0, a1, y0 + i * montee, dessus, -d3, bois)   # contremarche
	# Flancs et dos : à l'œil et pour la collision (on ne passe pas dessous ni à travers).
	var flancs := PackedVector3Array()
	var normales_f := PackedVector3Array()
	var couleurs_f := PackedColorArray()
	for i in n:
		var a0 := o + d * (i * giron)
		var b0 := o + d * ((i + 1) * giron)
		var dessus := y0 + (i + 1) * montee
		_mur(flancs, normales_f, couleurs_f, a0, b0, y0, dessus, -c3, bois)
		_mur(flancs, normales_f, couleurs_f, a0 + c * l, b0 + c * l, y0, dessus, c3, bois)
	var fin := o + d * lg
	_mur(flancs, normales_f, couleurs_f, fin, fin + c * l, y0, y0 + h, d3, bois)
	sommets.append_array(flancs)
	normales.append_array(normales_f)
	couleurs.append_array(couleurs_f)
	physique.append_array(flancs)
	# Pente de la collision : du pied (au plancher) au haut de la dernière marche (au palier) : sous les nez
	# des marches, d'au plus une marche (rien ne dépasse, la capsule glisse dessus).
	var p0 := Vector3(o.x, y0, o.y)
	var p1 := Vector3(o.x + c.x * l, y0, o.y + c.y * l)
	var q0 := Vector3(fin.x, y0 + h, fin.y)
	var q1 := Vector3(fin.x + c.x * l, y0 + h, fin.y + c.y * l)
	var poubelle_n := PackedVector3Array()                # (normales et couleurs inutiles pour la collision)
	var poubelle_c := PackedColorArray()
	var pente := (q0 - p0).cross(p1 - p0).normalized()
	if pente.y < 0.0:
		pente = -pente
	_triangle(physique, poubelle_n, poubelle_c, p0, p1, q1, pente, bois)
	_triangle(physique, poubelle_n, poubelle_c, p0, q1, q0, pente, bois)


# Une cloison de a à b (x, z) : deux faces à ± épaisseur / 2, du plancher au plafond, avec ses passages
# (Vector2(début, fin) en mètres depuis a) : ouverture jusqu'à HAUTEUR_PASSAGE, linteau au-dessus, tableaux.
static func _cloison(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector2, b: Vector2, passages: PackedVector2Array, plancher: float, plafond: float, couleur: Color) -> void:
	var longueur := a.distance_to(b)
	if longueur < 0.05:
		return
	var dir := (b - a) / longueur                         # le long de la cloison
	var n := Vector2(-dir.y, dir.x)                       # perpendiculaire
	var e := PLAN.EPAISSEUR_CLOISON * 0.5
	var haut_passage := minf(plancher + PLAN.HAUTEUR_PASSAGE, plafond)
	var tries := Array(passages)                          # passages dans l'ordre le long de la cloison
	tries.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var debut := 0.0                                      # début du morceau plein en cours
	for p: Vector2 in tries:
		var p0 := clampf(p.x, 0.0, longueur)
		var p1 := clampf(p.y, 0.0, longueur)
		_plein(sommets, normales, couleurs, a, dir, n, e, debut, p0, plancher, plafond, couleur)        # plein avant le passage
		_plein(sommets, normales, couleurs, a, dir, n, e, p0, p1, haut_passage, plafond, couleur)       # linteau
		var q0 := a + dir * p0
		var q1 := a + dir * p1
		# Tableaux du passage (bouts du plein, dans l'épaisseur de la cloison).
		if p1 - p0 > 0.01 and p0 > 0.01:
			_mur(sommets, normales, couleurs, q0 - n * e, q0 + n * e, plancher, haut_passage, Vector3(dir.x, 0.0, dir.y), couleur)
		if p1 - p0 > 0.01 and p1 < longueur - 0.01:
			_mur(sommets, normales, couleurs, q1 - n * e, q1 + n * e, plancher, haut_passage, Vector3(-dir.x, 0.0, -dir.y), couleur)
		if plafond - haut_passage > 0.01 and p1 - p0 > 0.01:   # dessous du linteau
			var y := haut_passage
			_triangle(sommets, normales, couleurs, Vector3(q0.x - n.x * e, y, q0.y - n.y * e), Vector3(q1.x - n.x * e, y, q1.y - n.y * e), Vector3(q1.x + n.x * e, y, q1.y + n.y * e), Vector3.DOWN, couleur)
			_triangle(sommets, normales, couleurs, Vector3(q0.x - n.x * e, y, q0.y - n.y * e), Vector3(q1.x + n.x * e, y, q1.y + n.y * e), Vector3(q0.x + n.x * e, y, q0.y + n.y * e), Vector3.DOWN, couleur)
		debut = maxf(debut, p1)
	_plein(sommets, normales, couleurs, a, dir, n, e, debut, longueur, plancher, plafond, couleur)    # dernier plein


# Les deux faces d'un morceau de cloison, de d0 à d1 le long de dir depuis a, de y0 à y1.
static func _plein(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector2, dir: Vector2, n: Vector2, e: float, d0: float, d1: float, y0: float, y1: float, couleur: Color) -> void:
	if d1 - d0 < 0.01:
		return
	var p0 := a + dir * d0
	var p1 := a + dir * d1
	_mur(sommets, normales, couleurs, p0 + n * e, p1 + n * e, y0, y1, Vector3(n.x, 0.0, n.y), couleur)       # face d'un côté
	_mur(sommets, normales, couleurs, p0 - n * e, p1 - n * e, y0, y1, Vector3(-n.x, 0.0, -n.y), couleur)     # et de l'autre


# (1.59.0) Tas de gravats (pyramides basses) au rez-de-chaussée d'une ruine, sous les bandes de toit manquantes
# (bâtiment sans étage : sinon le plancher du dessus les retient), loin de la porte et de l'escalier.
static func _gravats(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, ruine: Dictionary, forme: PackedVector2Array,
		origine: Vector2, plancher: float, graine: int, bords: PackedVector2Array, esc: Dictionary, niveaux: int) -> void:
	if niveaux > 1:
		return
	var porte := (bords[0] + bords[1]) * 0.5 if bords.size() == 2 else Vector2.INF
	var k := 0
	for trou: PackedVector2Array in RUINES.morceaux_toit(forme, ruine, false):
		var boite := Rect2(trou[0], Vector2.ZERO)
		for q: Vector2 in trou:
			boite = boite.expand(q)
		for essai in 3:
			k += 1
			var p := boite.position + boite.size * Vector2(RUINES.hasard(graine, 960 + k), RUINES.hasard(graine, 980 + k))
			var rayon := lerpf(0.5, 1.0, RUINES.hasard(graine, 1000 + k))
			var haut := lerpf(0.25, 0.6, RUINES.hasard(graine, 1020 + k))
			if not Geometry2D.is_point_in_polygon(p, trou) or p.distance_to(porte) < 2.0:
				continue
			if not esc.is_empty() and p.distance_to(esc["pied"] as Vector2) < 4.0:
				continue
			var c := p - origine
			var nue := CHARTE.RUINE_GRAVATS               # (1.60.0) tas irrégulier de pierre nue, et des planches tombées
			nue.a = RUINES.A_PIERRE
			RUINES.tas(sommets, normales, couleurs, c, rayon, haut, plancher, graine + k * 53, nue)
			var bois := CHARTE.RUINE_BOIS
			bois.a = RUINES.A_BOIS
			var a := TAU * RUINES.hasard(graine, 1060 + k)
			var dp := Vector2(cos(a), sin(a))
			RUINES.pave(sommets, normales, couleurs, Vector3(c.x + dp.y * rayon, plancher, c.y - dp.x * rayon), dp,
				lerpf(1.2, 2.4, RUINES.hasard(graine, 1080 + k)), 0.2, 0.04, bois)   # planche


# (1.58.0) Un meuble fixe du plan (voir PLAN._decor) posé sur le plancher y. Banc : assise et dossier.
static func _meuble_fixe(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, d: Dictionary, origine: Vector2, y: float) -> void:
	var c: Vector2 = d["c"]
	var dir: Vector2 = d["dir"]
	var avant: Vector2 = d["avant"]
	var l: float = d["l"]
	var p: float = d["p"]
	var h: float = d["h"]
	var bas: float = d.get("b", 0.0)
	var genre: String = d["genre"]
	var n := Vector2(-dir.y, dir.x)                       # perpendiculaire (profondeur)
	if avant != Vector2.ZERO and n.dot(avant) < 0.0:
		n = -n                                            # n regarde vers l'avant du meuble
	var couleur := CHARTE.DECOR_BOIS
	if genre == "autel":
		couleur = CHARTE.DECOR_PIERRE
	elif genre == "tableau":
		couleur = CHARTE.DECOR_TABLEAU
	var centre := c - origine
	if genre == "banc":
		_pave(sommets, normales, couleurs, centre, dir, n, l, p, y, y + 0.45, couleur)   # assise
		_pave(sommets, normales, couleurs, centre - n * (p * 0.5 - 0.03), dir, n, l, 0.06, y + 0.45, y + h, couleur)   # dossier, derrière
		return
	_pave(sommets, normales, couleurs, centre, dir, n, l, p, y + bas, y + bas + h, couleur)


# (1.58.0) Pavé centré en c (sol), long de l selon dir, profond de p selon n, de y0 à y1 : quatre côtés et le dessus.
static func _pave(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, c: Vector2, dir: Vector2, n: Vector2, l: float, p: float, y0: float, y1: float, couleur: Color) -> void:
	var a0 := c - dir * l * 0.5 - n * p * 0.5             # quatre coins au sol
	var a1 := c + dir * l * 0.5 - n * p * 0.5
	var a2 := c + dir * l * 0.5 + n * p * 0.5
	var a3 := c - dir * l * 0.5 + n * p * 0.5
	_mur(sommets, normales, couleurs, a3, a2, y0, y1, Vector3(n.x, 0.0, n.y), couleur)        # devant
	_mur(sommets, normales, couleurs, a0, a1, y0, y1, Vector3(-n.x, 0.0, -n.y), couleur)      # derrière
	_mur(sommets, normales, couleurs, a1, a2, y0, y1, Vector3(dir.x, 0.0, dir.y), couleur)    # bouts
	_mur(sommets, normales, couleurs, a0, a3, y0, y1, Vector3(-dir.x, 0.0, -dir.y), couleur)
	_triangle(sommets, normales, couleurs, Vector3(a0.x, y1, a0.y), Vector3(a1.x, y1, a1.y), Vector3(a2.x, y1, a2.y), Vector3.UP, couleur)   # dessus
	_triangle(sommets, normales, couleurs, Vector3(a0.x, y1, a0.y), Vector3(a2.x, y1, a2.y), Vector3(a3.x, y1, a3.y), Vector3.UP, couleur)


# Un pan de mur de a à e (x, z), de y0 à y1, tourné vers n.
static func _mur(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector2, e: Vector2, y0: float, y1: float, n: Vector3, couleur: Color) -> void:
	if y1 - y0 < 0.001 or a.distance_squared_to(e) < 1e-6:
		return
	var a0 := Vector3(a.x, y0, a.y)
	var a1 := Vector3(a.x, y1, a.y)
	var e0 := Vector3(e.x, y0, e.y)
	var e1 := Vector3(e.x, y1, e.y)
	_triangle(sommets, normales, couleurs, a0, e0, e1, n, couleur)
	_triangle(sommets, normales, couleurs, a0, e1, a1, n, couleur)


# Un triangle tourné vers n (face avant dans le sens des aiguilles d'une montre vue de devant, comme Godot).
static func _triangle(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, n: Vector3, couleur: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var e := b                                        # mauvais sens : deux sommets échangés
		b = c
		c = e
	for q: Vector3 in [a, b, c]:
		sommets.append(q)
		normales.append(n)
		couleurs.append(couleur)


# Retire un intérieur (maillage et collision).
func _retirer(cle: String) -> void:
	var i: Dictionary = _poses[cle]
	(i["noeud"] as Node).queue_free()
	PhysicsServer3D.free_rid(i["corps"])
	PhysicsServer3D.free_rid(i["forme"])
	_poses.erase(cle)


func _exit_tree() -> void:
	for cle: String in _poses.keys():
		_retirer(cle)                                     # rien ne reste dans le moteur physique en quittant
	_attendre_calculs()


## (1.56.0) Intérieurs posés : [clé, description du bâtiment, plan] (lus par jeu/fouilles.gd pour y poser les meubles).
func poses() -> Array:
	var r: Array = []
	for cle: String in _poses:
		r.append([cle, _poses[cle]["description"], _poses[cle]["plan"]])
	return r


## Texte de la commande « interieurs ».
func detail() -> String:
	var triangles := 0
	var cloisons := 0
	var a_etage := 0                                      # bâtiments à plusieurs niveaux (avec escalier)
	for cle: String in _poses:
		triangles += int(_poses[cle]["triangles"])
		cloisons += int(_poses[cle]["cloisons"])
		if int(_poses[cle]["niveaux"]) > 1:
			a_etage += 1
	var usages := {}                                      # (1.38.0) pièces par usage
	for cle: String in _poses:
		var pl: Dictionary = _poses[cle]["plan"]
		for niveau: Array in pl.get("pieces", []):
			for pc: Array in niveau:
				var nom: String = PLAN.NOMS_USAGES.get(str(pc[1]), str(pc[1]))
				usages[nom] = int(usages.get(nom, 0)) + 1
	var liste := PackedStringArray()
	for nom: String in usages:
		liste.append("%s %d" % [nom, usages[nom]])
	return "Intérieurs %s : %d bâtiments à moins de %.0f m (%d à étages), %d cloisons, %d triangles, dernier maillage en %.1f ms (plan calculé à part).\nPièces : %s." % [
		"actifs" if active else "coupés", _poses.size(), distance(), a_etage, cloisons, triangles, duree, ", ".join(liste) if not liste.is_empty() else "aucune"]
