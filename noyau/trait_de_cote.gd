# Du trait de côte d'OpenStreetMap à une carte terre / mer d'une case. Logique pure, sans nœud ni réseau
# (reprise de l'ancien jeu, occupation.gd 0.14.0). Dans OpenStreetMap, le trait de côte est tracé terre à
# gauche, mer à droite. On recolle les morceaux, on les coupe au bord de la case, puis on referme chaque
# morceau en suivant le bord dans le sens des aiguilles d'une montre : on obtient les surfaces de mer.
# Les îles entières dans la case sont des anneaux fermés. Calculs en Vector2(longitude, latitude) :
# x vers l'est, y vers le nord. La case est un Rect2(ouest, sud, largeur, hauteur) en degrés.
extends RefCounted

const GEO := preload("res://noyau/geo.gd")       # mètres par degré (distances exactes aux bords)


## Analyse les traits de côte d'une case (tracés en Vector2(latitude, longitude), comme OSM les donne).
## Renvoie {"etat": "ok" | "sans_cote" | "incoherent", "anneaux": [PackedVector2Array(lon, lat)…], "iles": nombre}.
## « ok » : les anneaux sont les surfaces de mer et les îles (à peindre en pair-impair, fond de terre).
## « sans_cote » : aucun trait ne traverse la case ; les anneaux sont les îles entières (mer autour, s'il y en a).
static func analyser(traces: Array, r: Rect2) -> Dictionary:
	var morceaux: Array = []                             # morceaux de côte qui traversent la case
	var iles: Array = []                                 # îles entières dans la case
	for chaine: PackedVector2Array in _chaines(traces):
		var xy := PackedVector2Array()
		for p: Vector2 in chaine:
			xy.append(Vector2(p.y, p.x))                 # (latitude, longitude) → (x, y)
		if xy[0] == xy[xy.size() - 1]:                   # tracé fermé (une île)
			var dehors := -1                             # un point hors de la case ?
			for i: int in xy.size():
				if not r.has_point(xy[i]):
					dehors = i
					break
			if dehors == -1:
				iles.append(xy)                          # île entière dans la case
				continue
			var tour := xy.slice(dehors, xy.size() - 1)  # on fait partir le tour d'un point dehors
			tour.append_array(xy.slice(0, dehors + 1))
			xy = tour
		var coupes: Variant = _couper(xy, r)
		if coupes == null:
			return {"etat": "incoherent", "anneaux": [], "iles": 0}
		morceaux.append_array(coupes as Array)
	if morceaux.is_empty():
		return {"etat": "sans_cote", "anneaux": iles, "iles": iles.size()}
	var surfaces: Variant = _refermer(morceaux, r)
	if surfaces == null:
		return {"etat": "incoherent", "anneaux": [], "iles": 0}
	var anneaux: Array = (surfaces as Array).duplicate()
	anneaux.append_array(iles)
	return {"etat": "ok", "anneaux": anneaux, "iles": iles.size()}


## Peint la case en n × n points (ligne 0 au nord) : 255 = mer, 0 = terre. Règle pair-impair : un point
## est dans la mer s'il est dans un nombre impair d'anneaux (fond = terre), ou pair si le fond est la mer.
static func peindre(anneaux: Array, r: Rect2, n: int, fond_mer: bool) -> Image:
	var octets := PackedByteArray()
	octets.resize(n * n)
	octets.fill(255 if fond_mer else 0)
	# Chaque bord de chaque anneau, rangé par les lignes qu'il traverse (beaucoup plus rapide).
	var par_ligne: Array = []
	par_ligne.resize(n)
	for i: int in n:
		par_ligne[i] = []                                # x (en points) des bords croisés (un Array : modifiable en place)
	for anneau: PackedVector2Array in anneaux:
		var m := anneau.size()
		for i: int in m:
			var a := _en_points(anneau[i], r, n)
			var b := _en_points(anneau[(i + 1) % m], r, n)
			if a.y == b.y:
				continue                                 # bord horizontal : ne croise aucune ligne
			var haut := mini(n - 1, floori(maxf(a.y, b.y) - 0.5))   # dernière ligne croisée
			var bas := maxi(0, ceili(minf(a.y, b.y) - 0.5))         # première ligne croisée
			for ligne: int in range(bas, haut + 1):
				var y := ligne + 0.5                     # milieu de la ligne
				if y < minf(a.y, b.y) or y >= maxf(a.y, b.y):
					continue                             # demi-ouvert : un sommet n'est pas compté deux fois
				var x := a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
				(par_ligne[ligne] as Array).append(x)
	for ligne: int in n:
		var xs := PackedFloat32Array(par_ligne[ligne] as Array)
		if xs.is_empty():
			continue
		xs.sort()
		for k: int in range(0, xs.size() - 1, 2):        # entre deux croisements : on change de côté
			var debut := maxi(0, ceili(xs[k] - 0.5))
			var fin := mini(n - 1, floori(xs[k + 1] - 0.5))
			for x: int in range(debut, fin + 1):
				var i := ligne * n + x
				octets[i] = 255 - octets[i]              # pair-impair : terre ↔ mer
	return Image.create_from_data(n, n, false, Image.FORMAT_L8, octets)


# (longitude, latitude) → position dans l'image (x vers l'est, y vers le sud, en points).
static func _en_points(p: Vector2, r: Rect2, n: int) -> Vector2:
	return Vector2((p.x - r.position.x) / r.size.x * n, (r.end.y - p.y) / r.size.y * n)


# Recolle les morceaux du trait de côte bout à bout, dans leur sens de tracé.
static func _chaines(traces: Array) -> Array:
	var restants: Array = traces.duplicate()
	var chaines: Array = []
	while not restants.is_empty():
		var c: PackedVector2Array = restants.pop_back()
		var progres := true
		while progres and c[0] != c[c.size() - 1]:      # pas encore fermée
			progres = false
			for i: int in restants.size():
				var m: PackedVector2Array = restants[i]
				if m[0] == c[c.size() - 1]:              # continue après la fin
					c.append_array(m.slice(1))
				elif m[m.size() - 1] == c[0]:            # vient avant le début
					var debut := m.duplicate()
					debut.append_array(c.slice(1))
					c = debut
				else:
					continue
				restants.remove_at(i)
				progres = true
				break
		chaines.append(c)
	return chaines


# Coupe un tracé (qui commence hors de la case) au bord de la case. Renvoie les morceaux à l'intérieur,
# chacun entrant et sortant par le bord, ou null si le tracé commence ou finit dans la case.
static func _couper(xy: PackedVector2Array, r: Rect2) -> Variant:
	if r.has_point(xy[0]):
		return null                                      # commence dans la case : incohérent
	var morceaux: Array = []
	var courant := PackedVector2Array()
	var dedans := false
	for i: int in range(1, xy.size()):
		var a := xy[i - 1]
		var b := xy[i]
		var t := _traverse(a, b, r)                      # (entrée, sortie) le long du segment
		if dedans:
			if r.has_point(b):
				courant.append(b)                        # reste dans la case
			else:
				courant.append(a.lerp(b, t.y))           # sort par le bord
				morceaux.append(courant)
				courant = PackedVector2Array()
				dedans = false
		elif t.x >= 0.0:                                 # le segment touche la case
			courant = PackedVector2Array([a.lerp(b, t.x)])   # entre par le bord
			if r.has_point(b):
				courant.append(b)
				dedans = true
			else:
				courant.append(a.lerp(b, t.y))           # la traverse d'un coup
				morceaux.append(courant)
				courant = PackedVector2Array()
	if dedans:
		return null                                      # finit dans la case : incohérent
	return morceaux


# Partie d'un segment a → b dans la case (méthode de Liang-Barsky) : (début, fin) entre 0 et 1, ou (-1, -1).
static func _traverse(a: Vector2, b: Vector2, r: Rect2) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := PackedFloat32Array([-d.x, d.x, -d.y, d.y])  # sens par rapport aux 4 bords
	var q := PackedFloat32Array([a.x - r.position.x, r.end.x - a.x, a.y - r.position.y, r.end.y - a.y])   # distances aux 4 bords
	for i: int in 4:
		if p[i] == 0.0:
			if q[i] < 0.0:
				return Vector2(-1.0, -1.0)               # parallèle au bord et dehors
		else:
			var t := q[i] / p[i]
			if p[i] < 0.0:
				t0 = maxf(t0, t)                         # entre plus tard
			else:
				t1 = minf(t1, t)                         # sort plus tôt
	if t0 > t1:
		return Vector2(-1.0, -1.0)                       # ne touche pas la case
	return Vector2(t0, t1)


# Position d'un point du bord de la case, mesurée dans le sens des aiguilles d'une montre depuis le coin
# nord-ouest : bord nord vers l'est, bord est vers le sud, bord sud vers l'ouest, bord ouest vers le nord.
static func _position_bord(p: Vector2, r: Rect2) -> float:
	var w := r.size.x
	var h := r.size.y
	var ecarts := PackedFloat32Array([absf(p.y - r.end.y), absf(p.x - r.end.x), absf(p.y - r.position.y), absf(p.x - r.position.x)])
	var bord := 0                                        # bord le plus proche
	for i: int in range(1, 4):
		if ecarts[i] < ecarts[bord]:
			bord = i
	match bord:
		0: return p.x - r.position.x                     # nord
		1: return w + (r.end.y - p.y)                    # est
		2: return w + h + (r.end.x - p.x)                # sud
	return 2.0 * w + h + (p.y - r.position.y)            # ouest


# Referme les morceaux de côte en surfaces de mer : après la sortie d'un morceau, on suit le bord dans le
# sens des aiguilles d'une montre (la mer reste à droite) jusqu'à l'entrée du morceau suivant.
static func _refermer(morceaux: Array, r: Rect2) -> Variant:
	var perimetre := 2.0 * (r.size.x + r.size.y)
	var reperes := PackedFloat32Array([0.0, r.size.x, r.size.x + r.size.y, 2.0 * r.size.x + r.size.y])   # coins, le long du bord
	var coins := PackedVector2Array([Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position])   # NO, NE, SE, SO
	var restants: Array = morceaux.duplicate()
	var surfaces: Array = []
	while not restants.is_empty():
		var premier: PackedVector2Array = restants.pop_back()
		var courant := premier
		var surface := PackedVector2Array()
		var fermee := false
		for garde: int in 1000:                          # sécurité contre une boucle sans fin
			surface.append_array(courant)
			var sortie := _position_bord(courant[courant.size() - 1], r)
			var suivant := -1                            # -1 = on revient au premier morceau
			var ecart := fposmod(_position_bord(premier[0], r) - sortie, perimetre)
			for i: int in restants.size():
				var m: PackedVector2Array = restants[i]
				var e := fposmod(_position_bord(m[0], r) - sortie, perimetre)
				if e < ecart:
					ecart = e
					suivant = i
			var passes: Array = []                       # coins rencontrés en chemin, dans l'ordre
			for c: int in 4:
				var e := fposmod(reperes[c] - sortie, perimetre)
				if e > 0.0 and e < ecart:
					passes.append(Vector3(e, coins[c].x, coins[c].y))
			passes.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
			for c: Vector3 in passes:
				surface.append(Vector2(c.y, c.z))
			if suivant == -1:
				fermee = true
				break                                    # surface refermée
			courant = restants[suivant]
			restants.remove_at(suivant)
		if not fermee:
			return null
		if surface.size() >= 3:
			surfaces.append(surface)
	return surfaces


## Distance (m, chanfrein en deux passes) de chaque point d'une carte n × n où masque = valeur jusqu'au plus
## proche point où il ne l'est pas ; 0 ailleurs ; bornée à « loin ». px, py = taille d'un point (m).
## Sert aux berges des lacs et des rivières.
static func distance(masque: PackedByteArray, valeur: int, n: int, px: float, py: float, loin: float) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(n * n)
	for i: int in n * n:
		d[i] = loin if masque[i] == valeur else 0.0
	var pd := sqrt(px * px + py * py)                  # pas en diagonale
	for y: int in n:                                   # aller : depuis le nord-ouest
		for x: int in n:
			var i := y * n + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			if x > 0:
				v = minf(v, d[i - 1] + px)
			if y > 0:
				v = minf(v, d[i - n] + py)
				if x > 0:
					v = minf(v, d[i - n - 1] + pd)
				if x < n - 1:
					v = minf(v, d[i - n + 1] + pd)
			d[i] = v
	for y: int in range(n - 1, -1, -1):                # retour : depuis le sud-est
		for x: int in range(n - 1, -1, -1):
			var i := y * n + x
			if d[i] == 0.0:
				continue
			var v := d[i]
			if x < n - 1:
				v = minf(v, d[i + 1] + px)
			if y < n - 1:
				v = minf(v, d[i + n] + py)
				if x < n - 1:
					v = minf(v, d[i + n + 1] + pd)
				if x > 0:
					v = minf(v, d[i + n - 1] + pd)
			d[i] = v
	return d


## Peint une surface (ses anneaux en (longitude, latitude), pair-impair : les trous restent tels quels) dans
## « octets » (n × n points, ligne 0 au nord) avec « valeur », seulement dans « clip » (longitude, latitude) :
## un morceau de surface venu d'une tuile vectorielle ne vaut que dans sa tuile (les tuiles se recouvrent un peu).
## Renvoie les octets modifiés. Le coût suit la taille de la surface, pas celle de la carte.
static func peindre_dans(octets: PackedByteArray, anneaux: Array, r: Rect2, n: int, valeur: int, clip: Rect2) -> PackedByteArray:
	var cx0 := (clip.position.x - r.position.x) / r.size.x * n   # bornes du clip en points
	var cx1 := (clip.end.x - r.position.x) / r.size.x * n
	var cy0 := (r.end.y - clip.end.y) / r.size.y * n
	var cy1 := (r.end.y - clip.position.y) / r.size.y * n
	var par_ligne := {}                                  # ligne → x des bords croisés (seulement les lignes touchées)
	for anneau: PackedVector2Array in anneaux:
		var m := anneau.size()
		for i: int in m:
			var a := _en_points(anneau[i], r, n)
			var b := _en_points(anneau[(i + 1) % m], r, n)
			if a.y == b.y:
				continue
			var haut := mini(n - 1, floori(maxf(a.y, b.y) - 0.5))
			var bas := maxi(0, ceili(minf(a.y, b.y) - 0.5))
			for ligne: int in range(bas, haut + 1):
				var y := ligne + 0.5
				if y < minf(a.y, b.y) or y >= maxf(a.y, b.y) or y < cy0 or y >= cy1:
					continue                             # demi-ouvert, et hors du clip
				if not par_ligne.has(ligne):
					par_ligne[ligne] = []
				(par_ligne[ligne] as Array).append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
	for ligne: int in par_ligne:
		var xs := PackedFloat32Array(par_ligne[ligne] as Array)
		xs.sort()
		for k: int in range(0, xs.size() - 1, 2):
			var debut := maxi(maxi(0, ceili(xs[k] - 0.5)), ceili(cx0 - 0.5))
			var fin := mini(mini(n - 1, floori(xs[k + 1] - 0.5)), ceili(cx1 - 0.5) - 1)
			for x: int in range(debut, fin + 1):
				octets[ligne * n + x] = valeur
	return octets


## Rend exactes, près des vrais bords de l'eau, des distances signées calculées point par point
## (« signe » : > 0 dans l'eau, < 0 sur la terre, n × n, ligne 0 au nord). Une distance de point à point
## suit l'escalier des points de la carte (≈ 10 m) : la berge qu'on en tire aussi. Ici, à moins de
## « portee » mètres d'un bord, la distance est mesurée jusqu'au segment du contour lui-même.
## morceaux = [anneaux (longitude, latitude), bornes] ; un segment ne compte que s'il sépare vraiment
## l'eau de la terre d'après « eau » (1 = eau, mer comprise) : les bords communs à deux surfaces voisines,
## le bord d'une rivière contre la mer et les coupures aux bords des tuiles ne sont pas des berges.
static func affiner_bords(signe: PackedFloat32Array, morceaux: Array, eau: PackedByteArray, r: Rect2, n: int, portee: float) -> PackedFloat32Array:
	var mx := GEO.METRES_PAR_DEGRE * cos(deg_to_rad(r.get_center().y))   # mètres par degré de longitude
	var my := GEO.METRES_PAR_DEGRE
	var px := r.size.x * mx / n                         # taille d'un point (m)
	var py := r.size.y * my / n
	var exacte := PackedFloat32Array()                  # distance au vrai bord le plus proche (m)
	exacte.resize(n * n)
	exacte.fill(INF)
	for morceau: Array in morceaux:
		var bornes: Rect2 = (morceau[1] as Rect2).grow(1e-7)
		for anneau: PackedVector2Array in morceau[0]:
			var m := anneau.size()
			for i: int in m:
				var la := anneau[i]
				var lb := anneau[(i + 1) % m]
				if la == lb or not bornes.intersects(Rect2(la, Vector2.ZERO).expand(lb), true):
					continue                            # dans la marge d'une tuile voisine : pas ce morceau
				var a := Vector2((la.x - r.position.x) * mx, (r.end.y - la.y) * my)   # en mètres, depuis le coin nord-ouest
				var b := Vector2((lb.x - r.position.x) * mx, (r.end.y - lb.y) * my)
				var ab := b - a
				var normale := Vector2(-ab.y, ab.x).normalized() * 0.75 * maxf(px, py)
				var milieu := (a + b) * 0.5
				if _eau_en(eau, milieu + normale, px, py, n) == _eau_en(eau, milieu - normale, px, py, n):
					continue                            # même chose des deux côtés : pas une berge
				var l2 := ab.length_squared()
				var x0 := maxi(0, floori((minf(a.x, b.x) - portee) / px))
				var x1 := mini(n - 1, floori((maxf(a.x, b.x) + portee) / px))
				var y0 := maxi(0, floori((minf(a.y, b.y) - portee) / py))
				var y1 := mini(n - 1, floori((maxf(a.y, b.y) + portee) / py))
				for y: int in range(y0, y1 + 1):
					for x: int in range(x0, x1 + 1):
						var p := Vector2((x + 0.5) * px, (y + 0.5) * py)
						var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
						var d := (p - (a + ab * t)).length()
						var k := y * n + x
						if d < exacte[k]:
							exacte[k] = d
	for k: int in n * n:
		if exacte[k] < portee:
			signe[k] = exacte[k] if signe[k] >= 0.0 else -exacte[k]   # même côté, distance exacte
	return signe


# Vrai si le point (mètres depuis le coin nord-ouest) est dans l'eau d'après la carte ; hors carte : faux.
static func _eau_en(eau: PackedByteArray, p: Vector2, px: float, py: float, n: int) -> bool:
	var x := floori(p.x / px)
	var y := floori(p.y / py)
	if x < 0 or y < 0 or x >= n or y >= n:
		return false
	return eau[y * n + x] > 0
