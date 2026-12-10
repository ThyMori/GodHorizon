# Monuments (1.58.0) : ce qui fait reconnaître de loin une église, un château ou une mairie, pour se repérer.
# Logique pure, sans nœud : chaque fonction ajoute des triangles (sommets, normales, couleurs) au maillage du
# carreau de bâtiments (monde/batiments.gd), dans le repère du carreau. Tout vient de la forme OSM et de la graine :
# le même bâtiment a toujours les mêmes tours, de près comme de loin.
# - église : clocher carré au bout de la nef côté porte, baies sombres en haut, flèche d'ardoise ;
# - mairie : petit clocheton au milieu du toit ;
# - château : tours rondes aux angles (toits en poivrière), créneaux sur tout le haut des murs.
extends RefCounted

const CHARTE := preload("res://interface/charte.gd")      # couleurs (ardoise, baies)

const CLOCHER_COTE_MIN := 3.5                             # côté du clocher (m)
const CLOCHER_COTE_MAX := 7.0
const CLOCHER_HAUT_MIN := 9.0                             # le clocher dépasse le toit d'au moins ça (m)
const CLOCHER_HAUT_MAX := 24.0
const FLECHE := 1.8                                       # hauteur de la flèche : fois le côté du clocher
const CLOCHETON_COTE := 2.4                               # clocheton de mairie (m)
const CLOCHETON_HAUT := 4.0
const TOUR_RAYON_MIN := 1.8                               # tours d'angle des châteaux (m)
const TOUR_RAYON_MAX := 3.5
const TOUR_DEPASSE := 3.5                                 # elles montent au-dessus des murs de ça (m)
const TOUR_COTES := 12                                    # facettes d'une tour ronde
const TOURS_MAX := 4                                      # tours au plus par château
const POIVRIERE := 2.2                                    # hauteur du toit conique : fois le rayon
const PARAPET := 0.6                                      # parapet au-dessus du toit (m)
const MERLON := 0.7                                       # merlon : longueur et hauteur (m)
const CRENEAU := 0.5                                      # vide entre deux merlons (m)
const EPAISSEUR_PARAPET := 0.4                            # épaisseur du parapet (m)


## Clocher d'église : carré au bout du rectangle serré « r » (c, u, l, w : voir batiments.rectangle_serre) le plus
## proche de la porte (milieu « porte », ou Vector2.INF sans porte), de toit au-dessus du toit plat.
## haut_batiment = hauteur des murs (m). Rien si le carré ne tient pas dans le contour.
static func clocher(points: PackedVector2Array, r: Dictionary, porte: Vector2, toit: float, haut_batiment: float, graine_hasard: float,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_mur: Color) -> void:
	if r.is_empty():
		return
	var c: Vector2 = r["c"]
	var u: Vector2 = r["u"]
	var l: float = r["l"]
	var w: float = r["w"]
	var cote := clampf(w * 2.0 * 0.5, CLOCHER_COTE_MIN, CLOCHER_COTE_MAX)
	cote = minf(cote, w * 2.0 - 0.4)                      # jamais plus large que la nef
	if cote < 2.5 or l * 2.0 < cote * 2.0:
		return                                            # chapelle trop petite : pas de clocher
	var sens := 1.0
	if porte != Vector2.INF:
		sens = 1.0 if (porte - c).dot(u) >= 0.0 else -1.0   # bout côté porte (le chœur est à l'autre bout)
	elif graine_hasard < 0.5:
		sens = -1.0
	var centre := c + u * sens * (l - cote * 0.5 - 0.1)
	var v := Vector2(-u.y, u.x)
	for q: Vector2 in _carre(centre, u, v, cote * 0.5):
		if not Geometry2D.is_point_in_polygon(q, points):
			return                                        # déborde du contour (forme en L…) : pas de clocher
	var haut := clampf(haut_batiment * 0.9 + 4.0, CLOCHER_HAUT_MIN, CLOCHER_HAUT_MAX)
	tour_carree(centre, u, cote, toit - 0.1, toit + haut, cote * FLECHE, true, sommets, normales, couleurs, couleur_mur)


## Clocheton de mairie : petite tour carrée au milieu du rectangle serré, sur le toit.
static func clocheton(points: PackedVector2Array, r: Dictionary, toit: float,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_mur: Color) -> void:
	if r.is_empty() or float(r["w"]) * 2.0 < CLOCHETON_COTE + 2.0:
		return
	var c: Vector2 = r["c"]
	if not Geometry2D.is_point_in_polygon(c, points):
		return
	tour_carree(c, r["u"], CLOCHETON_COTE, toit - 0.1, toit + 4.5 + CLOCHETON_HAUT, CLOCHETON_COTE * 1.4, true, sommets, normales, couleurs, couleur_mur)


## Tour carrée de côté « cote », centrée en c, de y0 à y1, coiffée d'une pyramide de hauteur « fleche » ; baies
## sombres (abat-sons) sur chaque face en haut si « baies ».
static func tour_carree(c: Vector2, u: Vector2, cote: float, y0: float, y1: float, fleche: float, baies: bool,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_mur: Color) -> void:
	var v := Vector2(-u.y, u.x)
	var coins := _carre(c, u, v, cote * 0.5)
	for i in 4:
		var a := coins[i]
		var e := coins[(i + 1) % 4]
		var n2 := ((a + e) * 0.5 - c).normalized()        # vers l'extérieur
		var nm := Vector3(n2.x, 0.0, n2.y)
		_mur(sommets, normales, couleurs, a, e, y0, y1, nm, couleur_mur)
		if baies and y1 - y0 > 4.0:
			var d := (e - a).normalized()
			var mi := (a + e) * 0.5
			var lb := minf(cote * 0.4, 1.4) * 0.5          # demi-largeur de la baie
			_mur(sommets, normales, couleurs, mi - d * lb + n2 * 0.03, mi + d * lb + n2 * 0.03, y1 - 2.4, y1 - 0.7, nm, CHARTE.BATI_ABAT_SON)
	var sommet := Vector3(c.x, y1 + fleche, c.y)          # flèche (pyramide)
	for i in 4:
		var a := coins[i]
		var e := coins[(i + 1) % 4]
		var pa := Vector3(a.x, y1, a.y)
		var pe := Vector3(e.x, y1, e.y)
		var n := (pe - pa).cross(sommet - pa).normalized()
		if Vector3(((a + e) * 0.5 - c).x, 0.0, ((a + e) * 0.5 - c).y).dot(n) < 0.0:
			n = -n                                        # tournée vers l'extérieur
		_triangle(sommets, normales, couleurs, pa, pe, sommet, n, CHARTE.BATI_CLOCHER_TOIT)


## Logique pure : tours d'angle d'un château. Rend une liste de [centre, rayon] : aux angles saillants les plus
## proches des quatre coins du rectangle serré, assez loin de la porte (bords = extrémités, vide sans porte).
static func places_tours(points: PackedVector2Array, normales_murs: PackedVector2Array, r: Dictionary, bords: PackedVector2Array) -> Array:
	var res: Array = []
	var m := points.size()
	if r.is_empty() or m < 3:
		return res
	var c: Vector2 = r["c"]
	var u: Vector2 = r["u"]
	var l: float = r["l"]
	var w: float = r["w"]
	var v := Vector2(-u.y, u.x)
	var rayon := clampf(minf(l, w) * 0.3, TOUR_RAYON_MIN, TOUR_RAYON_MAX)
	var porte := (bords[0] + bords[1]) * 0.5 if bords.size() == 2 else Vector2.INF
	var pris := {}
	for coin: Vector2 in _carre(c, u, v, 1.0):            # directions des quatre coins (signes)
		var cible := c + u * l * signf((coin - c).dot(u)) + v * w * signf((coin - c).dot(v))
		var meilleur := -1
		var d_min := (l + w) * 0.35                       # un angle trop loin du coin ne compte pas
		for i in m:
			var n0 := normales_murs[(i - 1 + m) % m]
			var n1 := normales_murs[i]
			if n0 == Vector2.ZERO or n1 == Vector2.ZERO:
				continue
			var ouverture := n0.dot(n1)                   # 0 : angle droit ; 1 : mur droit ; -0,5 : angle de 60°
			if ouverture > 0.85 or ouverture < -0.5:
				continue                                  # angle presque plat (ou trop aigu) : pas de tour
			var avant := points[(i - 1 + m) % m]
			var apres := points[(i + 1) % m]
			if (points[i] - avant).dot(n1) < -0.01 or (apres - points[i]).dot(n0) > 0.01:
				continue                                  # angle rentrant
			if points[i].distance_to(avant) < 4.0 or points[i].distance_to(apres) < 4.0:
				continue                                  # murs trop courts
			var d := points[i].distance_to(cible)
			if d < d_min and not pris.has(i):
				d_min = d
				meilleur = i
		if meilleur < 0:
			continue
		var bis := (normales_murs[(meilleur - 1 + m) % m] + normales_murs[meilleur]).normalized()
		var centre := points[meilleur] + bis * rayon      # le cercle touche le bâtiment à l'angle seulement
		if porte != Vector2.INF and porte.distance_to(centre) < rayon + 2.0:
			continue                                      # gênerait l'entrée
		pris[meilleur] = true
		res.append([centre, rayon])
		if res.size() >= TOURS_MAX:
			break
	return res


## Tours d'angle rondes, du pied (enterré) jusqu'au-dessus des murs, toit conique en poivrière.
static func tours(places: Array, pied: float, toit: float,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_mur: Color) -> void:
	for t: Array in places:
		var c: Vector2 = t[0]
		var rayon: float = t[1]
		var haut := toit + TOUR_DEPASSE
		var sommet := Vector3(c.x, haut + rayon * POIVRIERE, c.y)
		var debord := rayon + 0.3                         # le toit déborde un peu
		for k in TOUR_COTES:
			var a0 := TAU * k / TOUR_COTES
			var a1 := TAU * (k + 1) / TOUR_COTES
			var p0 := c + Vector2(cos(a0), sin(a0)) * rayon
			var p1 := c + Vector2(cos(a1), sin(a1)) * rayon
			var nm := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
			_mur(sommets, normales, couleurs, p0, p1, pied, haut, nm, couleur_mur)
			var q0 := c + Vector2(cos(a0), sin(a0)) * debord
			var q1 := c + Vector2(cos(a1), sin(a1)) * debord
			var b0 := Vector3(q0.x, haut - 0.3, q0.y)
			var b1 := Vector3(q1.x, haut - 0.3, q1.y)
			var n := (nm * POIVRIERE + Vector3.UP).normalized()
			_triangle(sommets, normales, couleurs, b0, b1, sommet, n, CHARTE.BATI_CLOCHER_TOIT)
			_triangle(sommets, normales, couleurs, b0, b1, Vector3(c.x, haut - 0.3, c.y), Vector3.DOWN, CHARTE.BATI_CLOCHER_TOIT)   # dessous


## Créneaux : parapet et merlons sur le haut de chaque mur (sauf murs nuls et murs collés à un voisin).
## mitoyens = places des voisins collés par mur (voir PLAN.murs_mitoyens), vide si aucun.
static func creneaux(points: PackedVector2Array, normales_murs: PackedVector2Array, mitoyens: Array, toit: float,
		sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, couleur_mur: Color) -> void:
	var m := points.size()
	var y1 := toit + PARAPET
	for i in m:
		var n2 := normales_murs[i]
		if n2 == Vector2.ZERO or (i < mitoyens.size() and not (mitoyens[i] as PackedFloat32Array).is_empty()):
			continue
		var a := points[i]
		var e := points[(i + 1) % m]
		var longueur := a.distance_to(e)
		if longueur < 0.5:
			continue
		var d := (e - a) / longueur
		var ai := a - n2 * EPAISSEUR_PARAPET              # face intérieure
		var ei := e - n2 * EPAISSEUR_PARAPET
		var nm := Vector3(n2.x, 0.0, n2.y)
		_mur(sommets, normales, couleurs, a, e, toit, y1, nm, couleur_mur)        # parapet, dehors
		_mur(sommets, normales, couleurs, ai, ei, toit, y1, -nm, couleur_mur)     # dedans
		_quad(sommets, normales, couleurs, a, e, ei, ai, y1, Vector3.UP, couleur_mur)   # dessus
		var nombre := floori((longueur + CRENEAU) / (MERLON + CRENEAU))
		if nombre < 1:
			continue
		var reste := longueur - (nombre * MERLON + (nombre - 1) * CRENEAU)
		for k in nombre:
			var t0 := reste * 0.5 + k * (MERLON + CRENEAU)
			var p0 := a + d * t0
			var p1 := a + d * (t0 + MERLON)
			var i0 := p0 - n2 * EPAISSEUR_PARAPET
			var i1 := p1 - n2 * EPAISSEUR_PARAPET
			var y2 := y1 + MERLON
			_mur(sommets, normales, couleurs, p0, p1, y1, y2, nm, couleur_mur)
			_mur(sommets, normales, couleurs, i0, i1, y1, y2, -nm, couleur_mur)
			_mur(sommets, normales, couleurs, p0, i0, y1, y2, Vector3(-d.x, 0.0, -d.y), couleur_mur)
			_mur(sommets, normales, couleurs, p1, i1, y1, y2, Vector3(d.x, 0.0, d.y), couleur_mur)
			_quad(sommets, normales, couleurs, p0, p1, i1, i0, y2, Vector3.UP, couleur_mur)


# Quatre coins d'un carré de demi-côté h centré en c, d'axes u et v.
static func _carre(c: Vector2, u: Vector2, v: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c - u * h - v * h, c + u * h - v * h, c + u * h + v * h, c - u * h + v * h])


# Un pan vertical de a à e (x, z), de y0 à y1, tourné vers n (comme batiments._mur).
static func _mur(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector2, e: Vector2, y0: float, y1: float, n: Vector3, couleur: Color) -> void:
	if y1 - y0 < 0.001 or a.distance_squared_to(e) < 1e-6:
		return
	_triangle(sommets, normales, couleurs, Vector3(a.x, y0, a.y), Vector3(e.x, y0, e.y), Vector3(e.x, y1, e.y), n, couleur)
	_triangle(sommets, normales, couleurs, Vector3(a.x, y0, a.y), Vector3(e.x, y1, e.y), Vector3(a.x, y1, a.y), n, couleur)


# Un quadrilatère horizontal p0 p1 p2 p3 à la hauteur y, tourné vers n.
static func _quad(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, y: float, n: Vector3, couleur: Color) -> void:
	_triangle(sommets, normales, couleurs, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), n, couleur)
	_triangle(sommets, normales, couleurs, Vector3(p0.x, y, p0.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y), n, couleur)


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
