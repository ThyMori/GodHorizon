# Plan des intérieurs inventés (1.33.0) : logique pure, sans nœud ni affichage, pour pouvoir l'essayer seule.
# Un bâtiment OSM n'a qu'un contour ; on en déduit une porte (sur le mur tourné vers la route la plus proche),
# des murs intérieurs épais (le contour décalé vers l'intérieur), puis les étages, l'escalier et les pièces
# (1.34.0, refaits en 1.35.0), toujours d'après la forme seule : même bâtiment = même plan.
extends RefCounted

const TYPES := preload("res://monde/types_batiments.gd")  # (1.37.0) types de bâtiments et leurs gabarits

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
## « mitoyens » (1.36.1, facultatif) : voir murs_mitoyens ; un mur dont le milieu touche un voisin n'a pas de porte.
static func choisir_porte(points: PackedVector2Array, routes: Dictionary, etendue: float, metres: float, mitoyens: Array = []) -> int:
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
		if i < mitoyens.size() and _bloque_entre(mitoyens[i] as PackedFloat32Array, 0.35, 0.65):
			continue                                      # le milieu du mur touche un autre bâtiment
		if longueur > longueur_max:
			longueur_max = longueur
			plus_long = i
		var d := _route_devant(milieu, normales[i], routes, portee)
		if d < meilleure_d:
			meilleure_d = d
			meilleur = i
	return meilleur if meilleur >= 0 else plus_long


## Murs mitoyens (1.36.1) : pour chaque contour (unités de tuile, mêmes unités pour tous), pour chaque mur, les
## places (part de la longueur du mur, 0 au 1er point → 1) où un autre bâtiment touche le mur : le point à
## « ecart » devant le mur (dehors) est dans un autre contour. Relevé tous les « pas ». Logique pure.
static func murs_mitoyens(contours: Array, pas: float, ecart: float) -> Array:
	var cases := {}                                       # case → numéros des contours dont la boîte la touche
	var boites: Array[Rect2] = []
	for k in contours.size():
		var c: PackedVector2Array = contours[k]
		var b := Rect2(c[0], Vector2.ZERO)
		for q: Vector2 in c:
			b = b.expand(q)
		boites.append(b)
		for cy in range(floori(b.position.y / CELLULE), floori(b.end.y / CELLULE) + 1):
			for cx in range(floori(b.position.x / CELLULE), floori(b.end.x / CELLULE) + 1):
				var cle := Vector2i(cx, cy)
				if not cases.has(cle):
					cases[cle] = PackedInt32Array()
				var l: PackedInt32Array = cases[cle]
				l.append(k)
				cases[cle] = l                            # (copie : on la remet)
	var r: Array = []
	for k in contours.size():
		var c: PackedVector2Array = contours[k]
		var normales := normales_dehors(c)
		var murs: Array = []
		for i in c.size():
			var places := PackedFloat32Array()
			var a := c[i]
			var e := c[(i + 1) % c.size()]
			var longueur := a.distance_to(e)
			var proches := PackedInt32Array()             # voisins dont la boîte touche la bande devant le mur
			if normales[i] != Vector2.ZERO and longueur > 0.0:
				var bande := Rect2(a + normales[i] * ecart, Vector2.ZERO).expand(e + normales[i] * ecart)
				for cy in range(floori(bande.position.y / CELLULE), floori(bande.end.y / CELLULE) + 1):
					for cx in range(floori(bande.position.x / CELLULE), floori(bande.end.x / CELLULE) + 1):
						for v: int in cases.get(Vector2i(cx, cy), PackedInt32Array()) as PackedInt32Array:
							if v != k and not proches.has(v) and boites[v].grow(0.001).intersects(bande, true):
								proches.append(v)
			if not proches.is_empty():
				var n := maxi(1, ceili(longueur / pas))
				for j in n + 1:
					var t := float(j) / float(n)
					var q := a.lerp(e, t) + normales[i] * ecart   # juste devant le mur
					for v: int in proches:
						if boites[v].has_point(q) and Geometry2D.is_point_in_polygon(q, contours[v] as PackedVector2Array):
							places.append(t)              # un voisin est collé là
							break
			murs.append(places)
		r.append(murs)
	return r


# Vrai si une des places (parts de la longueur) est entre t0 et t1.
static func _bloque_entre(places: PackedFloat32Array, t0: float, t1: float) -> bool:
	for t: float in places:
		if t >= t0 and t <= t1:
			return true
	return false


## Murs de coupure de tuile d'un contour (unités de tuile) : 1 pour chaque mur qui longe un bord de la tuile.
static func murs_coupes(points: PackedVector2Array, etendue: float) -> PackedByteArray:
	var r := PackedByteArray()
	r.resize(points.size())
	for i in points.size():
		r[i] = 1 if _sur_le_bord(points[i], points[(i + 1) % points.size()], etendue) else 0
	return r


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


# --- Étages, escalier, pièces (1.34.0 ; refaits en 1.35.0) ------------------------------------------------
# L'emprise intérieure est vue dans le repère de la porte : u le long du mur de la porte, v vers l'intérieur,
# origine au milieu de la porte. Les coupes sont droites dans ce repère (les maisons suivent leurs murs).
# Nombre d'étages d'après la hauteur libre ; s'il y en a plusieurs, un escalier droit est posé d'abord (près
# de l'entrée, contre un mur) et aucune cloison ne le traverse, à aucun étage. Chaque étage est ensuite
# découpé en un nombre de pièces visé (surface ÷ surface d'une pièce : grandes au rez-de-chaussée, chambres
# à l'étage), en deux puis encore en deux, un passage dans chaque cloison : toutes les pièces sont reliées.
# Jonctions : une cloison ne s'appuie jamais dans un passage, et un passage garde un vrai morceau de mur
# de chaque côté. Grands bâtiments profonds : un couloir de la porte au fond, les pièces de chaque côté.

const LARGEUR_PASSAGE := 1.0                              # passage dans une cloison (m) : la capsule (0,6 m) passe
const HAUTEUR_PASSAGE := 2.05                             # hauteur des passages au-dessus du plancher (m)
const EPAISSEUR_CLOISON := 0.1                            # épaisseur des cloisons (m)
const DEMI_COULOIR := 0.6                                 # couloir de 1,2 m
const PIECE_MIN := 2.6                                    # une coupe laisse au moins ça de chaque côté (m)
const AIRE_SANS_CLOISON := 25.0                           # sous cette surface : une seule pièce (m²)
const AIRE_HALLE := 600.0                                 # au-dessus : grand hall sans cloisons (entrepôt, magasin)
const SURFACE_REZ := 32.0                                 # surface visée par pièce au rez-de-chaussée d'une maison à étage (m²)
const SURFACE_ETAGE := 18.0                               # à l'étage (chambres)
const SURFACE_PLAIN_PIED := 22.0                          # maison sans étage
const SURFACE_COULOIR := 24.0                             # pièces le long d'un couloir (immeubles)
const PIECES_MAX := 12                                    # pièces au plus par étage (ou par côté du couloir)
const BORD_PASSAGE := 0.45                                # mur gardé entre un passage et le bout de sa cloison (m)
const ECART_JONCTION := 0.35                              # une cloison ne s'appuie pas à moins de ça d'un passage (m)
const HAUTEUR_ETAGE := 2.7                                # un étage fait au moins ça, plancher à plancher (m)
const NIVEAUX_MAX := 6                                    # étages au plus (rez-de-chaussée compris)
const EPAISSEUR_DALLE := 0.2                              # épaisseur des planchers des étages (m)
const LARGEUR_ESCALIER := 1.0                             # largeur de l'escalier (m)
const MARCHE_HAUTEUR := 0.19                              # hauteur d'une marche au plus (m)
const MARCHE_GIRON := 0.25                                # profondeur d'une marche (m) : pente d'environ 37°
const PALIER := 1.0                                       # place libre au pied et en haut de l'escalier (m)
const GARDE_CORPS := 1.0                                  # hauteur du garde-corps autour de la trémie (m)
const PAS_RECHERCHE := 1.0                                # pas de la recherche de la place de l'escalier (m)
const PORTEE_ESCALIER := 12.0                            # escalier cherché à moins de ça de la porte (m) : grands bâtiments rapides
const DEGAGEMENT := 1.0                                   # aucune cloison à moins de ça de l'escalier et de ses paliers (m)


## Hasard fixe : nombre de 0 à 1 d'après la graine du bâtiment et un numéro de tirage.
static func hasard(graine: int, k: int) -> float:
	var x := sin(float(graine) * 12.9898 + float(k) * 78.233) * 43758.5453
	return x - floorf(x)                                  # partie décimale


## Nombre d'étages (rez-de-chaussée compris) d'après la hauteur libre sous le toit (m).
static func niveaux(hauteur: float) -> int:
	return clampi(floori(hauteur / HAUTEUR_ETAGE), 1, NIVEAUX_MAX)


## Plan d'un bâtiment. « dedans » = contour intérieur (monde x, z), bords = extrémités de la porte sur le mur
## extérieur, hauteur = du plancher au plafond du dernier étage (m). Rend un dictionnaire :
## niveaux (nombre d'étages), etage (hauteur d'un étage, plancher à plancher),
## escalier (vide, ou {pied, dir, cote, largeur, longueur, marches, voies} en monde : pied = coin du bas, dir = sens
## de la montée, cote = sens de la largeur ; voies = 2 au-delà de deux étages, voir « volee »), cloisons (une liste par étage de [a, b, passages] : a → b en mètres du
## monde, passages = Vector2(début, fin) en mètres depuis a).
## « vitres » (1.36.0) : fenêtres sur les murs intérieurs, [début, fin] en monde : aucune cloison n'y aboutit.
static func plan(dedans: PackedVector2Array, bords: PackedVector2Array, graine: int, hauteur: float, vitres: Array = [], type: int = TYPES.MAISON) -> Dictionary:
	var r := {"niveaux": 1, "etage": hauteur, "escalier": {}, "cloisons": [[]], "schema": S_RIEN}
	if dedans.size() < 3 or bords.size() != 2:
		return r
	var rep := _repere(dedans, bords)                    # repère de la porte
	var centre: Vector2 = rep[0]
	var u: Vector2 = rep[1]
	var v: Vector2 = rep[2]
	var local: PackedVector2Array = rep[3]
	var aire := absf(_aire(local))
	var fenetres_locales: Array = []                      # fenêtres dans le repère local, allongées de FENETRE_JONCTION
	for f: Array in vitres:
		var f0: Vector2 = f[0]
		var f1: Vector2 = f[1]
		var l0 := Vector2((f0 - centre).dot(u), (f0 - centre).dot(v))
		var l1 := Vector2((f1 - centre).dot(u), (f1 - centre).dot(v))
		var sens := (l1 - l0).normalized()
		fenetres_locales.append([l0 - sens * FENETRE_JONCTION, l1 + sens * FENETRE_JONCTION])
	var schema := _schema(local, type)                    # (1.37.0) découpage selon le gabarit du type
	r["schema"] = schema["genre"]
	var n := niveaux_type(type, hauteur)
	var esc := {}
	if n > 1:
		esc = _placer_escalier(local, hauteur / n, schema["evite"], 2 if n > 2 else 1)
		if esc.is_empty():
			n = 1                                         # pas de place pour un escalier : un seul niveau
	r["niveaux"] = n
	r["etage"] = hauteur / n
	if not esc.is_empty():                                # escalier dans le repère du monde
		var pied: Vector2 = esc["pied"]
		var d: Vector2 = esc["dir"]
		var c: Vector2 = esc["cote"]
		r["escalier"] = {"pied": centre + u * pied.x + v * pied.y, "dir": u * d.x + v * d.y, "cote": u * c.x + v * c.y,
			"largeur": LARGEUR_ESCALIER, "longueur": esc["longueur"], "marches": esc["marches"], "voies": esc["voies"]}
	var toutes: Array = []
	var pieces: Array = []                                # (1.38.0) par étage : [contour en monde, usage]
	var decor: Array = []                                 # (1.58.0) mobilier fixe de tous les étages (voir _decor)
	var genre: int = schema["genre"]
	r["reste"] = "nef" if type == TYPES.EGLISE else RESTES.get(genre, "piece")   # usage de ce qui n'est dans aucune pièce (couloir, halle)
	for k in n:
		var coupes: Array = []                            # [a, b, passages] dans le repère local
		var feuilles: Array = []                          # pièces de cet étage (repère local)
		var ctx_niveau := {"passages": [], "zone": esc.get("zone", Rect2()), "emprise": local}   # (1.58.0) repris par _decor
		if genre != S_RIEN:
			# Bâtiments collectifs (couloir, bande) : même tirage à chaque étage, les façades restent alignées.
			var g := graine if genre != S_PIECES or TYPES.gabarit(type) != TYPES.G_MAISON else graine + k * 7919
			var ctx := {"graine": g, "k": 0, "passages": [], "zone": esc.get("zone", Rect2()), "emprise": local,
				"fenetres": fenetres_locales}
			if k == 0:                                    # la porte d'entrée compte comme un passage
				ctx["passages"].append([Vector2(-LARGEUR_PORTE * 0.5, EPAISSEUR), Vector2(LARGEUR_PORTE * 0.5, EPAISSEUR)])
			ctx_niveau = ctx                              # (1.58.0) passages de cet étage, pour le mobilier
			match genre:
				S_PIECES:
					var surface: float = schema["surface"]
					if type == TYPES.CHATEAU and k == 0:
						surface *= 1.6                    # (1.58.0) château : grandes salles en bas
					if surface <= 0.0:                    # maison : grandes pièces en bas, chambres en haut
						surface = SURFACE_ETAGE if k > 0 else (SURFACE_PLAIN_PIED if n == 1 else SURFACE_REZ)
					_couper(local, _nombre(aire, surface), coupes, ctx, feuilles)
				S_COULOIR_V, S_COULOIR_H:
					_avec_couloir(local, schema, coupes, ctx, feuilles)
				S_BANDE:
					_avec_bande(local, schema, coupes, ctx, feuilles)
				S_EGLISE:
					_eglise(local, schema, coupes, ctx, feuilles)   # (1.58.0) nef et chœur
		elif TYPES.gabarit(type) != TYPES.G_HALLE:
			feuilles.append(local)                        # une seule pièce
		var monde: Array = []
		for c: Array in coupes:                           # retour au repère du monde
			var a: Vector2 = c[0]
			var b: Vector2 = c[1]
			monde.append([centre + u * a.x + v * a.y, centre + u * b.x + v * b.y, c[2]])
		toutes.append(monde)
		var usages := usages_pieces(feuilles, type, k, n)
		if genre != S_RIEN:                               # (1.58.0) mobilier fixe (bancs, pupitres, tables), en monde
			for d: Dictionary in _decor(local, feuilles, usages, schema, ctx_niveau, k):
				var c: Vector2 = d["c"]
				var dl: Vector2 = d["dir"]
				var av: Vector2 = d["avant"]
				d["c"] = centre + u * c.x + v * c.y
				d["dir"] = u * dl.x + v * dl.y
				d["avant"] = u * av.x + v * av.y
				d["k"] = k
				decor.append(d)
		var du_niveau: Array = []
		for i in feuilles.size():
			var f: PackedVector2Array = feuilles[i]
			var fm := PackedVector2Array()
			for q: Vector2 in f:
				fm.append(centre + u * q.x + v * q.y)     # contour de la pièce en monde
			du_niveau.append([fm, usages[i]])
		pieces.append(du_niveau)
	r["cloisons"] = toutes
	r["pieces"] = pieces
	r["decor"] = decor
	return r


## (1.37.0) Nombre d'étages selon le type : une halle (hangar, grande surface, lieu de culte) n'a qu'un grand
## volume, quelle que soit sa hauteur.
static func niveaux_type(type: int, hauteur: float) -> int:
	if TYPES.gabarit(type) == TYPES.G_HALLE:
		return 1
	return niveaux(hauteur)


# Repère de la porte : [origine (milieu de la porte), u (le long du mur), v (vers l'intérieur), contour en local].
static func _repere(dedans: PackedVector2Array, bords: PackedVector2Array) -> Array:
	var centre := (bords[0] + bords[1]) * 0.5
	var u := (bords[1] - bords[0]).normalized()
	var v := Vector2(-u.y, u.x)
	if Geometry2D.is_point_in_polygon(centre - v * 0.5, dedans) or not Geometry2D.is_point_in_polygon(centre + v * 0.5, dedans):
		v = -v                                            # v doit entrer dans le bâtiment
	var local := PackedVector2Array()
	for p: Vector2 in dedans:
		local.append(Vector2((p - centre).dot(u), (p - centre).dot(v)))
	return [centre, u, v, local]


# --- Gabarits par type (1.37.0) ------------------------------------------------------------------------------
# Le type deviné (types_batiments.gd) choisit une règle de découpage, appliquée à la forme réelle :
# - maison : pièces découpées en deux puis encore en deux (1.35.0) ;
# - couloir (immeuble, hôtel, bureaux, hôpital, école, château) : un couloir dans la longueur du bâtiment, des
#   pièces de largeur fixe (MODULES du type) de chaque côté, une porte par pièce sur le couloir. Porte sur un
#   pignon : couloir de la porte au fond. Porte sur le long côté : couloir au milieu, parallèle à la façade,
#   et un hall de la porte au couloir ;
# - halle (hangar, grande surface) : un grand volume, avec une bande de bureaux ou de réserves au fond, une
#   porte par pièce sur la halle. Lieu de culte : un seul volume.
# Si la forme ne s'y prête pas (trop étroite, couloir coupé en deux par un angle), repli sur les pièces.

enum { S_RIEN, S_PIECES, S_COULOIR_V, S_COULOIR_H, S_BANDE, S_EGLISE }   # découpages (1.58.0 : église)
const DEMI_HALL := 1.0                                    # hall d'entrée de 2 m (porte sur le long côté)
const COULOIR_MIN := 9.0                                  # un couloir laisse au moins deux pièces de 3,9 m (m)
const COULOIR_ALLONGE := 1.25                             # couloir parallèle à la façade si le bâtiment est au moins ça fois plus large que profond
const PIECES_COULOIR_MAX := 40                            # pièces au plus d'un côté du couloir
const BANDES := {TYPES.HANGAR: 4.0, TYPES.COMMERCE: 5.0}  # profondeur de la bande de bureaux / réserves au fond (m)
const HALLE_LIBRE := 8.0                                  # la halle garde au moins cette profondeur devant la bande (m)


# Découpage d'un étage selon le type : {genre, surface (pièces : 0 = selon l'étage), module (largeur des pièces),
# lignes (murs longs [axe, valeur, début, fin] : axe 0 = u constant, 1 = v constant), ouvertes (lignes sans mur
# dans la zone donnée), evite (rectangles interdits à l'escalier)}.
static func _schema(local: PackedVector2Array, type: int) -> Dictionary:
	var aire := absf(_aire(local))
	var boite := _boite(local)
	var s := {"genre": S_RIEN, "surface": 0.0, "module": 0.0, "lignes": [], "evite": [], "hall": Rect2()}
	if aire < AIRE_SANS_CLOISON:
		return s                                          # une seule pièce
	if type == TYPES.EGLISE:
		return _schema_eglise(local, boite, s)            # (1.58.0) nef et chœur
	if type == TYPES.CHATEAU:                             # (1.58.0) grandes salles découpées selon la forme
		s["genre"] = S_PIECES
		s["surface"] = SURFACE_CHATEAU
		return s
	var g := TYPES.gabarit(type)
	var bas := boite.position.y - 1.0                     # lignes qui traversent toute l'emprise
	var haut := boite.end.y + 1.0
	var gauche := boite.position.x - 1.0
	var droite := boite.end.x + 1.0
	if g == TYPES.G_HALLE:
		var prof: float = BANDES.get(type, 0.0)
		if prof > 0.0 and boite.size.y >= prof + HALLE_LIBRE and boite.size.x >= 8.0:
			var y := boite.end.y - prof                   # mur de la bande, parallèle à la façade d'entrée
			if _garder(Geometry2D.intersect_polygons(local, _rect(Rect2(gauche, bas, droite - gauche, y - bas)))).size() == 1:
				s["genre"] = S_BANDE
				s["module"] = TYPES.MODULES[type]
				s["lignes"] = [[1, y, gauche, droite]]
		return s
	if g == TYPES.G_COULOIR:
		s["module"] = TYPES.MODULES[type]
		s["genre"] = S_PIECES
		s["surface"] = SURFACE_COULOIR                    # repli : pièces moyennes
		if boite.size.x > boite.size.y * COULOIR_ALLONGE and boite.size.y >= COULOIR_MIN:
			var c := boite.position.y + boite.size.y * 0.5   # couloir au milieu de la profondeur
			var bande := Rect2(gauche, c - DEMI_COULOIR, droite - gauche, 2.0 * DEMI_COULOIR)
			var hall := Rect2(-DEMI_HALL, bas, 2.0 * DEMI_HALL, c - DEMI_COULOIR - bas)
			var morceaux_hall := _garder(Geometry2D.intersect_polygons(local, _rect(hall)))
			if _garder(Geometry2D.intersect_polygons(local, _rect(bande))).size() == 1 and morceaux_hall.size() == 1 \
					and _boite(morceaux_hall[0]).end.y >= c - DEMI_COULOIR - 0.05:
				s["genre"] = S_COULOIR_H
				s["lignes"] = [[1, c - DEMI_COULOIR, gauche, droite], [1, c + DEMI_COULOIR, gauche, droite],
					[0, -DEMI_HALL, bas, c - DEMI_COULOIR], [0, DEMI_HALL, bas, c - DEMI_COULOIR]]
				s["evite"] = [bande, hall]
				s["hall"] = hall
		elif boite.size.x >= COULOIR_MIN and boite.size.y >= 8.0:
			var bande := Rect2(-DEMI_COULOIR, bas, 2.0 * DEMI_COULOIR, haut - bas)
			if _garder(Geometry2D.intersect_polygons(local, _rect(bande))).size() == 1:
				s["genre"] = S_COULOIR_V
				s["lignes"] = [[0, -DEMI_COULOIR, bas, haut], [0, DEMI_COULOIR, bas, haut]]
				s["evite"] = [bande]
		return s
	if aire <= AIRE_HALLE:
		s["genre"] = S_PIECES                             # maison : surface selon l'étage
	return s


# Segment de ligne d'un schéma ([axe, valeur, début, fin]) en deux points locaux.
static func _segment(l: Array) -> PackedVector2Array:
	var val: float = l[1]
	var t0: float = l[2]
	var t1: float = l[3]
	if int(l[0]) == 0:
		return PackedVector2Array([Vector2(val, t0), Vector2(val, t1)])
	return PackedVector2Array([Vector2(t0, val), Vector2(t1, val)])


# Nombre de pièces visé pour une surface.
static func _nombre(aire: float, surface: float) -> int:
	return clampi(roundi(aire / surface), 1, PIECES_MAX)


# Place de l'escalier (repère local) : un rectangle droit (« voies » volées côte à côte), avec PALIER libre au
# pied et en haut, entièrement dans l'emprise, hors du passage de la porte d'entrée (et du couloir). Le plus
# près de l'entrée, contre un mur de préférence. Vide s'il n'y a pas la place.
static func _placer_escalier(local: PackedVector2Array, etage: float, evite: Array, voies: int) -> Dictionary:
	var marches := ceili(etage / MARCHE_HAUTEUR)          # marches pour monter d'un étage
	var longueur := marches * MARCHE_GIRON                # longueur de l'escalier (m)
	var large := LARGEUR_ESCALIER * voies                 # largeur de la cage
	var boite := _boite(local)
	var entree := Rect2(-LARGEUR_PORTE * 0.5 - 0.4, -1.0, LARGEUR_PORTE + 0.8, 2.7)   # devant la porte : libre
	# 1) Candidats (sans calcul coûteux) : chaque sens de montée, chaque place calée sur un mur de l'emprise ;
	#    note de départ = éloignement de l'entrée.
	var candidats: Array = []                             # [note, pied, dir, cote, zone]
	for dir: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		var cote := Vector2(-dir.y, dir.x)                # sens de la largeur
		var r1 := -dir * PALIER                           # coins opposés de la zone, depuis le pied
		var r2 := dir * (longueur + PALIER) + cote * large
		var decalage := Vector2(minf(r1.x, r2.x), minf(r1.y, r2.y))   # coin bas-gauche de la zone, depuis le pied
		var taille := (r2 - r1).abs()
		# Coins de zone essayés : en partant de chaque bord de l'emprise (2 cm dedans), pour pouvoir coller un mur.
		var xs := _places(boite.position.x, boite.end.x, taille.x)
		var ys := _places(boite.position.y, boite.end.y, taille.y)
		for zx: float in xs:
			if absf(zx - decalage.x) > PORTEE_ESCALIER:
				continue                                  # trop loin de la porte
			for zy: float in ys:
				var pied := Vector2(zx, zy) - decalage    # coin du bas de l'escalier
				var loin := pied.distance_to(Vector2(0.0, 1.0))
				if loin > PORTEE_ESCALIER:
					continue
				var zone := Rect2(Vector2(zx, zy), taille)
				if zone.intersects(entree):
					continue                              # gênerait l'entrée
				var gene := false
				for e: Rect2 in evite:                    # (1.37.0) couloir, hall : on doit pouvoir passer à côté
					if zone.intersects(e.grow(DEGAGEMENT)):
						gene = true
				if gene:
					continue                              # dans le couloir ou trop près
				candidats.append([loin * 0.3, pied, dir, cote, zone])
	candidats.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	# 2) Du plus près au plus loin : on s'arrête dès que plus aucun ne peut battre le meilleur (gros bâtiments).
	var meilleur := {}
	var meilleure_note := INF
	for cand: Array in candidats:
		var note: float = cand[0]
		if note >= meilleure_note:
			break                                         # les suivants sont encore plus loin
		var zone: Rect2 = cand[4]
		if not _dedans(zone, local):
			continue                                      # déborde de l'emprise
		var pied: Vector2 = cand[1]
		var dir: Vector2 = cand[2]
		var cote: Vector2 = cand[3]
		var haut := pied + dir * longueur
		var contre := not _dedans(_rect_de(pied - cote * 0.15, haut), local) \
			or not _dedans(_rect_de(pied + cote * large, haut + cote * (large + 0.15)), local)
		if not contre:
			note += 5.0                                   # au milieu d'une pièce : moins bien
		if note < meilleure_note:
			meilleure_note = note
			meilleur = {"pied": pied, "dir": dir, "cote": cote, "longueur": longueur, "marches": marches, "zone": zone, "voies": voies}
	return meilleur


# Positions du bas d'un segment de longueur « taille » dans [debut, fin], tous les PAS_RECHERCHE, comptées depuis
# chaque bout (2 cm dedans) : l'escalier peut toucher l'un ou l'autre mur.
static func _places(debut: float, fin: float, taille: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	var x := debut + 0.02
	while x + taille <= fin - 0.02:
		r.append(x)
		r.append(fin - 0.02 - taille - (x - debut - 0.02))   # la même, depuis l'autre bout
		x += PAS_RECHERCHE
	return r


# Rectangle droit qui contient deux points.
static func _rect_de(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, Vector2.ZERO).expand(b)


# Vrai si le rectangle est entièrement dans le polygone.
static func _dedans(r: Rect2, poly: PackedVector2Array) -> bool:
	var coins := _rect(r)
	for q: Vector2 in coins:
		if not Geometry2D.is_point_in_polygon(q, poly):
			return false                                  # (test rapide d'abord)
	return Geometry2D.clip_polygons(coins, poly).is_empty()   # rien ne dépasse (angle rentrant, mur en biais)


# Couloir (1.37.0 : selon le schéma, de la porte au fond ou parallèle à la façade avec un hall) : les parts de
# chaque côté sont coupées en pièces de la largeur du module, puis les murs du couloir reçoivent une porte vers
# chaque pièce qui les touche. Le hall est ouvert sur le couloir.
static func _avec_couloir(local: PackedVector2Array, schema: Dictionary, coupes: Array, ctx: Dictionary, feuilles: Array) -> void:
	var module: float = schema["module"]
	var parts: Array = []                                 # [morceau, axe le long du couloir]
	if int(schema["genre"]) == S_COULOIR_V:
		for cote: float in [-1.0, 1.0]:
			for p: PackedVector2Array in _moitie(local, cote * DEMI_COULOIR, cote > 0.0):
				parts.append([p, 1])
	else:
		var lignes: Array = schema["lignes"]
		var c0: float = lignes[0][1]                      # mur du couloir côté façade d'entrée
		var c1: float = lignes[1][1]                      # mur du couloir côté fond
		for p: PackedVector2Array in _moitie_v(local, c1, true):
			parts.append([p, 0])                          # pièces du fond
		for avant: PackedVector2Array in _moitie_v(local, c0, false):
			for cote: float in [-1.0, 1.0]:               # pièces de devant, de part et d'autre du hall
				for p: PackedVector2Array in _moitie(avant, cote * DEMI_HALL, cote > 0.0):
					parts.append([p, 0])
	for pa: Array in parts:
		var p: PackedVector2Array = pa[0]
		var long := _boite(p).size[int(pa[1])]            # longueur de cette part le long du couloir
		var nombre := clampi(roundi(long / module), 1, PIECES_COULOIR_MAX) if module > 0.0 else _nombre(absf(_aire(p)), SURFACE_COULOIR)
		_couper(p, nombre, coupes, ctx, feuilles)
	var hall: Rect2 = schema["hall"]
	var lignes_s: Array = schema["lignes"]
	for i in lignes_s.size():
		var l: Array = lignes_s[i]
		if int(l[0]) == 0 and hall.has_area():
			_mur_plein(local, l, coupes)                  # murs du hall : sans porte (les pièces ouvrent sur le couloir)
		else:                                             # le mur du couloir côté façade est ouvert sur le hall
			_mur_de_ligne(local, l, feuilles, coupes, ctx, hall if i == 0 and hall.has_area() else Rect2())


# Halle avec une bande de pièces au fond (hangar : bureaux ; grande surface : réserves) : la bande est coupée
# au module, une porte par pièce sur la halle.
static func _avec_bande(local: PackedVector2Array, schema: Dictionary, coupes: Array, ctx: Dictionary, feuilles: Array) -> void:
	var module: float = schema["module"]
	var l: Array = schema["lignes"][0]
	for p: PackedVector2Array in _moitie_v(local, float(l[1]), true):
		_couper(p, clampi(roundi(_boite(p).size.x / module), 1, PIECES_COULOIR_MAX), coupes, ctx, feuilles)
	_mur_de_ligne(local, l, feuilles, coupes, ctx, Rect2())


# --- Église, château, école, mairie (1.58.0) ------------------------------------------------------------------
# Église : une nef dans la longueur, un chœur au bout opposé à la porte, séparé par un mur percé d'un grand arc ;
# des rangées de bancs de part et d'autre d'une allée centrale, un autel dans le chœur. Château : grandes salles
# découpées selon la forme (grande salle et cuisine en bas, salles et chambres en haut). École : classes le long
# du couloir (pupitres en rangées face au tableau), cantine au rez-de-chaussée. Mairie : bureaux et salle du
# conseil. Le mobilier fixe (« decor ») a une collision : les rangées gardent toujours des allées.

const SURFACE_CHATEAU := 40.0                             # surface visée par salle d'un château (m²)
const NEF_LONG_MIN := 11.0                                # nef plus courte : un seul volume, sans chœur (chapelle)
const CHOEUR_PART := 0.25                                 # profondeur du chœur : part de la longueur de l'église
const CHOEUR_MIN := 3.5                                   # ... au moins (m)
const CHOEUR_MAX := 10.0                                  # ... au plus (m)
const ARC_LARGEUR := 4.0                                  # largeur de l'arc entre la nef et le chœur, au plus (m)
const BANC_PAS := 0.95                                    # écart entre deux rangées de bancs (m)
const BANC_PROFONDEUR := 0.45                             # profondeur d'un banc (m)
const BANC_HAUT := 0.9                                    # haut du dossier (m)
const ALLEE := 0.8                                        # demi-largeur de l'allée centrale (m)
const BAS_COTE := 0.9                                     # allée le long des murs (m)
const DECOR_PASSAGE := 1.0                                # aucun meuble fixe à moins de ça du milieu d'un passage (m)
const DECOR_PORTE := 2.5                                  # pas de rangée de bancs à moins de ça de la porte (m)


# (1.58.0) Schéma d'une église : nef dans la plus grande longueur, chœur au bout le plus loin de la porte. Une
# forme trop petite ou qui ne se coupe pas en deux morceaux simples reste un seul volume (S_RIEN : « nef »).
static func _schema_eglise(local: PackedVector2Array, boite: Rect2, s: Dictionary) -> Dictionary:
	var axe := 1 if boite.size.y >= boite.size.x else 0   # coordonnée le long de la nef (0 = u, 1 = v)
	var lo: float = boite.position[axe]
	var hi: float = boite.end[axe]
	var longueur := hi - lo
	if longueur < NEF_LONG_MIN or boite.size[1 - axe] < 5.0:
		return s                                          # chapelle : un seul volume
	var prof := clampf(longueur * CHOEUR_PART, CHOEUR_MIN, CHOEUR_MAX)
	var haut := absf(hi) >= absf(lo)                      # chœur au bout le plus loin de la porte (origine)
	var val := hi - prof if haut else lo + prof           # mur entre la nef et le chœur
	var autre_lo: float = boite.position[1 - axe] - 1.0
	var autre_hi: float = boite.end[1 - axe] + 1.0
	var ligne := [axe, val, autre_lo, autre_hi]           # [axe : 0 = u constant, 1 = v constant] comme les schémas
	var segs := Geometry2D.intersect_polyline_with_polygon(_segment(ligne), local)
	if segs.size() != 1 or (segs[0] as PackedVector2Array).size() < 2:
		return s                                          # la forme coupe le mur en plusieurs morceaux : un seul volume
	var seg: PackedVector2Array = segs[0]
	if seg[0].distance_to(seg[seg.size() - 1]) < 4.0:
		return s
	var avant := _cote(local, axe, val, not haut)
	var apres := _cote(local, axe, val, haut)
	if avant.size() != 1 or apres.size() != 1:
		return s
	s["genre"] = S_EGLISE
	s["lignes"] = [ligne]
	s["axe"] = axe
	s["choeur_haut"] = haut
	return s


# Part d'un polygone d'un côté d'une ligne u = val (axe 0) ou v = val (axe 1).
static func _cote(p: PackedVector2Array, axe: int, val: float, plus: bool) -> Array:
	return _moitie(p, val, plus) if axe == 0 else _moitie_v(p, val, plus)


# (1.58.0) Église : nef puis chœur (dans cet ordre : usages_pieces), mur percé d'un arc centré.
static func _eglise(local: PackedVector2Array, schema: Dictionary, coupes: Array, ctx: Dictionary, feuilles: Array) -> void:
	var l: Array = schema["lignes"][0]
	var axe: int = l[0]
	var val: float = l[1]
	var haut: bool = schema["choeur_haut"]
	feuilles.append(_cote(local, axe, val, not haut)[0])  # nef
	feuilles.append(_cote(local, axe, val, haut)[0])      # chœur
	var seg: PackedVector2Array = Geometry2D.intersect_polyline_with_polygon(_segment(l), local)[0]
	var a := seg[0]
	var b := seg[seg.size() - 1]
	var longueur := a.distance_to(b)
	var arc := minf(ARC_LARGEUR, longueur - 2.0 * BORD_PASSAGE)
	var milieu := longueur * 0.5
	coupes.append([a, b, PackedVector2Array([Vector2(milieu - arc * 0.5, milieu + arc * 0.5)])])
	var dir := (b - a) / longueur
	ctx["passages"].append([a + dir * (milieu - arc * 0.5), a + dir * (milieu + arc * 0.5)])


## (1.58.0) Mobilier fixe d'un étage (repère local) : liste de {genre, c (centre au sol), dir (le long du meuble),
## avant (vers où il regarde), l (longueur), p (profondeur), h (hauteur), b (bas au-dessus du plancher)}.
## Genres : banc, autel, pupitre, bureau_maitre, tableau, table.
static func _decor(local: PackedVector2Array, feuilles: Array, usages: PackedStringArray, schema: Dictionary, ctx: Dictionary, k: int) -> Array:
	var r: Array = []
	for i in feuilles.size():
		var f: PackedVector2Array = feuilles[i]
		var u: String = usages[i]
		if u == "nef" and int(schema.get("genre", S_RIEN)) == S_EGLISE:
			r.append_array(_bancs(f, schema, ctx))
		elif u == "choeur":
			r.append_array(_autel(f, schema, ctx))
		elif u in ["classe", "cantine", "grande_salle", "salle_conseil"]:
			r.append_array(_decor_salle(f, u, ctx))
	return r


# Vrai si un meuble fixe (rectangle local) tient dans la pièce, loin des passages et de l'escalier.
static func _libre(rect: Rect2, piece: PackedVector2Array, ctx: Dictionary) -> bool:
	if not _dedans(rect.grow(0.05), piece):
		return false
	for pa: Array in ctx.get("passages", []):
		var m := ((pa[0] as Vector2) + (pa[1] as Vector2)) * 0.5
		if rect.grow(DECOR_PASSAGE).has_point(m):
			return false                                  # devant un passage, une porte
	var z: Rect2 = ctx.get("zone", Rect2())
	if z.has_area() and rect.intersects(z.grow(0.6)):
		return false                                      # escalier et ses paliers
	return true


# Rectangle local d'un meuble centré en c, long de l le long de l'axe « le_long » (0 = u, 1 = v), profond de p.
static func _rect_meuble(c: Vector2, le_long: int, l: float, p: float) -> Rect2:
	if le_long == 0:
		return Rect2(c.x - l * 0.5, c.y - p * 0.5, l, p)
	return Rect2(c.x - p * 0.5, c.y - l * 0.5, p, l)


# Meuble (dictionnaire de _decor) si sa place est libre, sinon {}.
static func _meuble(genre: String, c: Vector2, le_long: int, avant: Vector2, l: float, p: float, h: float, piece: PackedVector2Array, ctx: Dictionary, b: float = 0.0) -> Dictionary:
	if genre != "tableau" and not _libre(_rect_meuble(c, le_long, l, p), piece, ctx):
		return {}
	var dir := Vector2(1.0, 0.0) if le_long == 0 else Vector2(0.0, 1.0)
	return {"genre": genre, "c": c, "dir": dir, "avant": avant, "l": l, "p": p, "h": h, "b": b}


# Rangées de bancs de la nef, de part et d'autre d'une allée centrale, tournés vers le chœur.
static func _bancs(nef: PackedVector2Array, schema: Dictionary, ctx: Dictionary) -> Array:
	var r: Array = []
	var axe: int = schema["axe"]                          # le long de la nef
	var travers := 1 - axe
	var val: float = schema["lignes"][0][1]               # mur du chœur
	var sens := 1.0 if bool(schema["choeur_haut"]) else -1.0   # vers le chœur
	var bt := _boite(nef)
	var milieu: float = bt.get_center()[travers]          # allée centrale
	var t: float = (bt.position[axe] if sens > 0.0 else bt.end[axe]) + sens * 1.2
	var fin := val - sens * 1.5                           # dernière rangée : 1,5 m avant le chœur
	var avant := Vector2(sens, 0.0) if axe == 0 else Vector2(0.0, sens)
	while (fin - t) * sens > 0.0:
		if absf(t) >= DECOR_PORTE:                        # la porte est à 0 le long de la nef : passage gardé
			var a := Vector2(t, bt.position.y - 1.0) if axe == 0 else Vector2(bt.position.x - 1.0, t)
			var e := Vector2(t, bt.end.y + 1.0) if axe == 0 else Vector2(bt.end.x + 1.0, t)
			var plus_long := 0.0
			var w0 := 0.0
			var w1 := 0.0
			for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, e]), nef):
				var x0: float = seg[0][travers]
				var x1: float = seg[seg.size() - 1][travers]
				if absf(x1 - x0) > plus_long:
					plus_long = absf(x1 - x0)
					w0 = minf(x0, x1)
					w1 = maxf(x0, x1)
			for bloc: Vector2 in [Vector2(w0 + BAS_COTE, milieu - ALLEE), Vector2(milieu + ALLEE, w1 - BAS_COTE)]:
				var l := bloc.y - bloc.x
				if l < 1.2:
					continue                              # trop court pour un banc
				var m := (bloc.x + bloc.y) * 0.5
				var c := Vector2(t, m) if axe == 0 else Vector2(m, t)
				var d := _meuble("banc", c, travers, avant, l, BANC_PROFONDEUR, BANC_HAUT, nef, ctx)
				if not d.is_empty():
					r.append(d)
		t += sens * BANC_PAS
	return r


# Autel au fond du chœur, tourné vers la nef.
static func _autel(choeur: PackedVector2Array, schema: Dictionary, ctx: Dictionary) -> Array:
	if not schema.has("axe"):
		return []
	var axe: int = schema["axe"]
	var travers := 1 - axe
	var sens := 1.0 if bool(schema["choeur_haut"]) else -1.0
	var bc := _boite(choeur)
	var fond: float = bc.end[axe] if sens > 0.0 else bc.position[axe]
	var t := fond - sens * 1.6
	var m: float = bc.get_center()[travers]
	var c := Vector2(t, m) if axe == 0 else Vector2(m, t)
	var avant := Vector2(-sens, 0.0) if axe == 0 else Vector2(0.0, -sens)
	var d := _meuble("autel", c, travers, avant, minf(2.0, bc.size[travers] - 2.0), 0.9, 1.0, choeur, ctx)
	return [] if d.is_empty() or float(d["l"]) < 1.0 else [d]


# Classe (tableau, bureau du maître, pupitres en rangées), cantine (tables en rangées), grande salle et salle du
# conseil (une grande table au milieu). La pièce doit être à peu près rectangulaire.
static func _decor_salle(piece: PackedVector2Array, usage: String, ctx: Dictionary) -> Array:
	var r: Array = []
	var bt := _boite(piece)
	var cote_min := 3.5 if usage == "grande_salle" or usage == "salle_conseil" else 4.0   # une table tient dans une salle étroite
	if bt.size.x < cote_min or bt.size.y < cote_min or absf(_aire(piece)) < bt.get_area() * 0.85:
		return r
	var emprise: PackedVector2Array = ctx.get("emprise", piece)
	if usage == "grande_salle" or usage == "salle_conseil":
		var sens_table := 0 if bt.size.x >= bt.size.y else 1   # la table suit la plus grande longueur
		var largeur_table := 1.0 if usage == "grande_salle" else 1.2
		var longueur_table := clampf(bt.size[sens_table] - 3.0, 2.0, 8.0)
		while longueur_table >= 2.0:                      # plus courte si la place manque
			var table := _meuble("table", bt.get_center(), sens_table, Vector2.ZERO, longueur_table, largeur_table, 0.78, piece, ctx)
			if not table.is_empty():
				r.append(table)
				break
			longueur_table -= 1.0
		return r
	# Mur du tableau (ou du fond pour la cantine) : un côté de la boîte sans passage, de préférence une cloison.
	var meilleur := -1
	var note_min := INF
	for cote in 4:
		var av := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][cote] as Vector2
		var axe_av := 0 if cote < 2 else 1
		var s0: float = bt.position[axe_av] if cote % 2 == 0 else bt.end[axe_av]
		var w0: float = bt.position[1 - axe_av]
		var w1: float = bt.end[1 - axe_av]
		var a := Vector2(s0, w0) if axe_av == 0 else Vector2(w0, s0)
		var e := Vector2(s0, w1) if axe_av == 0 else Vector2(w1, s0)
		var note := 0.0
		for pa: Array in ctx.get("passages", []):
			var m := ((pa[0] as Vector2) + (pa[1] as Vector2)) * 0.5
			if m.distance_to(Geometry2D.get_closest_point_to_segment(m, a, e)) < 0.8:
				note += 100.0                             # un passage dans ce mur
		if not Geometry2D.is_point_in_polygon((a + e) * 0.5 - av * 0.4, emprise):
			note += 1.0                                   # mur extérieur (fenêtres) : moins bien
		note += 0.01 * cote
		if note < note_min:
			note_min = note
			meilleur = cote
	if note_min >= 100.0:
		return r                                          # des passages partout : pas de rangées
	var av := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][meilleur] as Vector2
	var axe_av := 0 if meilleur < 2 else 1                # axe de la profondeur (depuis le mur du tableau)
	var le_long := 1 - axe_av                             # axe des rangées
	var s0: float = bt.position[axe_av] if meilleur % 2 == 0 else bt.end[axe_av]
	var w0: float = bt.position[le_long]
	var w1: float = bt.end[le_long]
	var profondeur: float = bt.size[axe_av]
	var sg := 1.0 if meilleur % 2 == 0 else -1.0
	var ici := func(d: float, w: float) -> Vector2: return Vector2(s0 + sg * d, w) if axe_av == 0 else Vector2(w, s0 + sg * d)
	var classe := usage == "classe"
	if classe:
		var lt := minf(3.5, (w1 - w0) - 2.0)
		if lt >= 1.5:                                     # tableau noir contre le mur, de 0,9 à 2,1 m
			r.append(_meuble("tableau", ici.call(0.03, (w0 + w1) * 0.5), le_long, av, lt, 0.04, 1.2, piece, ctx, 0.9))
		var bm := _meuble("bureau_maitre", ici.call(1.2, w0 + 1.4), le_long, -av, 1.4, 0.7, 0.75, piece, ctx)
		if not bm.is_empty():
			r.append(bm)
	var l := 1.2 if classe else 2.4                       # pupitre de deux, ou table de cantine
	var p := 0.5 if classe else 0.8
	var ecart := 0.9 if classe else 1.0                   # allées entre les meubles d'une rangée
	var pas := 1.3 if classe else 2.0                     # écart entre les rangées
	var marge := 0.8
	var place := (w1 - w0) - 2.0 * marge
	var nombre := floori((place + ecart) / (l + ecart))
	if nombre < 1:
		return r
	var debut := w0 + marge + (place - (nombre * l + (nombre - 1) * ecart)) * 0.5 + l * 0.5
	var d := 2.4 if classe else 1.5
	while d <= profondeur - 1.1:
		for j in nombre:
			var m := _meuble("pupitre" if classe else "table", ici.call(d, debut + j * (l + ecart)), le_long, -av, l, p, 0.75, piece, ctx)
			if not m.is_empty():
				r.append(m)
		d += pas
	return r


# Mur sans porte le long d'une ligne de schéma, coupé par l'emprise.
static func _mur_plein(local: PackedVector2Array, l: Array, coupes: Array) -> void:
	for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(_segment(l), local):
		coupes.append([seg[0], seg[seg.size() - 1], PackedVector2Array()])


# Mur le long d'une ligne de schéma (coupé par l'emprise), avec une porte vers chaque pièce (« feuilles ») qui
# le touche. Le long du hall (rectangle « ouvert »), le mur est laissé ouvert.
static func _mur_de_ligne(local: PackedVector2Array, l: Array, feuilles: Array, coupes: Array, ctx: Dictionary, ouvert: Rect2) -> void:
	var axe: int = l[0]
	var val: float = l[1]
	var t := 1 - axe                                      # coordonnée le long de la ligne
	var normale := Vector2(1.0, 0.0) if axe == 0 else Vector2(0.0, 1.0)   # traverse le mur
	for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(_segment(l), local):
		var a := seg[0]
		var b := seg[seg.size() - 1]
		if a[t] > b[t]:
			var e := a                                    # a au début de la ligne, b à la fin
			a = b
			b = e
		var dir := (b - a).normalized()
		var passages := PackedVector2Array()
		if ouvert.has_area():                             # le hall : grand passage, sans mur
			var o0 := clampf(ouvert.position[t] - a[t], 0.0, b[t] - a[t])
			var o1 := clampf(ouvert.end[t] - a[t], 0.0, b[t] - a[t])
			if o1 - o0 > 0.01:
				passages.append(Vector2(o0, o1))
		for f: PackedVector2Array in feuilles:
			var contact := _contact(f, axe, val)          # étendue où la pièce touche la ligne
			var d0 := maxf(contact.x, a[t]) - a[t] + BORD_PASSAGE
			var d1 := minf(contact.y, b[t]) - a[t] - BORD_PASSAGE
			if d1 - d0 >= LARGEUR_PASSAGE:
				var m := lerpf(d0 + LARGEUR_PASSAGE * 0.5, d1 - LARGEUR_PASSAGE * 0.5, _tirer(ctx))
				var q := d0 + LARGEUR_PASSAGE * 0.5
				while not _passage_libre(a + dir * m, normale, ctx) and q <= d1 - LARGEUR_PASSAGE * 0.5:
					m = q                                 # débouchait sur l'escalier : première place libre
					q += 0.25
				passages.append(Vector2(m - LARGEUR_PASSAGE * 0.5, m + LARGEUR_PASSAGE * 0.5))
		passages.sort()                                   # (dans l'ordre le long du mur)
		coupes.append([a, b, passages])


# Étendue (min, max) le long de la ligne des côtés d'une pièce posés sur la ligne (axe 0 : u = val, 1 : v = val) ;
# (INF, -INF) si elle ne la touche pas.
static func _contact(piece: PackedVector2Array, axe: int, val: float) -> Vector2:
	var r := Vector2(INF, -INF)
	var t := 1 - axe
	var n := piece.size()
	for i in n:
		var a := piece[i]
		var b := piece[(i + 1) % n]
		if absf(a[axe] - val) < 0.02 and absf(b[axe] - val) < 0.02:
			r.x = minf(r.x, minf(a[t], b[t]))
			r.y = maxf(r.y, maxf(a[t], b[t]))
	return r


# Coupe une pièce en « nombre » pièces : en deux (perpendiculairement à son plus grand côté, au prorata du
# nombre de pièces de chaque côté), un passage dans la cloison, puis chaque moitié recommence. La coupe est
# déplacée si elle tomberait dans un passage ou sur l'escalier. Les pièces finales vont dans « feuilles ».
static func _couper(piece: PackedVector2Array, nombre: int, coupes: Array, ctx: Dictionary, feuilles: Array) -> void:
	if nombre <= 1:
		feuilles.append(piece)
		return
	var boite := _boite(piece)
	var aire := absf(_aire(piece))
	var prefere_u := boite.size.x >= boite.size.y        # coupe perpendiculaire au plus grand côté d'abord
	for essai in 2:
		var sur_u := prefere_u if essai == 0 else not prefere_u
		var debut := boite.position.x if sur_u else boite.position.y
		var fin := boite.end.x if sur_u else boite.end.y
		var lo := debut + PIECE_MIN
		var hi := fin - PIECE_MIN
		if hi <= lo:
			continue                                      # trop étroite dans ce sens
		var n1 := nombre / 2                              # pièces d'un côté
		var part := float(n1) / float(nombre) + (_tirer(ctx) - 0.5) * 0.12   # un peu de hasard
		var c := _coupe_libre(piece, boite, sur_u, clampf(lerpf(debut, fin, part), lo, hi), lo, hi, ctx)
		if is_nan(c):
			continue                                      # aucune place sans mauvaise jonction
		var ligne := _ligne(boite, sur_u, c)
		for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(ligne, piece):
			var a := seg[0]
			var b := seg[seg.size() - 1]
			coupes.append([a, b, _passage(a, b, ctx)])
		for cote: bool in [false, true]:
			var moities := _moitie(piece, c, cote) if sur_u else _moitie_v(piece, c, cote)
			for m: PackedVector2Array in moities:
				var nm := maxi(1, roundi(float(nombre) * absf(_aire(m)) / aire))   # pièces de ce morceau
				_couper(m, nm, coupes, ctx, feuilles)
		return
	feuilles.append(piece)                                # impossible à couper : une seule pièce


# Ligne de coupe qui traverse toute la boîte (u = c si sur_u, sinon v = c).
static func _ligne(boite: Rect2, sur_u: bool, c: float) -> PackedVector2Array:
	if sur_u:
		return PackedVector2Array([Vector2(c, boite.position.y - 1.0), Vector2(c, boite.end.y + 1.0)])
	return PackedVector2Array([Vector2(boite.position.x - 1.0, c), Vector2(boite.end.x + 1.0, c)])


# Position de coupe proche de « voulu » (entre lo et hi) qui ne s'appuie pas dans un passage, ne traverse
# pas l'escalier, et dont chaque morceau de cloison peut recevoir un passage qui ne débouche pas sur
# l'escalier (sinon une pièce serait enfermée) ; NAN s'il n'y en a pas.
static func _coupe_libre(piece: PackedVector2Array, boite: Rect2, sur_u: bool, voulu: float, lo: float, hi: float, ctx: Dictionary) -> float:
	for i in 41:                                          # (1.36.0 : ±5 m, les fenêtres laissent moins de places)
		var c := voulu + (0.25 * ceilf(i * 0.5) * (1.0 if i % 2 == 1 else -1.0))   # voulu, +0,25, −0,25, +0,5…
		if c < lo or c > hi:
			continue
		if _coupe_genante(boite, sur_u, c, ctx):
			continue
		var possible := true
		for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(_ligne(boite, sur_u, c), piece):
			if not _passage_possible(seg[0], seg[seg.size() - 1], ctx):
				possible = false
			if _contre_fenetre(seg[0], ctx) or _contre_fenetre(seg[seg.size() - 1], ctx):
				possible = false                          # la cloison finirait devant une fenêtre
		if possible:
			return c
	return NAN


# Vrai si le point p (bout d'une cloison) touche une fenêtre (ou en est à moins de FENETRE_JONCTION le long du mur).
static func _contre_fenetre(p: Vector2, ctx: Dictionary) -> bool:
	for f: Array in ctx.get("fenetres", []):
		var a: Vector2 = f[0]
		var b: Vector2 = f[1]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 0.1:
			return true
	return false


# Vrai si la cloison a → b peut recevoir un passage qui ne débouche pas sur l'escalier (ou si elle est assez
# courte pour rester ouverte).
static func _passage_possible(a: Vector2, b: Vector2, ctx: Dictionary) -> bool:
	var longueur := a.distance_to(b)
	if longueur < LARGEUR_PASSAGE + 2.0 * BORD_PASSAGE:
		return true                                       # laissée ouverte
	var dir := (b - a) / longueur
	var d0 := BORD_PASSAGE + LARGEUR_PASSAGE * 0.5
	var d1 := longueur - d0
	var m := d0
	while m <= d1 + 0.001:                                # toutes les places, tous les 25 cm
		if _passage_libre(a + dir * m, Vector2(-dir.y, dir.x), ctx):
			return true
		m += 0.25
	return false


# Vrai si un passage centré sur p (cloison de normale n) ne débouche ni sur l'escalier et ses paliers, ni
# contre un mur extérieur (cloison qui frôle un angle rentrant) : on peut le franchir des deux côtés.
static func _passage_libre(p: Vector2, n: Vector2, ctx: Dictionary) -> bool:
	var zone: Rect2 = ctx["zone"]
	var emprise: PackedVector2Array = ctx["emprise"]
	var z := zone.grow(0.05)
	for k: float in [-0.5, 0.0, 0.5]:                     # le passage sur toute sa largeur, des deux côtés
		var q := p + Vector2(n.y, -n.x) * k
		for cote: float in [0.6, -0.6]:
			var r := q + n * cote
			if zone.has_area() and z.has_point(r):
				return false
			if not Geometry2D.is_point_in_polygon(r, emprise):
				return false
	return true


# Vrai si la ligne de coupe c (u = c si sur_u, sinon v = c) dans la boîte d'une pièce aboutirait dans un
# passage d'une cloison perpendiculaire (ou la porte d'entrée), ou traverserait l'escalier et ses paliers.
static func _coupe_genante(boite: Rect2, sur_u: bool, c: float, ctx: Dictionary) -> bool:
	var k := 0 if sur_u else 1                            # axe de la coupe
	var autre := 1 - k                                    # axe le long de la coupe
	for ps: Array in ctx["passages"]:
		var p: Vector2 = ps[0]
		var q: Vector2 = ps[1]
		if absf(p[autre] - q[autre]) > 0.01:
			continue                                      # passage parallèle à la coupe : pas de jonction
		if p[autre] < boite.position[autre] - 0.15 or p[autre] > boite.end[autre] + 0.15:
			continue                                      # pas sur le bord de cette pièce
		if c > minf(p[k], q[k]) - ECART_JONCTION and c < maxf(p[k], q[k]) + ECART_JONCTION:
			return true                                   # la cloison finirait dans le passage
	var zone: Rect2 = ctx["zone"]
	if zone.has_area() and boite.intersects(zone.grow(DEGAGEMENT)):
		if c > zone.position[k] - DEGAGEMENT and c < zone.end[k] + DEGAGEMENT:
			return true                                   # couperait l'escalier, ou laisserait un passage trop étroit
	return false


# Passage d'une cloison a → b (Vector2(début, fin) depuis a) : un vrai morceau de mur de chaque côté, pas
# devant l'escalier ; cloison trop courte : laissée ouverte. Le passage est noté (jonctions des coupes suivantes).
static func _passage(a: Vector2, b: Vector2, ctx: Dictionary) -> PackedVector2Array:
	var longueur := a.distance_to(b)
	var r := PackedVector2Array()
	if longueur < LARGEUR_PASSAGE + 2.0 * BORD_PASSAGE:
		r.append(Vector2(0.0, longueur))                  # trop courte : tout ouvert (pas de bout de mur isolé)
		ctx["passages"].append([a, b])
		return r
	var dir := (b - a) / longueur
	var n := Vector2(-dir.y, dir.x)
	var d0 := BORD_PASSAGE + LARGEUR_PASSAGE * 0.5        # centre du passage au plus près de a…
	var d1 := longueur - BORD_PASSAGE - LARGEUR_PASSAGE * 0.5   # …et de b
	var depart := _tirer(ctx)
	var m := lerpf(d0, d1, depart)
	var trouve := false
	for i in 8:
		var essai := lerpf(d0, d1, fposmod(depart + i * 0.618, 1.0))   # positions variées, toujours les mêmes
		if _passage_libre(a + dir * essai, n, ctx):
			m = essai
			trouve = true
			break
	var place := d0
	while not trouve and place <= d1 + 0.001:             # sinon la première place libre (il y en a une : _coupe_libre)
		if _passage_libre(a + dir * place, n, ctx):
			m = place
			trouve = true
		place += 0.25
	r.append(Vector2(m - LARGEUR_PASSAGE * 0.5, m + LARGEUR_PASSAGE * 0.5))
	ctx["passages"].append([a + dir * (m - LARGEUR_PASSAGE * 0.5), a + dir * (m + LARGEUR_PASSAGE * 0.5)])
	return r


## Volée k de l'escalier (de l'étage k à l'étage k + 1), même forme que l'escalier. Une seule voie : toutes
## au même endroit (deux étages : une seule volée). Deux voies : volées paires dans la première, qui montent,
## volées impaires dans la seconde, en sens inverse (on fait demi-tour sur le palier) : la volée du dessus
## n'est jamais au-dessus de la tête.
static func volee(esc: Dictionary, k: int) -> Dictionary:
	if int(esc["voies"]) < 2 or k % 2 == 0:
		return esc
	var o: Vector2 = esc["pied"]
	var d: Vector2 = esc["dir"]
	var c: Vector2 = esc["cote"]
	var l: float = esc["largeur"]
	var lg: float = esc["longueur"]
	var r := esc.duplicate()
	r["pied"] = o + c * l + d * lg                        # départ au bout de la première voie, à côté
	r["dir"] = -d                                         # on redescend le long de la cage en montant
	return r


## Plancher d'un étage percé de la trémie de l'escalier (monde) : morceaux de « dedans » sans trou (à côté,
## avant et après l'escalier), chacun triangulable.
static func dalle(dedans: PackedVector2Array, esc: Dictionary) -> Array:
	if esc.is_empty():
		return [dedans]
	var o: Vector2 = esc["pied"]
	var d: Vector2 = esc["dir"]
	var c: Vector2 = esc["cote"]
	var l: float = esc["largeur"]
	var lg: float = esc["longueur"]
	var g := 1.0e4                                        # « l'infini » à l'échelle d'un bâtiment
	var bandes: Array = [[-g, 0.0, -g, g], [l, g, -g, g], [0.0, l, -g, 0.0], [0.0, l, lg, g]]   # [s0, s1, t0, t1]
	var r: Array = []
	for bd: Array in bandes:
		var s0: float = bd[0]
		var s1: float = bd[1]
		var t0: float = bd[2]
		var t1: float = bd[3]
		var quad := PackedVector2Array([o + c * s0 + d * t0, o + c * s1 + d * t0, o + c * s1 + d * t1, o + c * s0 + d * t1])
		for m: PackedVector2Array in Geometry2D.intersect_polygons(dedans, quad):
			if m.size() >= 3 and absf(_aire(m)) > 0.01:
				r.append(m)                               # (polygone ∩ bande convexe : jamais de trou)
	return r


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


# --- Fenêtres et balcons (1.36.0) -------------------------------------------------------------------------
# Calculés d'après le contour seul, avec le même nombre d'étages que l'intérieur : le dehors (batiments.gd)
# et le dedans (interieurs.gd) percent les murs aux mêmes endroits. Sur chaque mur, des fenêtres réparties
# régulièrement, les mêmes à chaque étage (façade cohérente) ; pas sur les murs de coupure de tuile, pas
# devant la porte. Immeubles (BALCON_NIVEAUX niveaux et plus), une fois sur deux selon le bâtiment : une
# colonne de fenêtres sur deux devient porte-fenêtre avec balcon, à partir du 1er étage.

const FENETRE_LARGEUR := 1.0                              # largeur d'une fenêtre (m)
const FENETRE_ALLEGE := 0.9                               # bas de la fenêtre au-dessus du plancher (m)
const FENETRE_HAUT := 2.2                                 # haut de la fenêtre au-dessus du plancher, au plus (m)
const FENETRE_ECART := 2.8                                # écart visé entre deux fenêtres (m, centre à centre)
const FENETRE_BORD := 0.6                                 # mur gardé à chaque angle (m)
const ECART_MITOYEN := 0.8                                # (1.36.1) un bâtiment à moins de ça devant un mur le rend mitoyen (m)
const FENETRE_PORTE := 0.5                                # mur gardé entre la porte d'entrée et une fenêtre (m)
const PORTE_FENETRE := 2.1                                # hauteur d'une porte-fenêtre (m)
const BALCON_NIVEAUX := 3                                 # balcons seulement à partir de ce nombre de niveaux
const PART_BALCONS := 0.5                                 # part des immeubles qui ont des balcons
const BALCON_MUR_MIN := 4.0                               # pas de balcon sur un mur plus court (m)
const BALCON_PROFONDEUR := 1.0                            # avancée du balcon (m)
const BALCON_DEBORD := 0.4                                # il dépasse la porte-fenêtre de chaque côté (m)
const BALCON_DALLE := 0.15                                # épaisseur de la dalle (m)
const FENETRE_JONCTION := 0.2                            # une cloison s'arrête au moins à ça d'une fenêtre (m, trumeau)
const VITRE_RETRAIT := 0.06                               # la vitre est en retrait du nu du mur (m)
const SOUS_TOIT := 0.25                                   # le plafond du dernier niveau est sous le toit de ça (m)


## Fenêtres d'un bâtiment : liste de [numéro du mur, Rect2(début le long du mur depuis son 1er point, bas
## (y du monde), largeur, hauteur), balcon]. « coupes » : 1 pour un mur de coupure de tuile (pas une façade).
## plancher et plafond comme l'intérieur (plafond = sous le toit).
## « mitoyens » (1.36.1) : places des voisins collés par mur (voir murs_mitoyens) : pas de fenêtre en face d'eux.
## « type » (1.37.0) : halles = bandeau de fenêtres hautes et larges ; lieu de culte = hautes et étroites.
static func fenetres(points: PackedVector2Array, coupes: PackedByteArray, porte: int, bords: PackedVector2Array, plancher: float, plafond: float, graine: int, mitoyens: Array = [], type: int = TYPES.MAISON) -> Array:
	var r: Array = []
	var hauteur := plafond - plancher
	if hauteur < 2.0:
		return r
	var n := niveaux_type(type, hauteur)
	var etage := hauteur / n
	var balcons := n >= BALCON_NIVEAUX and hasard(graine, 901) < PART_BALCONS
	var normales := normales_dehors(points)
	var bouts := bouts_couloir(points, bords, type)       # murs du couloir : pas de fenêtre là où ils aboutissent
	var largeur := FENETRE_LARGEUR                        # (1.37.0) forme des fenêtres selon le type
	var ecart := FENETRE_ECART
	var allege := FENETRE_ALLEGE                          # bas au-dessus du plancher
	var dessus := minf(FENETRE_HAUT, etage - 0.45)        # haut au-dessus du plancher
	if type == TYPES.EGLISE:
		largeur = 1.2
		ecart = 4.0
		allege = minf(2.0, etage * 0.3)
		dessus = etage - 1.0
	elif TYPES.gabarit(type) == TYPES.G_HALLE:            # hangar, grande surface : bandeau haut
		largeur = 2.0
		ecart = 5.0
		allege = maxf(FENETRE_ALLEGE, etage - 2.6)
		dessus = minf(allege + 1.6, etage - 0.4)
	var m := points.size()
	for i in m:
		if normales[i] == Vector2.ZERO or (i < coupes.size() and coupes[i] == 1):
			continue                                      # mur nul ou coupure de tuile
		var a := points[i]
		var longueur := a.distance_to(points[(i + 1) % m])
		var dir := (points[(i + 1) % m] - a) / maxf(longueur, 0.001)   # le long du mur
		var utile := longueur - 2.0 * FENETRE_BORD - largeur
		if utile < 0.0:
			continue                                      # trop court pour une fenêtre
		var nombre := floori(utile / ecart) + 1           # fenêtres sur ce mur
		var pas := longueur / nombre                      # réparties régulièrement
		var porte_d := Vector2(INF, -INF)                 # étendue de la porte le long du mur
		if i == porte and bords.size() == 2:
			var p0 := a.distance_to(bords[0])
			var p1 := a.distance_to(bords[1])
			porte_d = Vector2(minf(p0, p1), maxf(p0, p1))
		for k in n:
			var y := plancher + k * etage                 # plancher de cet étage
			for j in nombre:
				var d0 := pas * (j + 0.5) - largeur * 0.5
				var d1 := d0 + largeur
				if k == 0 and d1 > porte_d.x - FENETRE_PORTE and d0 < porte_d.y + FENETRE_PORTE:
					continue                              # contre la porte d'entrée
				if i < mitoyens.size() and _bloque_entre(mitoyens[i] as PackedFloat32Array, (d0 - FENETRE_BORD) / longueur, (d1 + FENETRE_BORD) / longueur):
					continue                              # un autre bâtiment est collé à ce mur : la fenêtre donnerait chez lui
				if _sur_un_bout(a + dir * (d0 - ECART_JONCTION) - normales[i] * EPAISSEUR, a + dir * (d1 + ECART_JONCTION) - normales[i] * EPAISSEUR, bouts):
					continue                              # un mur du couloir aboutit là
				var balcon := balcons and k >= 1 and j % 2 == 0 and longueur >= BALCON_MUR_MIN
				var y0 := y if balcon else y + allege
				var y1 := y + (minf(PORTE_FENETRE, etage - 0.3) if balcon else dessus)
				if y1 - y0 < 0.5:
					continue                              # étage trop bas
				r.append([i, Rect2(d0, y0, FENETRE_LARGEUR, y1 - y0), balcon])
	return r


# Vrai si un des points « bouts » est à moins de 0,3 m du segment a → b.
static func _sur_un_bout(a: Vector2, b: Vector2, bouts: PackedVector2Array) -> bool:
	for q: Vector2 in bouts:
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < 0.3:
			return true
	return false


# --- Pièces nommées et fenêtres pièce par pièce (1.38.0) ----------------------------------------------------
# Chaque pièce reçoit un usage d'après le type du bâtiment, son étage et sa taille : maison = séjour (la plus
# grande), cuisine, chambres, salle de bains (la plus petite à l'étage), WC ; bâtiments à couloir = logements,
# bureaux, chambres d'hôtel ou d'hôpital, classes, salles ; hangar = bureaux au fond ; grande surface = réserves.
# Les fenêtres sont ensuite posées pièce par pièce, au milieu des morceaux de mur extérieur de la pièce (une
# cloison n'aboutit donc jamais dans une fenêtre) : nombre et forme selon l'usage. Rien dans la cage
# d'escalier ni sur les couloirs. De loin (au-delà de PROFIL « fenetres »), les aplats restent réguliers.

const PLACARD := 6.0                                      # une pièce plus petite n'a pas de fenêtre (m²)
## Usage de ce qui n'est dans aucune pièce, selon le découpage.
const RESTES := {S_COULOIR_V: "circulation", S_COULOIR_H: "circulation", S_BANDE: "halle", S_RIEN: "halle"}
## Usage des pièces des bâtiments à couloir et des halles, par type.
const USAGES_TYPES := {TYPES.IMMEUBLE: "logement", TYPES.BUREAUX: "bureau", TYPES.HOTEL: "chambre_hotel",
	TYPES.HOPITAL: "chambre_hopital", TYPES.ECOLE: "classe", TYPES.CHATEAU: "salle", TYPES.HANGAR: "bureau_atelier",
	TYPES.COMMERCE: "reserve", TYPES.EGLISE: "nef", TYPES.MAIRIE: "bureau"}
## Fenêtres par usage : [largeur, allège, haut (au-dessus du plancher), fenêtres au plus par pièce (0 = selon la
## longueur), écart visé (m)]. Sans entrée : pas de fenêtre. « halle » et « nef » se calculent d'après l'étage.
const FENETRES_USAGES := {
	"sejour": [1.4, 0.9, 2.2, 3, 2.6], "cuisine": [1.0, 1.1, 2.1, 1, 0.0], "chambre": [1.1, 0.9, 2.2, 1, 0.0],
	"sdb": [0.6, 1.5, 2.1, 1, 0.0], "wc": [0.45, 1.6, 2.1, 1, 0.0], "piece": [1.0, 0.9, 2.2, 2, 2.8],
	"logement": [1.2, 0.9, 2.2, 2, 2.6], "chambre_hotel": [1.0, 0.9, 2.2, 1, 0.0], "chambre_hopital": [1.2, 0.9, 2.2, 1, 0.0],
	"bureau": [1.2, 0.9, 2.3, 0, 2.4], "bureau_atelier": [1.2, 0.9, 2.2, 1, 0.0], "classe": [1.6, 0.9, 2.4, 0, 2.2],
	"salle": [1.0, 0.9, 2.4, 2, 3.0],
	"grande_salle": [1.2, 1.0, 2.6, 3, 3.0], "cantine": [1.6, 0.9, 2.4, 0, 2.4], "sanitaires": [0.6, 1.6, 2.1, 1, 0.0],
	"salle_conseil": [1.4, 0.9, 2.6, 0, 2.6]}   # (1.58.0)
## Usages qui ont un balcon (immeubles de BALCON_NIVEAUX niveaux et plus, un sur deux) : un par pièce.
const USAGES_BALCON := ["sejour", "logement", "chambre_hotel", "piece"]
## Noms lisibles (commande « interieurs »).
const NOMS_USAGES := {"sejour": "séjour", "cuisine": "cuisine", "chambre": "chambre", "sdb": "salle de bains", "wc": "WC",
	"piece": "pièce", "logement": "logement", "chambre_hotel": "chambre d'hôtel", "chambre_hopital": "chambre d'hôpital",
	"bureau": "bureau", "bureau_atelier": "bureau d'atelier", "classe": "classe", "salle": "salle", "reserve": "réserve",
	"nef": "nef", "halle": "halle", "circulation": "couloir", "placard": "placard",
	"choeur": "chœur", "grande_salle": "grande salle", "cantine": "cantine", "sanitaires": "sanitaires", "salle_conseil": "salle du conseil"}


## Usage de chaque pièce (même ordre que « feuilles », contours dans n'importe quel repère) d'un étage k sur n.
static func usages_pieces(feuilles: Array, type: int, k: int, n: int) -> PackedStringArray:
	var r := PackedStringArray()
	var aires: Array = []                                 # [aire, numéro]
	for i in feuilles.size():
		aires.append([absf(_aire(feuilles[i] as PackedVector2Array)), i])
		r.append("piece")
	if feuilles.is_empty():
		return r
	if type == TYPES.EGLISE:                              # (1.58.0) nef, puis chœur (ordre de _eglise)
		for i in r.size():
			r[i] = "nef" if i == 0 else "choeur"
		return r
	if type == TYPES.CHATEAU:                             # (1.58.0) grande salle et cuisine en bas, salles et chambres en haut
		aires.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
		for j in aires.size():
			var i: int = aires[j][1]
			if k == 0:
				r[i] = "grande_salle" if j == 0 else ("cuisine" if j == 1 and aires.size() >= 3 else "salle")
			else:
				r[i] = "salle" if j == 0 else "chambre"
			if float(aires[j][0]) < PLACARD:
				r[i] = "placard"
		return r
	if TYPES.gabarit(type) != TYPES.G_MAISON:
		var u: String = USAGES_TYPES.get(type, "piece")
		for e: Array in aires:
			r[int(e[1])] = "placard" if float(e[0]) < PLACARD else u
		if type == TYPES.ECOLE or type == TYPES.MAIRIE:   # (1.58.0) cantine, sanitaires, salle du conseil
			var tri := aires.duplicate()
			tri.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			var vraies: Array = []                        # pièces qui ne sont pas des placards, la plus grande d'abord
			for e: Array in tri:
				if float(e[0]) >= PLACARD:
					vraies.append(e[1])
			if type == TYPES.MAIRIE:
				if k == 0 and not vraies.is_empty():
					r[int(vraies[0])] = "salle_conseil"
			else:
				if k == 0 and vraies.size() >= 3:
					r[int(vraies[0])] = "cantine"
				if vraies.size() >= 4:
					r[int(vraies[vraies.size() - 1])] = "sanitaires"
		return r
	aires.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))   # la plus grande d'abord
	var nb := aires.size()
	var grand: int = aires[0][1]
	var petit: int = aires[nb - 1][1]
	if k > 0:                                             # étage : chambres, la plus petite = salle de bains
		for e: Array in aires:
			r[int(e[1])] = "chambre"
		if nb >= 2:
			r[petit] = "sdb"
	elif n == 1:                                          # plain-pied : séjour, cuisine, chambres, salle de bains
		for e: Array in aires:
			r[int(e[1])] = "chambre"
		r[grand] = "sejour"
		if nb >= 3:
			r[int(aires[1][1])] = "cuisine"
		if nb >= 4:
			r[petit] = "sdb"
	else:                                                 # rez-de-chaussée d'une maison à étage
		r[grand] = "sejour"
		if nb >= 2:
			r[int(aires[1][1])] = "cuisine"
		if nb >= 3:
			r[petit] = "wc"
	for e: Array in aires:
		if float(e[0]) < PLACARD and r[int(e[1])] != "wc":
			r[int(e[1])] = "placard"                      # trop petite : débarras sans fenêtre
	return r


## Fenêtres posées pièce par pièce d'après le plan (« plan », même format que PLAN.plan, contours en monde) :
## même format que « fenetres ». points = contour extérieur (même repère que « dedans » = contour intérieur
## utilisé par le plan, au décalage près : seules les longueurs le long des murs comptent).
static func fenetres_pieces(points: PackedVector2Array, dedans: PackedVector2Array, coupes: PackedByteArray, porte: int, bords: PackedVector2Array,
		plancher: float, graine: int, mitoyens: Array, pl: Dictionary) -> Array:
	var r: Array = []
	var n: int = pl.get("niveaux", 0)
	if n == 0 or not pl.has("pieces") or dedans.size() != points.size():
		return r
	var etage: float = pl["etage"]
	var balcons := n >= BALCON_NIVEAUX and hasard(graine, 901) < PART_BALCONS
	var normales := normales_dehors(points)
	var m := points.size()
	var reste: String = pl.get("reste", "piece")
	var cage := PackedVector2Array()                      # cage de l'escalier avec ses paliers : pas de fenêtre
	var esc: Dictionary = pl["escalier"]
	if not esc.is_empty():
		var o: Vector2 = esc["pied"]
		var d: Vector2 = esc["dir"]
		var c: Vector2 = esc["cote"]
		var l := float(esc["largeur"]) * int(esc["voies"])
		var lg: float = esc["longueur"]
		cage = PackedVector2Array([o - d * PALIER, o + d * (lg + PALIER), o + d * (lg + PALIER) + c * l, o - d * PALIER + c * l])
	for k in n:
		var y := plancher + k * etage                     # plancher de cet étage
		var cloisons: Array = pl["cloisons"][k]
		var pieces: Array = pl["pieces"][k]
		var morceaux := {}                                # pièce (-1 = reste) → [[mur, début, fin, décalage]…] en coordonnées du mur intérieur
		for i in m:
			if normales[i] == Vector2.ZERO or (i < coupes.size() and coupes[i] == 1):
				continue                                  # mur nul ou coupure de tuile
			var a := dedans[i]
			var b := dedans[(i + 1) % m]
			var longueur := a.distance_to(b)
			if longueur < 0.5:
				continue
			var dir := (b - a) / longueur
			var decal := (points[i] - normales[i] * EPAISSEUR - a).dot(dir)   # début du mur extérieur, sur le mur intérieur
			var coupures := PackedFloat32Array([0.0, longueur])
			for cl: Array in cloisons:                    # bouts de cloisons posés sur ce mur
				for e: Vector2 in [cl[0] as Vector2, cl[1] as Vector2]:
					if e.distance_to(Geometry2D.get_closest_point_to_segment(e, a, b)) < 0.15:
						coupures.append(clampf((e - a).dot(dir), 0.0, longueur))
			coupures.sort()
			for j in range(coupures.size() - 1):
				var s0 := coupures[j]
				var s1 := coupures[j + 1]
				if s1 - s0 < 0.05:
					continue
				var milieu := a + dir * ((s0 + s1) * 0.5) - normales[i] * 0.3   # juste dedans
				var piece := -1
				for p in pieces.size():
					if Geometry2D.is_point_in_polygon(milieu, pieces[p][0] as PackedVector2Array):
						piece = p
						break
				if not morceaux.has(piece):
					morceaux[piece] = []
				(morceaux[piece] as Array).append([i, s0, s1, decal])
		for piece: int in morceaux:
			var usage: String = pieces[piece][1] if piece >= 0 else reste
			var f := _forme_fenetre(usage, etage)
			if f.is_empty():
				continue                                  # pas de fenêtre pour cette pièce
			var largeur: float = f[0]
			var y0 := y + float(f[1])
			var y1 := y + float(f[2])
			var restant: int = f[3]                       # 0 = sans limite
			var ecart: float = f[4]
			if y1 - y0 < 0.5:
				continue
			var liste: Array = morceaux[piece]
			liste.sort_custom(func(p: Array, q: Array) -> bool: return float(p[2]) - float(p[1]) > float(q[2]) - float(q[1]))   # le plus long d'abord
			var balcon_pose := false
			for mc: Array in liste:
				var i: int = mc[0]
				var s0: float = mc[1]
				var s1: float = mc[2]
				var decal: float = mc[3]
				var utile := (s1 - s0) - 2.0 * FENETRE_BORD - largeur
				if utile < 0.0:
					continue                              # morceau trop court
				var nombre := floori(utile / ecart) + 1 if ecart > 0.0 else 1
				if restant > 0:
					nombre = mini(nombre, restant)
				var pas := (s1 - s0) / nombre
				var a := dedans[i]
				var dir := (dedans[(i + 1) % m] - a).normalized()
				var long_ext := points[i].distance_to(points[(i + 1) % m])
				for j in nombre:
					var c := s0 + pas * (j + 0.5)         # milieu de la fenêtre (mur intérieur)
					var d0 := c - largeur * 0.5 - decal   # début sur le mur extérieur
					var d1 := d0 + largeur
					if d0 < FENETRE_BORD * 0.5 or d1 > long_ext - FENETRE_BORD * 0.5:
						continue                          # trop près d'un angle extérieur
					if not cage.is_empty() and _pres_de(a + dir * (c - largeur * 0.5), a + dir * (c + largeur * 0.5), cage, 0.4):
						continue                          # cage d'escalier
					if k == 0 and i == porte and bords.size() == 2:
						var p0 := points[i].distance_to(bords[0])
						var p1 := points[i].distance_to(bords[1])
						if d1 > minf(p0, p1) - FENETRE_PORTE and d0 < maxf(p0, p1) + FENETRE_PORTE:
							continue                      # contre la porte d'entrée
					if i < mitoyens.size() and _bloque_entre(mitoyens[i] as PackedFloat32Array, (d0 - FENETRE_BORD) / long_ext, (d1 + FENETRE_BORD) / long_ext):
						continue                          # un voisin est collé là
					var balcon := balcons and k >= 1 and not balcon_pose and usage in USAGES_BALCON and long_ext >= BALCON_MUR_MIN
					var b0 := y if balcon else y0
					var b1 := y + minf(PORTE_FENETRE, etage - 0.3) if balcon else y1
					r.append([i, Rect2(d0, b0, largeur, b1 - b0), balcon])
					balcon_pose = balcon_pose or balcon
					if restant > 0:
						restant -= 1
				if restant == 0 and int(f[3]) > 0:
					break                                 # assez de fenêtres pour cette pièce
	return r


# Forme des fenêtres d'un usage pour un étage de hauteur « etage » : [largeur, bas, haut, au plus, écart] ;
# vide si l'usage n'a pas de fenêtre.
static func _forme_fenetre(usage: String, etage: float) -> Array:
	if usage == "halle":                                  # bandeau haut, larges baies
		var bas := maxf(FENETRE_ALLEGE, etage - 2.6)
		return [2.0, bas, minf(bas + 1.6, etage - 0.4), 0, 5.0]
	if usage == "nef" or usage == "choeur":               # hautes et étroites
		return [1.2, minf(2.0, etage * 0.3), etage - 1.0, 0, 4.0]
	if not FENETRES_USAGES.has(usage):
		return []
	var f: Array = FENETRES_USAGES[usage]
	var ecart: float = f[4]
	return [f[0], f[1], minf(float(f[2]), etage - 0.45), f[3], ecart if ecart > 0.0 else FENETRE_ECART]


# Vrai si le segment p → q passe à moins de « marge » du polygone convexe (ou dedans).
static func _pres_de(p: Vector2, q: Vector2, poly: PackedVector2Array, marge: float) -> bool:
	if Geometry2D.is_point_in_polygon((p + q) * 0.5, poly):
		return true
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var c := Geometry2D.get_closest_points_between_segments(p, q, a, b)
		if c[0].distance_to(c[1]) < marge:
			return true
	return false


## Bouts des murs longs du gabarit (couloir, hall, bande ; en monde, sur le contour intérieur), mêmes règles que
## « plan » : aucune fenêtre n'est mise là, sinon le mur finirait au milieu d'une vitre.
static func bouts_couloir(points: PackedVector2Array, bords: PackedVector2Array, type: int = TYPES.MAISON) -> PackedVector2Array:
	var r := PackedVector2Array()
	if points.size() < 3 or bords.size() != 2:
		return r
	var dedans := decaler(points, normales_dehors(points), EPAISSEUR)
	var rep := _repere(dedans, bords)                    # repère de la porte (comme « plan »)
	var centre: Vector2 = rep[0]
	var u: Vector2 = rep[1]
	var v: Vector2 = rep[2]
	var local: PackedVector2Array = rep[3]
	for l: Array in _schema(local, type)["lignes"]:
		for seg: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(_segment(l), local):
			for q: Vector2 in [seg[0], seg[seg.size() - 1]]:
				r.append(centre + u * q.x + v * q.y)
	return r


## Pans pleins d'un mur de « longueur » m, de « bas » à « haut », percé d'ouvertures (Rect2 : x = début le long
## du mur, y = bas, taille). Rend des Rect2 de même forme, par tranches horizontales.
static func pans(longueur: float, bas: float, haut: float, ouvertures: Array) -> Array:
	var r: Array = []
	var ys := PackedFloat32Array([bas, haut])
	for o: Rect2 in ouvertures:
		ys.append(clampf(o.position.y, bas, haut))
		ys.append(clampf(o.end.y, bas, haut))
	ys.sort()
	for t in range(ys.size() - 1):
		var ya := ys[t]
		var yb := ys[t + 1]
		if yb - ya < 0.001:
			continue                                      # tranche vide (deux bords confondus)
		var actives: Array = []                           # ouvertures qui traversent toute la tranche
		for o: Rect2 in ouvertures:
			if o.position.y <= ya + 0.001 and o.end.y >= yb - 0.001:
				actives.append(o)
		actives.sort_custom(func(p: Rect2, q: Rect2) -> bool: return p.position.x < q.position.x)
		var x := 0.0
		for o: Rect2 in actives:
			var o0 := clampf(o.position.x, 0.0, longueur)
			if o0 > x + 0.001:
				r.append(Rect2(x, ya, o0 - x, yb - ya))   # plein avant l'ouverture
			x = maxf(x, clampf(o.end.x, 0.0, longueur))
		if longueur > x + 0.001:
			r.append(Rect2(x, ya, longueur - x, yb - ya))   # dernier plein
	return r
