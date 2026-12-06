# Peinture du sol réel avec la distance exacte aux bords (1.20.0), logique pure.
# Une carte de classes seule ne connaît que des points : un bord presque droit y devient un escalier qui
# fait une marche tous les N points, et aucun lissage de pixels ne l'efface (retour de Thierry : routes
# qui « tremblent »). Ici chaque point garde, en plus de sa classe, sa distance au vrai bord le plus
# proche, mesurée sur les tracés OpenStreetMap eux-mêmes (côtés des surfaces, bords des routes). Le shader
# (monde/sol_reel.gdshaderinc) place alors le bord là où cette distance s'annule : une ligne droite reste
# droite, à la fraction de point près.
# Carte = PackedByteArray de 2 × n × n octets, entrelacés : classe, puis proximité du bord
# (255 = sur le bord, 0 = à PORTEE points ou plus). Ligne 0 au nord.
extends RefCounted

const PORTEE := 2.0                  # distance gardée (points de carte) : au-delà, « loin de tout bord »


## Proximité codée sur un octet pour une distance au bord (en points).
static func coder(d: float) -> int:
	return clampi(roundi((1.0 - minf(d, PORTEE) / PORTEE) * 255.0), 0, 255)


## Outils d'une peinture : taille des points, marques par objet, tampons des routes.
## px, py : taille d'un point d'ouest en est et du nord au sud, en « points moyens » (√(sx·sy) = 1).
static func atelier(n: int, sx: float, sy: float) -> Dictionary:
	var s := sqrt(sx * sy)                              # taille moyenne d'un point (m)
	var peints := PackedInt32Array()                    # numéro du dernier objet qui a peint chaque point
	peints.resize(n * n)
	var vus := PackedInt32Array()                       # numéro de l'objet en cours qui a déjà mesuré ce point (routes)
	vus.resize(n * n)
	var dmin := PackedFloat32Array()                    # distance à l'axe de la route en cours
	dmin.resize(n * n)
	return {"n": n, "px": sx / s, "py": sy / s, "taille": s, "peints": peints, "vus": vus, "dmin": dmin, "objet": 0}


## Peint une surface (anneaux en points de carte, pair-impair : les trous restent) limitée au rectangle
## « clip » (en points), puis note la distance aux côtés de la surface des points proches de ses bords.
static func surface(carte: PackedByteArray, a: Dictionary, anneaux: Array, valeur: int, clip: Rect2) -> void:
	var n: int = a["n"]
	var peints: PackedInt32Array = a["peints"]
	a["objet"] = int(a["objet"]) + 1
	var objet: int = a["objet"]                         # numéro de cette surface
	var y0 := maxi(0, ceili(clip.position.y - 0.5))     # lignes et colonnes permises par le clip
	var y1 := mini(n - 1, ceili(clip.end.y - 0.5) - 1)
	var x0 := maxi(0, ceili(clip.position.x - 0.5))
	var x1 := mini(n - 1, ceili(clip.end.x - 0.5) - 1)
	# 1. Remplissage par lignes (centres des points), comme TRAIT.peindre_dans.
	var par_ligne := {}                                 # ligne → x des bords croisés
	for anneau: PackedVector2Array in anneaux:
		var m := anneau.size()
		for i: int in m:
			var p: Vector2 = anneau[i]
			var q: Vector2 = anneau[(i + 1) % m]
			if p.y == q.y:
				continue
			for ligne: int in range(maxi(y0, ceili(minf(p.y, q.y) - 0.5)), mini(y1, floori(maxf(p.y, q.y) - 0.5)) + 1):
				var y := ligne + 0.5
				if y < minf(p.y, q.y) or y >= maxf(p.y, q.y):
					continue                            # demi-ouvert : un sommet n'est compté qu'une fois
				if not par_ligne.has(ligne):
					par_ligne[ligne] = []
				(par_ligne[ligne] as Array).append(p.x + (q.x - p.x) * (y - p.y) / (q.y - p.y))
	for ligne: int in par_ligne:
		var xs := PackedFloat32Array(par_ligne[ligne] as Array)
		xs.sort()
		for k: int in range(0, xs.size() - 1, 2):
			for x: int in range(maxi(x0, ceili(xs[k] - 0.5)), mini(x1, floori(xs[k + 1] - 0.5)) + 1):
				var i := ligne * n + x
				carte[2 * i] = valeur
				carte[2 * i + 1] = 0                    # les bords d'en dessous sont cachés : distance remise à zéro
				peints[i] = objet
	# 2. Bande autour des côtés : distance exacte au côté le plus proche.
	var px: float = a["px"]
	var py: float = a["py"]
	for anneau: PackedVector2Array in anneaux:
		var m := anneau.size()
		for i: int in m:
			_bande(carte, a, anneau[i], anneau[(i + 1) % m], 0.0, valeur, objet, x0, x1, y0, y1, px, py)


# Points à moins de PORTEE (+ demi-largeur) d'un segment p-q (en points) : appelle la mesure pour chacun.
# Surface (demi = 0) : proximité notée tout de suite. Route (demi > 0) : distance à l'axe gardée dans dmin.
static func _bande(carte: PackedByteArray, a: Dictionary, p: Vector2, q: Vector2, demi: float, valeur: int, objet: int,
		x0: int, x1: int, y0: int, y1: int, px: float, py: float) -> void:
	var n: int = a["n"]
	var marge := demi + PORTEE                          # portée autour du segment (points moyens)
	var mx := marge / px                                # la même en colonnes et en lignes
	var my := marge / py
	var pm := Vector2(p.x * px, p.y * py)               # segment en points moyens (distances justes)
	var qm := Vector2(q.x * px, q.y * py)
	var ab := qm - pm
	var l2 := ab.length_squared()
	var ligne_debut := maxi(y0, floori(minf(p.y, q.y) - my))
	var ligne_fin := mini(y1, ceili(maxf(p.y, q.y) + my))
	var peints: PackedInt32Array = a["peints"]
	var vus: PackedInt32Array = a["vus"]
	var dmin: PackedFloat32Array = a["dmin"]
	var touches: PackedInt32Array = a.get("touches", PackedInt32Array())
	for ligne: int in range(ligne_debut, ligne_fin + 1):
		var yc := ligne + 0.5
		# Colonnes utiles : la partie du segment dont la ligne est à moins de « my », élargie de « mx ».
		var xa := minf(p.x, q.x)
		var xb := maxf(p.x, q.x)
		if absf(q.y - p.y) > 1e-6:
			var ta := clampf((yc - my - p.y) / (q.y - p.y), 0.0, 1.0)
			var tb := clampf((yc + my - p.y) / (q.y - p.y), 0.0, 1.0)
			xa = minf(p.x + (q.x - p.x) * ta, p.x + (q.x - p.x) * tb)
			xb = maxf(p.x + (q.x - p.x) * ta, p.x + (q.x - p.x) * tb)
		for x: int in range(maxi(x0, floori(xa - mx)), mini(x1, ceili(xb + mx)) + 1):
			var c := Vector2((x + 0.5) * px, yc * py)
			var t := 0.0 if l2 == 0.0 else clampf((c - pm).dot(ab) / l2, 0.0, 1.0)
			var d := (pm + ab * t).distance_to(c)        # distance au segment (points moyens)
			if d >= marge:
				continue
			var i := ligne * n + x
			if demi > 0.0:                              # route : on garde la distance à l'axe la plus courte
				if vus[i] != objet:
					vus[i] = objet
					dmin[i] = d
					touches.append(i)
				elif d < dmin[i]:
					dmin[i] = d
				continue
			if peints[i] == objet or carte[2 * i] != valeur:   # dedans, ou dehors sur une autre classe : vrai bord
				carte[2 * i + 1] = maxi(carte[2 * i + 1], coder(d))
	if demi > 0.0:
		a["touches"] = touches                          # (un PackedInt32Array lu dans un dictionnaire est une copie)


## Peint une voie (tracés en points, demi-largeur en points moyens) et note la distance à ses bords.
static func voie(carte: PackedByteArray, a: Dictionary, traces: Array, demi: float, valeur: int) -> void:
	var n: int = a["n"]
	a["objet"] = int(a["objet"]) + 1
	var objet: int = a["objet"]
	a["touches"] = PackedInt32Array()
	var px: float = a["px"]
	var py: float = a["py"]
	for trace: PackedVector2Array in traces:
		for i: int in range(trace.size() - 1):
			_bande(carte, a, trace[i], trace[i + 1], demi, valeur, objet, 0, n - 1, 0, n - 1, px, py)
	var touches: PackedInt32Array = a["touches"]
	var dmin: PackedFloat32Array = a["dmin"]
	var peints: PackedInt32Array = a["peints"]
	for i: int in touches:
		var d := dmin[i] - demi                         # < 0 dans la voie, > 0 dehors
		if d <= 0.0:
			carte[2 * i] = valeur
			carte[2 * i + 1] = coder(-d)                # sur la voie : seul son bord compte
			peints[i] = objet
		elif carte[2 * i] != valeur:
			carte[2 * i + 1] = maxi(carte[2 * i + 1], coder(d))
	a["touches"] = PackedInt32Array()


## Classes seules (un octet par point) d'une carte entrelacée.
static func classes(carte: PackedByteArray) -> PackedByteArray:
	var sortie := PackedByteArray()
	sortie.resize(carte.size() / 2)
	for i: int in sortie.size():
		sortie[i] = carte[2 * i]
	return sortie
