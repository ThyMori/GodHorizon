# Intérieurs des bâtiments (1.33.0 ; pièces et couloirs en 1.34.0 ; pas encore d'étages).
# Les bâtiments à porte (monde/batiments.gd) proches du joueur (PROFIL « interieurs ») reçoivent un intérieur :
# plancher au niveau du seuil, plafond sous le toit, murs intérieurs épais (contour décalé de PLAN.EPAISSEUR)
# avec l'embrasure de la porte (tableaux, linteau, seuil). Tout vient de la forme OSM : le même bâtiment a
# toujours le même intérieur, rien n'est sauvegardé. Un intérieur s'en va quand on s'éloigne.
# Collision : plancher, murs intérieurs et embrasure (les murs extérieurs bloquent déjà, voir batiments.gd).
extends Node3D

const PROFIL := preload("res://noyau/profil.gd")          # distance des intérieurs (selon le déplacement)
const PLAN := preload("res://monde/plan_interieur.gd")    # décalage des murs, porte (logique pure)
const CHARTE := preload("res://interface/charte.gd")      # couleurs du dedans
const FORET := preload("res://monde/foret.gd")            # hasard fixe (nuance de chaque bâtiment)

const PAR_IMAGE := 1                                      # intérieurs construits au plus par image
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
var _materiau: StandardMaterial3D                         # matière commune (couleur des sommets)
var _attente := 0.0                                       # temps depuis la dernière recherche (s)
var _version := -1                                        # version des bâtiments lors de la dernière recherche


func _ready() -> void:
	_materiau = StandardMaterial3D.new()
	_materiau.vertex_color_use_as_albedo = true           # couleur de chaque face dans ses sommets
	_materiau.vertex_color_is_srgb = true                 # (couleurs de la charte, en sRGB)
	_materiau.roughness = 0.9                             # plâtre, plancher : mat


func distance() -> float:
	return PROFIL.valeur("interieurs")


## Efface tout (téléportation : l'origine change).
func vider() -> void:
	for cle: String in _poses.keys():
		_retirer(cle)
	_version = -1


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
	var construits := 0
	for e: Array in batiments.avec_porte_pres(p, d):
		var cle: String = e[0]
		if _poses.has(cle) or construits >= PAR_IMAGE:
			continue
		_construire(cle, e[1])
		construits += 1
	if construits > 0:
		_attente = REVUE                                  # il en reste peut-être : on revient à l'image suivante


# Construit l'intérieur d'un bâtiment (maillage et collision).
func _construire(cle: String, b: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var points: PackedVector2Array = b["points"]
	var plancher: float = b["plancher"]
	var plafond: float = float(b["toit"]) - 0.25          # sous l'épaisseur du toit
	var porte: int = b["porte"]
	var bords: PackedVector2Array = b["bords"]
	var normales_dehors := PLAN.normales_dehors(points)
	var dedans := PLAN.decaler(points, normales_dehors, PLAN.EPAISSEUR)   # pied des murs intérieurs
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
	# Murs intérieurs : tournés vers le dedans ; celui de la porte a son ouverture.
	for i in m:
		if normales_dehors[i] == Vector2.ZERO:
			continue
		var a := dedans[i] - origine
		var e := dedans[(i + 1) % m] - origine
		var n := -normales_dehors[i]                      # vers l'intérieur
		var nm := Vector3(n.x, 0.0, n.y)
		if i == porte:
			var d0 := bords[0] + n * PLAN.EPAISSEUR - origine   # bords de la porte, côté intérieur
			var d1 := bords[1] + n * PLAN.EPAISSEUR - origine
			_mur(sommets, normales, couleurs, a, d0, plancher, plafond, nm, c_mur)
			_mur(sommets, normales, couleurs, d1, e, plancher, plafond, nm, c_mur)
			_mur(sommets, normales, couleurs, d0, d1, haut_porte, plafond, nm, c_mur)
		else:
			_mur(sommets, normales, couleurs, a, e, plancher, plafond, nm, c_mur)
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
	# Plancher et plafond : le contour intérieur triangulé (contour extérieur si le décalage l'a emmêlé).
	var forme := dedans
	var tris := Geometry2D.triangulate_polygon(forme)
	if tris.is_empty():
		forme = points
		tris = Geometry2D.triangulate_polygon(forme)
	# Cloisons (1.34.0) : pièces et couloir inventés d'après la forme, un passage dans chaque cloison.
	var liste_cloisons: Array = []
	if forme == dedans and porte >= 0 and bords.size() == 2:
		liste_cloisons = PLAN.cloisons(dedans, bords, int(b["graine"]))
	for c: Array in liste_cloisons:
		var ca: Vector2 = c[0]
		var cb: Vector2 = c[1]
		_cloison(sommets, normales, couleurs, ca - origine, cb - origine, c[2] as PackedVector2Array, plancher, plafond, c_cloison)
	for k in range(0, tris.size(), 3):
		var p0 := forme[tris[k]] - origine
		var p1 := forme[tris[k + 1]] - origine
		var p2 := forme[tris[k + 2]] - origine
		_triangle(sommets, normales, couleurs, Vector3(p0.x, plancher, p0.y), Vector3(p1.x, plancher, p1.y), Vector3(p2.x, plancher, p2.y), Vector3.UP, CHARTE.BATI_PLANCHER)
		_triangle(sommets, normales, couleurs, Vector3(p0.x, plafond, p0.y), Vector3(p1.x, plafond, p1.y), Vector3(p2.x, plafond, p2.y), Vector3.DOWN, CHARTE.BATI_PLAFOND)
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
	noeud.material_override = _materiau
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # le toit et les murs font déjà l'ombre
	add_child(noeud)
	# Collision : les mêmes triangles (plancher, murs, embrasure ; le plafond ne gêne pas).
	var forme_physique := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(forme_physique, {"faces": sommets, "backface_collision": true})
	var corps := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(corps, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(corps, get_world_3d().space)
	PhysicsServer3D.body_set_state(corps, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), noeud.position))
	PhysicsServer3D.body_set_collision_layer(corps, 1)
	PhysicsServer3D.body_set_collision_mask(corps, 0)
	PhysicsServer3D.body_add_shape(corps, forme_physique)
	_poses[cle] = {"description": b, "cloisons": liste_cloisons.size(), "noeud": noeud, "corps": corps, "forme": forme_physique, "triangles": sommets.size() / 3}
	duree = (Time.get_ticks_usec() - t0) / 1000.0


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


## Texte de la commande « interieurs ».
func detail() -> String:
	var triangles := 0
	var cloisons := 0
	for cle: String in _poses:
		triangles += int(_poses[cle]["triangles"])
		cloisons += int(_poses[cle]["cloisons"])
	return "Intérieurs %s : %d bâtiments à moins de %.0f m, %d cloisons, %d triangles, dernier construit en %.1f ms." % [
		"actifs" if active else "coupés", _poses.size(), distance(), cloisons, triangles, duree]
