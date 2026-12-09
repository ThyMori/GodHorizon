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
