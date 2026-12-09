# Plan des intérieurs inventés (1.33.0) : logique pure, sans nœud ni affichage, pour pouvoir l'essayer seule.
# Un bâtiment OSM n'a qu'un contour ; on en déduit une porte (sur le mur tourné vers la route la plus proche)
# et des murs intérieurs épais (le contour décalé vers l'intérieur). Les pièces, couloirs et étages
# viendront ici aussi (étapes 2 et 3), toujours d'après la forme seule : même bâtiment = même plan.
extends RefCounted

const LARGEUR_PORTE := 1.1                                # largeur de la porte (m) : la capsule du joueur (rayon 0,3) passe
const HAUTEUR_PORTE := 2.1                                # hauteur de la porte au-dessus du plancher (m)
const MARGE_PORTE := 0.3                                  # mur gardé de chaque côté de la porte (m)
const EPAISSEUR := 0.2                                    # épaisseur des murs extérieurs vue de l'intérieur (m)
const RAMPE_LONGUEUR := 1.8                              # rampe devant la porte (m) : longueur vers l'extérieur
const RAMPE_DESCENTE := 0.6                               # elle descend jusqu'à ça sous le plancher (m) : pente de 18°
const RAMPE_DEBORD := 0.2                                 # elle déborde de chaque côté de la porte (m)
const PORTEE_ROUTE := 40.0                                # route cherchée jusqu'à cette distance du mur (m)
const CELLULE := 64.0                                     # côté des cases où l'on range les routes (unités de tuile)


## Retire les points trop proches du précédent (et le dernier s'il refait le premier) : murs de longueur nulle.
static func nettoyer(points: PackedVector2Array, ecart: float) -> PackedVector2Array:
	var propre := PackedVector2Array()
	for p: Vector2 in points:
		if propre.is_empty() or propre[propre.size() - 1].distance_to(p) > ecart:
			propre.append(p)                              # assez loin du précédent : gardé
	while propre.size() > 2 and propre[0].distance_to(propre[propre.size() - 1]) <= ecart:
		propre.remove_at(propre.size() - 1)               # anneau refermé : le dernier point doublait le premier
	return propre


## Normale vers l'extérieur de chaque mur (mur i = du point i au point i + 1), vérifiée par un point juste
## devant le mur (le sens de parcours des contours varie). Mur trop court : Vector2.ZERO.
static func normales_dehors(points: PackedVector2Array) -> PackedVector2Array:
	var normales := PackedVector2Array()
	var m := points.size()
	for i in m:
		var a := points[i]
		var e := points[(i + 1) % m]
		if a.distance_squared_to(e) < 1e-8:
			normales.append(Vector2.ZERO)                 # mur nul : pas de normale
			continue
		var dir := (e - a).normalized()                   # sens du mur
		var n := Vector2(-dir.y, dir.x)                   # une des deux normales
		var petit := a.distance_to(e) * 0.01              # pas de côté pour le test (proportionnel au mur)
		if Geometry2D.is_point_in_polygon((a + e) * 0.5 + n * petit, points):
			n = -n                                        # elle entrait dans le bâtiment : l'autre
		normales.append(n)
	return normales


## Contour décalé de « e » vers l'intérieur : point i = croisement des deux murs voisins décalés (onglet).
## Un angle très aigu (onglet plus long que 4 e) est coupé à la distance e le long de la bissectrice.
static func decaler(points: PackedVector2Array, normales: PackedVector2Array, e: float) -> PackedVector2Array:
	var dedans := PackedVector2Array()
	var m := points.size()
	for i in m:
		var p := points[i]
		var n0 := normales[(i - 1 + m) % m]               # normale du mur qui arrive au point i
		var n1 := normales[i]                             # normale du mur qui part du point i
		if n0 == Vector2.ZERO:
			n0 = n1
		if n1 == Vector2.ZERO:
			n1 = n0
		var d0 := Vector2(n0.y, -n0.x)                    # sens du mur d'arrivée (perpendiculaire à sa normale)
		var d1 := Vector2(n1.y, -n1.x)                    # sens du mur de départ
		var a := p - n0 * e                               # un point du mur d'arrivée décalé vers l'intérieur
		var b := p - n1 * e                               # un point du mur de départ décalé
		var croise: Variant = Geometry2D.line_intersects_line(a, d0, b, d1)   # croisement des deux droites
		var q := b
		if croise != null:
			q = croise
		if q.distance_to(p) > 4.0 * e:                    # angle trop aigu : onglet coupé
			var bis := (n0 + n1)
			q = p - (bis.normalized() if bis.length() > 1e-6 else n1) * e
		dedans.append(q)
	return dedans


## Extrémités [d0, d1] d'une porte centrée sur le mur a → e (d0 côté a), ou vide si le mur est trop court.
static func ouverture(a: Vector2, e: Vector2, largeur: float) -> PackedVector2Array:
	var longueur := a.distance_to(e)
	if longueur < largeur + 2.0 * MARGE_PORTE:
		return PackedVector2Array()                       # pas la place d'une porte
	var dir := (e - a) / longueur                         # sens du mur
	var milieu := (a + e) * 0.5
	return PackedVector2Array([milieu - dir * largeur * 0.5, milieu + dir * largeur * 0.5])


## Range les segments des routes (unités de tuile) par cases de CELLULE : clé Vector2i → PackedVector2Array
## (deux points par segment). Les lignes viennent du décodage MVT (une liste de points par ligne).
static func ranger_routes(lignes: Array) -> Dictionary:
	var cases := {}
	for ligne: PackedVector2Array in lignes:
		for i in range(ligne.size() - 1):
			var a := ligne[i]
			var b := ligne[i + 1]
			var lo := Vector2i(floori(minf(a.x, b.x) / CELLULE), floori(minf(a.y, b.y) / CELLULE))
			var hi := Vector2i(floori(maxf(a.x, b.x) / CELLULE), floori(maxf(a.y, b.y) / CELLULE))
			for cy in range(lo.y, hi.y + 1):
				for cx in range(lo.x, hi.x + 1):
					var cle := Vector2i(cx, cy)
					var liste: PackedVector2Array = cases.get(cle, PackedVector2Array())
					liste.append(a)                       # segment rangé dans chaque case qu'il touche
					liste.append(b)
					cases[cle] = liste                    # (un PackedVector2Array lu est une copie : on le remet)
	return cases


## Mur où mettre la porte : celui dont le milieu est le plus près d'une route située devant lui (jusqu'à
## PORTEE_ROUTE m), parmi les murs assez longs et pas sur le bord de la tuile (« etendue », coupure : l'autre
## morceau est dans la tuile voisine) ; sans route, le plus long. -1 : aucun mur ne convient.
## « metres » = mètres par unité de tuile.
static func choisir_porte(points: PackedVector2Array, routes: Dictionary, etendue: float, metres: float) -> int:
	var normales := normales_dehors(points)
	var portee := PORTEE_ROUTE / metres                   # portée en unités de tuile
	var minimum := (LARGEUR_PORTE + 2.0 * MARGE_PORTE) / metres   # mur le plus court qui prend une porte
	var meilleur := -1
	var meilleure_d := INF
	var plus_long := -1
	var longueur_max := 0.0
	var m := points.size()
	for i in m:
		var a := points[i]
		var e := points[(i + 1) % m]
		var longueur := a.distance_to(e)
		if longueur < minimum or normales[i] == Vector2.ZERO:
			continue                                      # trop court pour une porte
		var milieu := (a + e) * 0.5
		if _sur_le_bord(a, e, etendue):
			continue                                      # mur de coupure de tuile : ce n'est pas une façade
		if longueur > longueur_max:
			longueur_max = longueur
			plus_long = i
		var d := _route_devant(milieu, normales[i], routes, portee)
		if d < meilleure_d:
			meilleure_d = d
			meilleur = i
	return meilleur if meilleur >= 0 else plus_long


# Vrai si le mur a → e longe un bord de la tuile (carré 0 … etendue).
static func _sur_le_bord(a: Vector2, e: Vector2, etendue: float) -> bool:
	for k in 2:
		for bord: float in [0.0, etendue]:
			if absf(a[k] - bord) < 0.5 and absf(e[k] - bord) < 0.5:
				return true
	return false


# Distance (unités de tuile) du point p à la route la plus proche devant le mur (côté de la normale n), INF sinon.
static func _route_devant(p: Vector2, n: Vector2, routes: Dictionary, portee: float) -> float:
	var lo := Vector2i(floori((p.x - portee) / CELLULE), floori((p.y - portee) / CELLULE))
	var hi := Vector2i(floori((p.x + portee) / CELLULE), floori((p.y + portee) / CELLULE))
	var meilleure := INF
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var cle := Vector2i(cx, cy)
			if not routes.has(cle):
				continue
			var segs: PackedVector2Array = routes[cle]
			for j in range(0, segs.size(), 2):
				var q := Geometry2D.get_closest_point_to_segment(p, segs[j], segs[j + 1])
				var d := p.distance_to(q)
				if d > portee or d >= meilleure:
					continue
				if (q - p).dot(n) <= 0.0:
					continue                              # route derrière le mur (de l'autre côté du bâtiment)
				meilleure = d
	return meilleure


# --- Pièces et couloirs (1.34.0, étape 2) ---------------------------------------------------------------
# L'emprise intérieure est vue dans le repère de la porte : u le long du mur de la porte, v vers l'intérieur,
# origine au milieu de la porte. Les coupes sont droites dans ce repère (les maisons suivent leurs murs).
# Bâtiment profond et large : un couloir part de la porte jusqu'au fond, les deux côtés sont découpés en
# pièces, chaque pièce qui le touche y a une porte. Sinon : découpe en deux, puis encore en deux… (BSP),
# un passage dans chaque cloison : toutes les pièces sont reliées. Même graine = même plan.

const LARGEUR_PASSAGE := 1.0                              # passage dans une cloison (m) : la capsule (0,6 m) passe
const HAUTEUR_PASSAGE := 2.05                             # hauteur des passages au-dessus du plancher (m)
const EPAISSEUR_CLOISON := 0.1                            # épaisseur des cloisons (m)
const DEMI_COULOIR := 0.6                                 # couloir de 1,2 m
const COULOIR_PROFONDEUR := 9.0                           # couloir si le bâtiment est au moins aussi profond (m)…
const COULOIR_LARGEUR := 8.0                              # …et aussi large (m)
const PIECE_AIRE := 18.0                                  # une pièce plus petite n'est plus coupée (m²)
const PIECE_COTE := 5.0                                   # ni une pièce dont les deux côtés sont plus courts (m)
const PIECE_MIN := 2.4                                    # une coupe laisse au moins ça de chaque côté (m)
const AIRE_SANS_CLOISON := 25.0                           # sous cette surface : une seule pièce (m²)
const AIRE_HALLE := 600.0                                 # au-dessus : grand hall sans cloisons (entrepôt, magasin)
const PROFONDEUR_MAX := 7                                 # coupes successives au plus (≈ 128 pièces)


## Hasard fixe : nombre de 0 à 1 d'après la graine du bâtiment et un numéro de tirage.
static func hasard(graine: int, k: int) -> float:
	var x := sin(float(graine) * 12.9898 + float(k) * 78.233) * 43758.5453
	return x - floorf(x)                                  # partie décimale


## Cloisons d'un bâtiment. « dedans » = contour intérieur (monde x, z), bords = extrémités de la porte sur le
## mur extérieur. Rend [a, b, passages] par cloison : a → b en mètres du monde, passages = Vector2(début, fin)
## en mètres depuis a. Vide = une seule pièce.
static func cloisons(dedans: PackedVector2Array, bords: PackedVector2Array, graine: int) -> Array:
	var resultat: Array = []
	if dedans.size() < 3 or bords.size() != 2:
		return resultat
	var aire := absf(_aire(dedans))
	if aire < AIRE_SANS_CLOISON or aire > AIRE_HALLE:
		return resultat                                   # petite pièce unique, ou grand hall
	var centre := (bords[0] + bords[1]) * 0.5             # repère de la porte
	var u := (bords[1] - bords[0]).normalized()
	var v := Vector2(-u.y, u.x)
	if Geometry2D.is_point_in_polygon(centre - v * 0.5, dedans) or not Geometry2D.is_point_in_polygon(centre + v * 0.5, dedans):
		v = -v                                            # v doit entrer dans le bâtiment
	var local := PackedVector2Array()
	for p: Vector2 in dedans:
		local.append(Vector2((p - centre).dot(u), (p - centre).dot(v)))
	var coupes: Array = []                                # [a, b, passages] dans le repère local
	var boite := _boite(local)
	var etat := {"graine": graine, "k": 0}
	if boite.size.y >= COULOIR_PROFONDEUR and boite.size.x >= COULOIR_LARGEUR:
		_avec_couloir(local, boite, coupes, etat)
	else:
		_couper(local, coupes, etat, 0, true)
	for c: Array in coupes:                               # retour au repère du monde
		var a: Vector2 = c[0]
		var b: Vector2 = c[1]
		resultat.append([centre + u * a.x + v * a.y, centre + u * b.x + v * b.y, c[2]])
	return resultat


# Couloir de la porte au fond (u entre ±DEMI_COULOIR), pièces de chaque côté, une porte par pièce sur le couloir.
static func _avec_couloir(local: PackedVector2Array, boite: Rect2, coupes: Array, etat: Dictionary) -> void:
	var bas := boite.position.y - 1.0
	var haut := boite.end.y + 1.0
	for cote: float in [-1.0, 1.0]:
		var x := cote * DEMI_COULOIR                      # ligne du mur du couloir
		var pieces := _moitie(local, x, cote > 0.0)       # ce qui est de ce côté
		var feuilles: Array = []
		for p: PackedVector2Array in pieces:
			_couper(p, coupes, etat, 0, false, feuilles)
		# Murs du couloir : la ligne x coupée par l'emprise, avec une porte vers chaque pièce qui la touche.
		for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(x, bas), Vector2(x, haut)]), local):
			var a := seg[0]
			var b := seg[seg.size() - 1]
			if a.y > b.y:
				var e := a                                # a en bas (côté porte), b au fond
				a = b
				b = e
			var passages := PackedVector2Array()
			for f: PackedVector2Array in feuilles:
				var contact := _contact(f, x)             # étendue (v) où la pièce touche le couloir
				var d0 := maxf(contact.x, a.y) - a.y
				var d1 := minf(contact.y, b.y) - a.y
				if d1 - d0 >= LARGEUR_PASSAGE + 0.4:
					var m := (d0 + d1) * 0.5
					passages.append(Vector2(m - LARGEUR_PASSAGE * 0.5, m + LARGEUR_PASSAGE * 0.5))
			coupes.append([a, b, passages])


# Étendue en v (min, max) des côtés d'une pièce posés sur la ligne u = x ; (INF, -INF) si elle ne la touche pas.
static func _contact(piece: PackedVector2Array, x: float) -> Vector2:
	var r := Vector2(INF, -INF)
	var n := piece.size()
	for i in n:
		var a := piece[i]
		var b := piece[(i + 1) % n]
		if absf(a.x - x) < 0.02 and absf(b.x - x) < 0.02:
			r.x = minf(r.x, minf(a.y, b.y))
			r.y = maxf(r.y, maxf(a.y, b.y))
	return r


# Coupe une pièce en deux (le long de son plus grand côté), un passage dans la cloison, puis recommence.
# « entree » : la pièce touche le mur de la porte (on ne coupe pas devant la porte). Les pièces finales vont dans « feuilles ».
static func _couper(piece: PackedVector2Array, coupes: Array, etat: Dictionary, profondeur: int, entree: bool, feuilles: Array = []) -> void:
	var boite := _boite(piece)
	var aire := absf(_aire(piece))
	if profondeur >= PROFONDEUR_MAX or aire < PIECE_AIRE or (boite.size.x < PIECE_COTE and boite.size.y < PIECE_COTE):
		feuilles.append(piece)
		return
	var sur_u := boite.size.x >= boite.size.y             # coupe perpendiculaire au plus grand côté
	var lo := (boite.position.x if sur_u else boite.position.y) + PIECE_MIN
	var hi := (boite.end.x if sur_u else boite.end.y) - PIECE_MIN
	if hi <= lo:
		feuilles.append(piece)                            # trop étroite pour deux pièces
		return
	var c := lerpf(lo, hi, lerpf(0.3, 0.7, _tirer(etat)))
	if sur_u and entree and absf(c) < LARGEUR_PORTE:      # la cloison tomberait dans la porte d'entrée
		c = LARGEUR_PORTE if c >= 0.0 else -LARGEUR_PORTE
		if c < lo or c > hi:
			c = -c
			if c < lo or c > hi:
				feuilles.append(piece)
				return
	var ligne := PackedVector2Array([Vector2(c, boite.position.y - 1.0), Vector2(c, boite.end.y + 1.0)]) if sur_u \
		else PackedVector2Array([Vector2(boite.position.x - 1.0, c), Vector2(boite.end.x + 1.0, c)])
	for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(ligne, piece):
		var a := seg[0]
		var b := seg[seg.size() - 1]
		var longueur := a.distance_to(b)
		var passages := PackedVector2Array()
		if longueur < LARGEUR_PASSAGE + 2.0 * 0.3:
			passages.append(Vector2(0.0, longueur))       # trop courte : laissée ouverte
		else:
			var m := lerpf(0.3 + LARGEUR_PASSAGE * 0.5, longueur - 0.3 - LARGEUR_PASSAGE * 0.5, _tirer(etat))
			passages.append(Vector2(m - LARGEUR_PASSAGE * 0.5, m + LARGEUR_PASSAGE * 0.5))
		coupes.append([a, b, passages])
	var bas_v := boite.position.y                         # le mur de la porte est en bas (v le plus petit)
	for cote: bool in [false, true]:
		var moities := _moitie(piece, c, cote) if sur_u else _moitie_v(piece, c, cote)
		for m: PackedVector2Array in moities:
			var touche_entree := entree and _boite(m).position.y <= bas_v + 0.01   # cette moitié touche-t-elle le mur de la porte ?
			_couper(m, coupes, etat, profondeur + 1, touche_entree, feuilles)


# Part d'un polygone du côté u > x (plus) ou u < x.
static func _moitie(p: PackedVector2Array, x: float, plus: bool) -> Array:
	var b := _boite(p).grow(1.0)
	var r := Rect2(x, b.position.y, b.end.x - x, b.size.y) if plus else Rect2(b.position.x, b.position.y, x - b.position.x, b.size.y)
	return _garder(Geometry2D.intersect_polygons(p, _rect(r)))


# Part d'un polygone du côté v > y (plus) ou v < y.
static func _moitie_v(p: PackedVector2Array, y: float, plus: bool) -> Array:
	var b := _boite(p).grow(1.0)
	var r := Rect2(b.position.x, y, b.size.x, b.end.y - y) if plus else Rect2(b.position.x, b.position.y, b.size.x, y - b.position.y)
	return _garder(Geometry2D.intersect_polygons(p, _rect(r)))


# Garde les morceaux qui ont une surface (pas de miettes de calcul).
static func _garder(morceaux: Array) -> Array:
	var r: Array = []
	for m: PackedVector2Array in morceaux:
		if m.size() >= 3 and absf(_aire(m)) > 0.5:
			r.append(m)
	return r


static func _rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func _boite(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for q: Vector2 in p:
		r = r.expand(q)
	return r


static func _aire(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


# Tirage suivant (0 à 1) du hasard fixe de ce bâtiment.
static func _tirer(etat: Dictionary) -> float:
	var k: int = etat["k"]
	etat["k"] = k + 1
	return hasard(int(etat["graine"]), k)
