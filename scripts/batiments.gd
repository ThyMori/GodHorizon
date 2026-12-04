# Fabrique les bâtiments d'un morceau de terrain à partir de leurs contours OpenStreetMap :
# des murs posés sur le sol réel, et un toit à deux pentes (maisons rectangulaires) ou plat
# (grands bâtiments, formes compliquées). Couleurs au hasard (toujours les mêmes pour un bâtiment) :
# murs blanchis, granit ou crépi beige ; ardoise au nord, tuiles rouges au sud.
# Tout le morceau tient dans un seul maillage (une seule demande de dessin à la carte graphique).
extends RefCounted

const PENTE_TOIT := 0.84             # pente des toits (tangente de 40°)
const FAITAGE_MAX := 6.0             # hauteur maximale d'un toit à deux pentes (m)

# Couleurs des murs (blanchi, granit, crépi beige, pierre grise) et des toits.
const MURS := [Color(0.84, 0.82, 0.77), Color(0.60, 0.58, 0.55), Color(0.76, 0.70, 0.60), Color(0.68, 0.65, 0.60)]
const ARDOISE := Color(0.20, 0.21, 0.24)
const TUILES := Color(0.60, 0.32, 0.22)
const TOIT_PLAT := Color(0.33, 0.33, 0.34)

var _sommets := PackedVector3Array()
var _normales := PackedVector3Array()
var _couleurs := PackedColorArray()
var _matiere: StandardMaterial3D = null


## Construit le maillage des bâtiments [[contour (x, z), hauteur, numéro OSM], …].
## hauteur_sol(x, z) donne l'altitude du terrain ; latitude choisit ardoise ou tuiles. null si rien.
func construire(liste: Array, hauteur_sol: Callable, latitude: float) -> ArrayMesh:
	_sommets = PackedVector3Array()
	_normales = PackedVector3Array()
	_couleurs = PackedColorArray()
	for b in liste:
		_batiment(b[0], b[1], b[2], hauteur_sol, latitude)
	if _sommets.is_empty():
		return null
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = _sommets
	tableaux[Mesh.ARRAY_NORMAL] = _normales
	tableaux[Mesh.ARRAY_COLOR] = _couleurs
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	maillage.surface_set_material(0, _materiau())
	return maillage


# Matière commune : la couleur vient des sommets, aspect mat.
func _materiau() -> StandardMaterial3D:
	if _matiere == null:
		_matiere = StandardMaterial3D.new()
		_matiere.vertex_color_use_as_albedo = true        # couleur rangée dans chaque sommet
		_matiere.vertex_color_is_srgb = true              # couleurs choisies « à l'œil »
		_matiere.roughness = 0.9                          # crépi, pierre et ardoise : mats
	return _matiere


# Un bâtiment : contour (x, z), hauteur totale (m), numéro OSM (pour des couleurs stables).
func _batiment(contour: PackedVector2Array, hauteur: float, numero: int, hauteur_sol: Callable, latitude: float) -> void:
	var pts := contour.duplicate()
	if pts.size() > 1 and pts[0] == pts[pts.size() - 1]:
		pts.remove_at(pts.size() - 1)                     # le dernier point répète le premier
	var n := pts.size()
	if n < 3:
		return
	var aire := 0.0                                        # aire signée (le signe donne le sens du contour)
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		aire += a.x * b.y - b.x * a.y
	if absf(aire) < 8.0:
		return                                             # moins de 4 m² : on ignore
	if aire < 0.0:
		pts.reverse()                                      # tous les contours dans le même sens
	var bas := INF                                         # sol le plus bas et le plus haut sous le bâtiment
	var haut := -INF
	for p in pts:
		var h: float = hauteur_sol.call(p.x, p.y)
		bas = minf(bas, h)
		haut = maxf(haut, h)
	if bas < 0.3:
		return                                             # les pieds dans la mer : contour douteux
	var hasard := RandomNumberGenerator.new()
	hasard.seed = numero                                   # mêmes couleurs à chaque passage
	var mur: Color = MURS[hasard.randi() % MURS.size()]
	mur = mur * hasard.randf_range(0.92, 1.05)             # nuance propre à chaque maison
	var toit: Color = TUILES if latitude < 46.0 else ARDOISE
	var base := bas - 0.5                                  # enfoncé un peu dans le sol (pentes)
	var deux_pentes := n == 4 and _rectangle(pts) and hauteur <= 14.0
	var faitage := 0.0
	var ordre := pts
	if deux_pentes:
		if (pts[1] - pts[0]).length() < (pts[2] - pts[1]).length():
			ordre = PackedVector2Array([pts[1], pts[2], pts[3], pts[0]])   # le long côté en premier
		var largeur := (ordre[2] - ordre[1]).length()
		if largeur > 16.0:
			deux_pentes = false                            # trop large : toit plat
		else:
			faitage = minf(0.5 * largeur * PENTE_TOIT, FAITAGE_MAX)
	var corniche := haut + maxf(2.6, hauteur - faitage)    # haut des murs
	# Murs : un rectangle par côté, normale vers l'extérieur.
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var d := (q - p).normalized()
		var dehors := Vector3(d.y, 0.0, -d.x)              # perpendiculaire vers l'extérieur
		var p0 := Vector3(p.x, base, p.y)
		var q0 := Vector3(q.x, base, q.y)
		var p1 := Vector3(p.x, corniche, p.y)
		var q1 := Vector3(q.x, corniche, q.y)
		var pied := mur * 0.8                              # bas des murs plus sombre (salissures, ombre)
		_triangle(q1, p1, p0, dehors, mur, mur, pied)
		_triangle(q1, p0, q0, dehors, mur, pied, pied)
	if deux_pentes:
		_toit_deux_pentes(ordre, corniche, faitage, toit, mur)
	else:
		_toit_plat(pts, corniche)


# Vrai si les 4 coins sont à peu près droits.
func _rectangle(pts: PackedVector2Array) -> bool:
	for i in 4:
		var a := (pts[(i + 1) % 4] - pts[i]).normalized()
		var b := (pts[(i + 2) % 4] - pts[(i + 1) % 4]).normalized()
		if absf(a.dot(b)) > 0.25:
			return false                                   # angle trop loin de 90°
	return true


# Toit à deux pentes : faîtage parallèle aux grands côtés (0-1 et 2-3), pignons sur les petits côtés.
func _toit_deux_pentes(p: PackedVector2Array, corniche: float, faitage: float, toit: Color, mur: Color) -> void:
	var c := []
	for v in p:
		c.append(Vector3(v.x, corniche, v.y))              # coins en haut des murs
	var m1 := (p[1] + p[2]) * 0.5                          # milieu d'un petit côté
	var m0 := (p[3] + p[0]) * 0.5                          # milieu de l'autre
	var r1 := Vector3(m1.x, corniche + faitage, m1.y)      # bouts du faîtage
	var r0 := Vector3(m0.x, corniche + faitage, m0.y)
	var clair := toit * 1.08                               # un pan un peu plus clair que l'autre
	_triangle(c[0], c[1], r1, Vector3.UP, toit, toit, toit)
	_triangle(c[0], r1, r0, Vector3.UP, toit, toit, toit)
	_triangle(c[2], c[3], r0, Vector3.UP, clair, clair, clair)
	_triangle(c[2], r0, r1, Vector3.UP, clair, clair, clair)
	var d1 := (p[2] - p[1]).normalized()                   # pignons : triangles de mur
	var d0 := (p[0] - p[3]).normalized()
	_triangle(c[1], c[2], r1, Vector3(d1.y, 0.0, -d1.x), mur, mur, mur)
	_triangle(c[3], c[0], r0, Vector3(d0.y, 0.0, -d0.x), mur, mur, mur)


# Toit plat (immeubles, hangars, formes compliquées) : le contour découpé en triangles.
func _toit_plat(pts: PackedVector2Array, corniche: float) -> void:
	var indices := Geometry2D.triangulate_polygon(pts)
	for i in range(0, indices.size(), 3):
		var a := pts[indices[i]]
		var b := pts[indices[i + 1]]
		var c := pts[indices[i + 2]]
		_triangle(Vector3(a.x, corniche, a.y), Vector3(b.x, corniche, b.y), Vector3(c.x, corniche, c.y),
			Vector3.UP, TOIT_PLAT, TOIT_PLAT, TOIT_PLAT)


# Ajoute un triangle tourné pour que sa face visible regarde vers « vers » (Godot dessine la face
# dont les sommets tournent dans le sens des aiguilles d'une montre vus de devant).
func _triangle(a: Vector3, b: Vector3, c: Vector3, vers: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var normale := -(b - a).cross(c - a)                   # normale de la face visible
	if normale.dot(vers) < 0.0:                            # à l'envers : on échange deux sommets
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		normale = -normale
	normale = normale.normalized()
	_sommets.append_array(PackedVector3Array([a, b, c]))
	_normales.append_array(PackedVector3Array([normale, normale, normale]))
	_couleurs.append_array(PackedColorArray([ca, cb, cc]))
