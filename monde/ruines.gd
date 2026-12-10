# Ruines (1.59.0) : logique pure, sans nœud. Certains bâtiments sont abîmés : des brèches dans les murs (le haut du
# mur s'est effondré, en escalier : étroit en bas, large en haut) et des bandes de toit manquantes (le ciel se voit
# depuis dedans, la pluie y entre). Qui est en ruine dépend de l'époque du bâtiment (TYPES.epoque : post-apo
# souvent, médiéval parfois, réel rarement) et du quartier (cases d'environ 450 m : quelques quartiers très
# abîmés, la plupart à peu près intacts). Toujours le même résultat pour un même bâtiment (graine).
# Réparation future (envie de Thierry, façon 7 Days to Die) : chaque partie manquante est repérable et numérotée :
# brèche « m<n> » (mur, rectangles du trou) et bande de toit « t<j> ». Pour réparer, il suffira de garder la liste
# des parties réparées (sauvegarde [monde]) et de les dessiner en bois ou en tôle au lieu du trou.
extends RefCounted

const TYPES := preload("res://monde/types_batiments.gd")  # époque d'un bâtiment

const QUARTIER_LON := 0.006                               # taille d'une case de quartier (degrés, ≈ 450 m)
const QUARTIER_LAT := 0.004
const QUARTIER_TRES := 0.12                               # part des quartiers très abîmés…
const QUARTIER_ABIME := 0.35                              # … et abîmés (cumulée)
const PARTS := {"postapo": 0.35, "medieval": 0.2, "reel": 0.03}   # part des ruines selon l'époque (quartier moyen)
const PART_CHATEAU := 0.45                                # château médiéval : souvent en ruine
const PART_MAX := 0.9
const BANDE := 3.0                                        # largeur des bandes de toit (m)
const BRECHE_MIN := 1.4                                   # largeur d'une brèche en haut (m)
const BRECHE_MAX := 3.5
const MUR_MIN := 3.0                                      # pas de brèche dans un mur plus court (m)
const ECART_PORTE := 1.0                                  # mur gardé de chaque côté de la porte d'entrée (m)
const BAS_MIN := 0.8                                      # le bas d'une brèche reste au moins à ça au-dessus du plancher (m)
const DESSUS := 30.0                                      # le haut des brèches passe au-dessus de tout (m)
## (1.60.0) Alpha des sommets lu par monde/batiment.gdshader : l'aspect de chaque face d'une ruine.
const A_TOIT := 0.8                                       # toit sali, moussu
const A_MUR := 0.6                                        # enduit écaillé sur des pierres, coulures, suie, lierre
const A_PIERRE := 0.4                                     # pierre nue (cassures, dessus des murs, gravats)
const A_BOIS := 0.2                                       # bois vieilli (poutres, planches)


## Hasard fixe de 0 à 1 (même formule que PLAN.hasard).
static func hasard(graine: int, k: int) -> float:
	var x := sin(float(graine) * 12.9898 + float(k) * 78.233) * 43758.5453
	return x - floorf(x)


## État du quartier au point (longitude, latitude) : 0 à 1, petit = abîmé.
static func quartier(lon: float, lat: float) -> float:
	var cx := floori(lon / QUARTIER_LON)
	var cz := floori(lat / QUARTIER_LAT)
	return hasard(cx * 7919 + cz * 104729, 17)


## Degré de ruine d'un bâtiment (0 = intact, sinon 0,3 à 1) d'après sa graine, son type et son centre.
static func degre(graine: int, type: int, lon: float, lat: float) -> float:
	var ep := TYPES.epoque(graine, type)
	var p: float = PARTS.get(ep, 0.0)
	if type == TYPES.CHATEAU and ep == "medieval":
		p = PART_CHATEAU
	var q := quartier(lon, lat)
	if q < QUARTIER_TRES:
		p *= 2.5                                          # quartier dévasté
	elif q < QUARTIER_ABIME:
		p *= 1.5
	else:
		p *= 0.5                                          # quartier épargné
	if hasard(graine, 913) >= minf(p, PART_MAX):
		return 0.0
	return lerpf(0.3, 1.0, hasard(graine, 914))


## Ruine d'un bâtiment de degré d > 0 (vide sinon). points = contour (repère quelconque), normales_murs vers
## l'extérieur, coupes = murs de coupure de tuile (1 : pas de brèche), mitoyens = places des voisins collés par
## mur, porte (numéro du mur, -1 sans) et bords (extrémités de la porte), plancher et toit (m), rect = rectangle
## serré autour du contour {c, u, l, w} (batiments.rectangle_serre). Rend {degre, breches, toit} :
## breches = [{id, mur, rects}] (rects : Rect2(début le long du mur depuis points[mur], bas, largeur, hauteur),
## du bas vers le haut) ; toit = {c, u, l, w, pas, nombre, manquantes (numéros des bandes)}.
static func ruine(points: PackedVector2Array, normales_murs: PackedVector2Array, coupes: PackedByteArray, mitoyens: Array,
		porte: int, bords: PackedVector2Array, plancher: float, toit: float, graine: int, d: float, rect: Dictionary) -> Dictionary:
	if d <= 0.0 or points.size() < 3:
		return {}
	var m := points.size()
	var r := {"degre": d, "breches": [], "toit": {}}
	# Murs candidats : longs, ni coupure de tuile, ni collés à un voisin.
	var murs: Array[int] = []
	var perimetre := 0.0
	for i in m:
		var l := points[i].distance_to(points[(i + 1) % m])
		perimetre += l
		if normales_murs[i] == Vector2.ZERO or l < MUR_MIN:
			continue
		if i < coupes.size() and coupes[i] == 1:
			continue
		if i < mitoyens.size() and not (mitoyens[i] as PackedFloat32Array).is_empty():
			continue
		murs.append(i)
	var voulues := clampi(roundi(d * perimetre / 14.0), 1, 6)
	var breches: Array = r["breches"]
	var k := 0
	for essai in voulues * 4:
		if breches.size() >= voulues or murs.is_empty():
			break
		var i := murs[mini(int(hasard(graine, 920 + essai * 5) * murs.size()), murs.size() - 1)]
		var longueur := points[i].distance_to(points[(i + 1) % m])
		var largeur := minf(lerpf(BRECHE_MIN, BRECHE_MAX, hasard(graine, 921 + essai * 5)), longueur - 1.0)
		if largeur < 1.0:
			continue
		var x := lerpf(largeur * 0.5 + 0.5, longueur - largeur * 0.5 - 0.5, hasard(graine, 922 + essai * 5))
		if i == porte and bords.size() == 2:
			var p0 := points[i].distance_to(bords[0])
			var p1 := points[i].distance_to(bords[1])
			if x + largeur * 0.5 > minf(p0, p1) - ECART_PORTE and x - largeur * 0.5 < maxf(p0, p1) + ECART_PORTE:
				continue                                  # la porte d'entrée reste encadrée de mur
		var gene := false
		for b: Dictionary in breches:
			if int(b["mur"]) == i:
				var autre: Rect2 = (b["rects"] as Array)[-1]
				if absf(autre.get_center().x - x) < (autre.size.x + largeur) * 0.5 + 0.6:
					gene = true                           # trop près d'une autre brèche du même mur
		if gene:
			continue
		var bas := plancher + lerpf(BAS_MIN, maxf(BAS_MIN, (toit - plancher) * 0.6), hasard(graine, 923 + essai * 5))
		if toit - bas < 0.8:
			continue                                      # mur trop bas pour une brèche
		breches.append({"id": "m%d" % k, "mur": i, "rects": _cassure(x, largeur, bas, toit, longueur, graine + essai * 31)})
		k += 1
	# Toit : bandes de BANDE m en travers du rectangle serré ; une part manque (toutes au-delà de 0,9).
	if not rect.is_empty():
		var l2: float = rect["l"]
		var nombre := maxi(1, ceili(2.0 * l2 / BANDE))
		var manquantes := PackedInt32Array()
		for j in nombre:
			if d >= 0.9 or hasard(graine, 950 + j) < d * 0.75:
				manquantes.append(j)
		if manquantes.is_empty() and d >= 0.3:
			manquantes.append(int(hasard(graine, 949) * nombre) % nombre)   # au moins un trou
		r["toit"] = {"c": rect["c"], "u": rect["u"], "l": l2, "w": rect["w"], "pas": 2.0 * l2 / nombre,
			"nombre": nombre, "manquantes": manquantes}
	return r


# (1.60.0) Cassure irrégulière en escalier : 3 ou 4 rectangles empilés du bas vers le haut, chacun plus large que
# celui du dessous d'un côté ET de l'autre (de quantités inégales), hauteurs inégales ; le dernier passe au-dessus du toit.
static func _cassure(x: float, largeur: float, bas: float, toit: float, longueur: float, g: int) -> Array:
	var n := 3 + int(hasard(g, 1) * 2.0)                  # nombre de marches
	var etroite := largeur * lerpf(0.35, 0.6, hasard(g, 2))
	var x0 := x - etroite * 0.5 + (hasard(g, 3) - 0.5) * etroite * 0.4   # bas décentré
	x0 = clampf(x0, 0.3, longueur - 0.3 - etroite)
	var x1 := x0 + etroite
	var reste := largeur - etroite                        # élargissement total à répartir
	var rects: Array = []
	var y := bas
	for j in n:
		var y_haut := toit + DESSUS if j == n - 1 else lerpf(bas, toit, (j + 1.0) / n + (hasard(g, 10 + j) - 0.5) * 0.5 / n)
		rects.append(Rect2(x0, y, x1 - x0, y_haut - y))
		var gauche := reste / maxf(1.0, n - 1.0) * lerpf(0.2, 1.8, hasard(g, 20 + j))
		var droite := reste / maxf(1.0, n - 1.0) * lerpf(0.2, 1.8, hasard(g, 30 + j))
		x0 = maxf(0.2, x0 - maxf(0.08, gauche))           # jamais plus étroit que la marche du dessous
		x1 = minf(longueur - 0.2, x1 + maxf(0.08, droite))
		y = y_haut
	return rects


## (1.60.0) Poutres brisées au bord des trous du toit : [début, fin] (Vector3, repère des points). Elles partent du
## bord de la partie gardée et s'avancent au-dessus du trou en penchant (cassées), une tous les 0,9 m environ.
static func poutres(points: PackedVector2Array, r: Dictionary, toit: float, graine: int) -> Array:
	var res: Array = []
	var t: Dictionary = r.get("toit", {}) if not r.is_empty() else {}
	if t.is_empty():
		return res
	var c: Vector2 = t["c"]
	var u: Vector2 = t["u"]
	var v := Vector2(-u.y, u.x)
	var l: float = t["l"]
	var w: float = t["w"]
	var pas: float = t["pas"]
	var nombre: int = t["nombre"]
	var manque := {}
	for j: int in (t["manquantes"] as PackedInt32Array):
		manque[j] = true
	for j in nombre:
		if not manque.has(j):
			continue
		for cote: int in [-1, 1]:                         # bord avant (j - 1 gardée) ou arrière (j + 1 gardée)
			var voisine := j + cote
			if voisine < 0 or voisine >= nombre or manque.has(voisine):
				continue
			var s := -l + (j if cote < 0 else j + 1) * pas   # limite entre la bande gardée et le trou
			var sens := -float(cote)                      # vers l'intérieur du trou
			var dv := -w + 0.45
			var k := 0
			while dv < w - 0.3:
				k += 1
				var g := graine + j * 97 + k * 13 + (cote + 1) * 5
				if hasard(g, 1) < 0.6:
					var depart := c + u * s + v * dv
					if Geometry2D.is_point_in_polygon(depart, points):
						var long := lerpf(0.4, minf(pas * 0.8, 2.2), hasard(g, 2))
						var bout := depart + u * sens * long + v * (hasard(g, 3) - 0.5) * 0.3
						var chute := long * lerpf(0.1, 0.7, hasard(g, 4))
						res.append([Vector3(depart.x, toit - 0.12, depart.y), Vector3(bout.x, toit - 0.12 - chute, bout.y)])
				dv += lerpf(0.7, 1.1, hasard(g, 5))
	return res


## (1.60.0) Gravats devant chaque brèche, dehors : [centre (repère des points), rayon, hauteur].
static func tas_dehors(points: PackedVector2Array, normales_murs: PackedVector2Array, r: Dictionary) -> Array:
	var res: Array = []
	if r.is_empty():
		return res
	var m := points.size()
	for b: Dictionary in r["breches"]:
		var i: int = b["mur"]
		var rects: Array = b["rects"]
		var haut: Rect2 = rects[-1]
		var a := points[i]
		var dir := (points[(i + 1) % m] - a).normalized()
		var x := (haut.position.x + haut.end.x) * 0.5
		var rayon := clampf(haut.size.x * 0.45, 0.6, 1.8)
		res.append([a + dir * x + normales_murs[i] * (rayon * 0.7), rayon, clampf(haut.size.x * 0.25, 0.3, 0.9)])
	return res


## (1.60.0) Tas de gravats irrégulier (6 côtés de rayons inégaux, sommet décalé) posé à la hauteur y, plus deux ou
## trois pierres autour. couleur : alpha 0,4 (pierre nue dans batiment.gdshader).
static func tas(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, c: Vector2, rayon: float, haut: float,
		y: float, g: int, couleur: Color) -> void:
	var cotes := 6
	var sommet := Vector3(c.x + (hasard(g, 1) - 0.5) * rayon * 0.5, y + haut, c.y + (hasard(g, 2) - 0.5) * rayon * 0.5)
	var tour: Array[Vector3] = []
	for k in cotes:
		var a := TAU * (k + hasard(g, 10 + k) * 0.6) / cotes
		var rk := rayon * lerpf(0.6, 1.15, hasard(g, 20 + k))
		tour.append(Vector3(c.x + cos(a) * rk, y - 0.05, c.y + sin(a) * rk))
	for k in cotes:
		var p0 := tour[k]
		var p1 := tour[(k + 1) % cotes]
		var milieu := (p0 + p1) * 0.5 + (sommet - (p0 + p1) * 0.5) * 0.45   # cassure de pente : tas bosselé
		milieu.y += (hasard(g, 30 + k) - 0.3) * haut * 0.4
		var teinte := couleur * lerpf(0.8, 1.1, hasard(g, 40 + k))
		teinte.a = couleur.a
		var dedans := Vector3(c.x, y - 0.3, c.y)          # sous le tas : normales vers dehors et le haut
		_tri(sommets, normales, couleurs, p0, p1, milieu, teinte, dedans)
		_tri(sommets, normales, couleurs, p0, milieu, sommet, teinte, dedans)
		_tri(sommets, normales, couleurs, p1, sommet, milieu, teinte, dedans)
	for k in 3:                                           # pierres éboulées autour
		var a := TAU * hasard(g, 50 + k)
		var d := rayon * lerpf(1.1, 1.6, hasard(g, 60 + k))
		var t := lerpf(0.12, 0.25, hasard(g, 70 + k))
		var q := Vector2(c.x + cos(a) * d, c.y + sin(a) * d)
		pave(sommets, normales, couleurs, Vector3(q.x, y, q.y), Vector2(cos(a * 2.0), sin(a * 2.0)), t * 1.6, t, t, couleur)


## (1.60.0) Pavé posé : centre du dessous « bas », long de l le long de dir, profond de p, haut de h (pierre, planche).
static func pave(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, bas: Vector3, dir: Vector2, l: float, p: float, h: float, couleur: Color) -> void:
	var d := Vector3(dir.x, 0.0, dir.y) * l * 0.5
	var n := Vector3(-dir.y, 0.0, dir.x) * p * 0.5
	var hy := Vector3(0.0, h, 0.0)
	var coins := [bas - d - n, bas + d - n, bas + d + n, bas - d + n]
	var dedans := bas + hy * 0.5                          # centre du pavé
	for k in 4:
		var a: Vector3 = coins[k]
		var e: Vector3 = coins[(k + 1) % 4]
		_tri(sommets, normales, couleurs, a, e, e + hy, couleur, dedans)
		_tri(sommets, normales, couleurs, a, e + hy, a + hy, couleur, dedans)
	_tri(sommets, normales, couleurs, (coins[0] as Vector3) + hy, (coins[1] as Vector3) + hy, (coins[2] as Vector3) + hy, couleur, dedans)
	_tri(sommets, normales, couleurs, (coins[0] as Vector3) + hy, (coins[2] as Vector3) + hy, (coins[3] as Vector3) + hy, couleur, dedans)


## (1.60.0) Poutre de section 0,14 × 0,18 m de a à b (penchée), quatre faces et le bout cassé.
static func poutre(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector3, b: Vector3, couleur: Color) -> void:
	var axe := (b - a).normalized()
	var cote := axe.cross(Vector3.UP).normalized() * 0.07
	var dessus := cote.cross(axe).normalized() * 0.09
	if dessus.y < 0.0:
		dessus = -dessus
	var coins_a := [a - cote - dessus, a + cote - dessus, a + cote + dessus, a - cote + dessus]
	var coins_b := [b - cote - dessus, b + cote - dessus, b + cote + dessus, b - cote + dessus]
	var dedans := (a + b) * 0.5                           # milieu de la poutre
	for k in 4:
		var p0: Vector3 = coins_a[k]
		var p1: Vector3 = coins_a[(k + 1) % 4]
		var q0: Vector3 = coins_b[k]
		var q1: Vector3 = coins_b[(k + 1) % 4]
		_tri(sommets, normales, couleurs, p0, p1, q1, couleur, dedans)
		_tri(sommets, normales, couleurs, p0, q1, q0, couleur, dedans)
	_tri(sommets, normales, couleurs, coins_b[0], coins_b[1], coins_b[2], couleur, dedans)   # bout cassé
	_tri(sommets, normales, couleurs, coins_b[0], coins_b[2], coins_b[3], couleur, dedans)


# Triangle avec sa normale calculée, tournée à l'opposé du point « dedans » (centre du tas, du pavé, de la poutre).
static func _tri(sommets: PackedVector3Array, normales: PackedVector3Array, couleurs: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, couleur: Color, dedans: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - dedans) < 0.0:
		n = -n                                            # vers l'extérieur
	if (b - a).cross(c - a).dot(n) > 0.0:
		var e := b
		b = c
		c = e
	for q: Vector3 in [a, b, c]:
		sommets.append(q)
		normales.append(n)
		couleurs.append(couleur)


## Même ruine décalée de « de » (repère du carreau → monde) : seul le centre du toit bouge.
static func decalee(r: Dictionary, de: Vector2) -> Dictionary:
	if r.is_empty():
		return r
	var copie := r.duplicate()
	var t: Dictionary = r["toit"]
	if not t.is_empty():
		var t2 := t.duplicate()
		t2["c"] = (t["c"] as Vector2) + de
		copie["toit"] = t2
	return copie


## Ouvertures (brèches) d'un mur, au format des fenêtres : Rect2(début le long du mur, bas, largeur, hauteur).
static func ouvertures(r: Dictionary, mur: int) -> Array:
	var res: Array = []
	if r.is_empty():
		return res
	for b: Dictionary in r["breches"]:
		if int(b["mur"]) == mur:
			res.append_array(b["rects"])
	return res


## Vrai si une fenêtre (Rect2 sur le mur « mur ») touche une brèche : elle est tombée avec le mur.
static func fenetre_tombee(r: Dictionary, mur: int, f: Rect2) -> bool:
	for o: Rect2 in ouvertures(r, mur):
		if o.grow(0.3).intersects(f):
			return true
	return false


## Morceaux d'un polygone sous le toit gardé (garder vrai) ou sous les trous du toit (faux). Sans ruine (toit
## vide) : le polygone entier ou rien. Chaque morceau est sans trou (polygone ∩ bande convexe).
static func morceaux_toit(poly: PackedVector2Array, r: Dictionary, garder: bool) -> Array:
	var t: Dictionary = r.get("toit", {}) if not r.is_empty() else {}
	if t.is_empty():
		return [poly] if garder else []
	var nombre: int = t["nombre"]
	var manque := {}
	for j: int in (t["manquantes"] as PackedInt32Array):
		manque[j] = true
	var res: Array = []
	var j := 0
	while j < nombre:                                     # suites de bandes de même état : un seul morceau
		var etat: bool = not manque.has(j)
		var fin := j
		while fin + 1 < nombre and (not manque.has(fin + 1)) == etat:
			fin += 1
		if etat == garder:
			res.append_array(_bande(poly, t, j, fin + 1))
		j = fin + 1
	return res


# Partie d'un polygone dans les bandes [j0, j1[ du toit (bornes étendues aux deux bouts du rectangle).
static func _bande(poly: PackedVector2Array, t: Dictionary, j0: int, j1: int) -> Array:
	var c: Vector2 = t["c"]
	var u: Vector2 = t["u"]
	var v := Vector2(-u.y, u.x)
	var l: float = t["l"]
	var w: float = float(t["w"]) + 50.0
	var pas: float = t["pas"]
	var nombre: int = t["nombre"]
	var s0 := -l + j0 * pas if j0 > 0 else -l - 50.0      # bandes du bout : jusqu'au-delà du contour
	var s1 := -l + j1 * pas if j1 < nombre else l + 50.0
	var quad := PackedVector2Array([c + u * s0 - v * w, c + u * s1 - v * w, c + u * s1 + v * w, c + u * s0 + v * w])
	var res: Array = []
	for morceau: PackedVector2Array in Geometry2D.intersect_polygons(poly, quad):
		if morceau.size() >= 3:                           # (polygone ∩ bande convexe : jamais de trou)
			res.append(morceau)
	return res


## Texte court (commande « ruines »).
static func texte(r: Dictionary) -> String:
	if r.is_empty():
		return "intact"
	var t: Dictionary = r["toit"]
	var trous := (t["manquantes"] as PackedInt32Array).size() if not t.is_empty() else 0
	return "ruine à %d %% : %d brèche(s), %d bande(s) de toit sur %d manquante(s)" % [roundi(float(r["degre"]) * 100.0),
		(r["breches"] as Array).size(), trous, int(t.get("nombre", 0))]
