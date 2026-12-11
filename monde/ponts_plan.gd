# Ponts (1.73.0) : logique pure, sans nœud. Les ponts viennent d'OpenStreetMap : dans la couche « transportation »
# des tuiles vectorielles, une route, un chemin ou une voie ferrée marquée « brunnel = bridge » est un pont.
# Ici : lire les ponts d'une tuile, calculer la hauteur du tablier d'après le relief, décider de l'état du pont
# (intact ou ruiné : un trou dans le tablier, des garde-corps tombés), et fabriquer les triangles (tablier,
# garde-corps, piles). Le nœud monde/ponts.gd s'occupe de les poser et de leur donner une collision.
# Règle « là où c'est logique » : un pont n'est construit que si le relief passe au moins 1,2 m sous le tablier
# quelque part (rivière, vallon, voie en contrebas) ; sinon la route reste posée sur le sol.
extends RefCounted

const MVT := preload("res://noyau/mvt.gd")                # lecture des tuiles vectorielles
const TUILES_OSM := preload("res://noyau/tuiles_osm.gd")  # bornes des tuiles, passage en longitude / latitude
const SOL_REEL := preload("res://noyau/sol_reel.gd")      # classes des voies (largeurs)
const RUINES := preload("res://monde/ruines.gd")          # hasard fixe et état du quartier (ruines)
const CHARTE := preload("res://interface/charte.gd")      # couleurs du pont

const PAS := 4.0                                          # écart entre deux coupes du tablier (m)
const RAMPE := 6.0                                        # le tablier se prolonge sous le sol de chaque côté (m) : pas de marche
const ENFONCE := 0.45                                     # … et s'y enfonce de ça au bout (la collision du sol diffère jusqu'à 0,3 m)
const LONGUEUR_MIN := 8.0                                 # pas de pont plus court (m) : buses, caniveaux
const CREUX_MIN := 1.2                                    # le relief doit passer au moins à ça sous le tablier (m)
const EPAISSEUR := 0.55                                   # épaisseur du tablier (m)
const EPAISSEUR_RAIL := 0.8                               # (voie ferrée : poutres plus hautes)
const HAUT_GARDE := 1.05                                  # hauteur des garde-corps (m)
const ECART_PILES := 14.0                                 # écart entre deux piles (m)
const HAUT_PILE_MIN := 2.5                                # pas de pile sous un tablier à moins de ça du sol (m)
const BLOC_GARDE := 4.0                                   # les garde-corps tombent par blocs de cette longueur (m)
## Sens des faces visibles (à régler une fois d'après l'essai) : 1 ou -1.
const SENS := 1.0


## Les ponts d'une tuile décodée : [{id, classe, pts (longitude, latitude)}…]. Un pont coupé par le bord de la
## tuile est lu dans les deux tuiles (marge des tuiles) : l'id sert à ne le garder qu'une fois.
static func lire(couches: Dictionary, t: Vector2i) -> Array:
	var liste: Array = []
	if not couches.has("transportation"):
		return liste
	var c: Dictionary = couches["transportation"]
	var et: int = c["etendue"]
	for o: Dictionary in c["objets"]:
		if int(o["genre"]) != MVT.LIGNE:
			continue
		var tags: Dictionary = o["tags"]
		var classe := str(tags.get("class", ""))
		var genre_pont := str(tags.get("brunnel", ""))   # « bridge » ou « tunnel » (1.86.0)
		if (genre_pont != "bridge" and genre_pont != "tunnel") or not SOL_REEL.VOIES.has(classe):
			continue
		for trace: PackedVector2Array in (o["geometrie"] as Array):
			if trace.size() < 2:
				continue
			var pts := PackedVector2Array()
			for p: Vector2 in trace:
				pts.append(TUILES_OSM.en_lon_lat(p, t, et))
			var fin := pts[pts.size() - 1]
			liste.append({"tunnel": genre_pont == "tunnel", "id": ("t" if genre_pont == "tunnel" else "") + "%s_%d_%d_%d_%d" % [classe, roundi(pts[0].x * 20000.0), roundi(pts[0].y * 20000.0), roundi(fin.x * 20000.0), roundi(fin.y * 20000.0)], "classe": classe, "pts": pts})
	return liste


## Largeur du tablier (m) : la route plus des bordures, la voie ferrée et la passerelle à leur mesure.
static func largeur(classe: String) -> float:
	if classe == "rail" or classe == "transit":
		return 4.6
	var voie: Array = SOL_REEL.VOIES.get(classe, [5.0, 0])
	return maxf(float(voie[0]) + 1.2, 2.4)


## Un tracé (mètres) recoupé tous les PAS mètres au plus : [points, distance depuis le début de chaque point, longueur].
static func recouper(pts: PackedVector2Array) -> Array:
	var p := PackedVector2Array([pts[0]])
	var s := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var d := a.distance_to(b)
		if d < 0.01:
			continue
		var n := maxi(1, ceili(d / PAS))
		for k in range(1, n + 1):
			p.append(a.lerp(b, float(k) / n))
			s.append(total + d * float(k) / n)
		total += d
	return [p, s, total]


## Hauteur du tablier à chaque point : la droite entre le sol des deux bouts, relevée là où le sol monte plus
## haut, puis adoucie ; les deux bouts restent exactement au sol. h = hauteur du sol à chaque point.
static func tablier(h: PackedFloat32Array, s: PackedFloat32Array) -> PackedFloat32Array:
	var n := h.size()
	var longueur := maxf(s[n - 1], 0.001)
	var y := PackedFloat32Array()
	y.resize(n)
	for i in n:
		y[i] = maxf(lerpf(h[0], h[n - 1], s[i] / longueur), h[i])
	for _passe in 2:                                      # adoucit (moyenne des voisins)
		var z := y.duplicate()
		for i in range(1, n - 1):
			z[i] = 0.25 * y[i - 1] + 0.5 * y[i] + 0.25 * y[i + 1]
		y = z
	for i in n:
		y[i] = maxf(y[i], h[i])                           # jamais sous le sol
	y[0] = h[0]
	y[n - 1] = h[n - 1]
	return y


## Vrai si le pont mérite d'être construit : assez long et le relief passe assez bas sous lui.
static func utile(h: PackedFloat32Array, y: PackedFloat32Array, longueur: float) -> bool:
	if longueur < LONGUEUR_MIN:
		return false
	var creux := 0.0
	for i in h.size():
		creux = maxf(creux, y[i] - h[i])
	return creux >= CREUX_MIN


## État du pont : {degre (0 = intact), trous (liste de [début, fin] en mètres le long du pont), garde (part des
## blocs de garde-corps tombés)}. Dépend du quartier (comme les bâtiments) : quelques coins très abîmés, la
## plupart des ponts intacts. Un pont en ruine est cassé au milieu, ou à moitié emporté depuis un bout.
static func ruine(graine: int, lon: float, lat: float, classe: String, longueur: float, force := false) -> Dictionary:
	var q := RUINES.quartier(lon, lat)
	var p := 0.07
	if q < RUINES.QUARTIER_TRES:
		p = 0.6
	elif q < RUINES.QUARTIER_ABIME:
		p = 0.3
	if classe == "rail" or classe == "transit":
		p *= 1.4                                          # voies ferrées : souvent abandonnées
	elif classe == "path" or classe == "track":
		p *= 1.2
	if not force and RUINES.hasard(graine, 501) >= minf(p, 0.9):   # force : pour l'essai, tous ruinés
		return {"degre": 0.0, "trous": [], "garde": 0.0}
	var d := lerpf(0.3, 1.0, RUINES.hasard(graine, 502))
	var trous: Array = []
	if longueur >= 10.0:
		if RUINES.hasard(graine, 503) < 0.5:
			var largeur_trou := clampf(longueur * lerpf(0.2, 0.55, d), 3.5, longueur - 4.0)   # cassé au milieu
			var centre := lerpf(0.35, 0.65, RUINES.hasard(graine, 504)) * longueur
			trous.append([maxf(2.0, centre - largeur_trou * 0.5), minf(longueur - 2.0, centre + largeur_trou * 0.5)])
		else:
			var coupe := lerpf(0.3, 0.65, RUINES.hasard(graine, 505)) * longueur   # à moitié emporté
			if RUINES.hasard(graine, 506) < 0.5:
				trous.append([coupe, longueur])
			else:
				trous.append([0.0, longueur - coupe])
	return {"degre": d, "trous": trous, "garde": 0.15 + 0.5 * d}


## Vrai si la distance s (m) tombe dans un trou du tablier.
static func dans_trou(trous: Array, s: float) -> bool:
	for t: Array in trous:
		if s > float(t[0]) and s < float(t[1]):
			return true
	return false


## Triangles du pont. xz = points recoupés (mètres, repère du monde, déjà ramenés à l'origine du nœud), s = distances,
## y = hauteur du tablier, h = hauteur du sol, r = état (ruine). Rend {pos, nor, col} (3 sommets par triangle).
static func construire(xz: PackedVector2Array, s: PackedFloat32Array, y: PackedFloat32Array, h: PackedFloat32Array,
		classe: String, r: Dictionary, graine: int) -> Dictionary:
	var sortie := {"pos": PackedVector3Array(), "nor": PackedVector3Array(), "col": PackedColorArray()}
	var n := xz.size()
	var w := largeur(classe)
	var rail := classe == "rail" or classe == "transit"
	var chemin := classe == "path" or classe == "track"
	var ep := EPAISSEUR_RAIL if rail else EPAISSEUR
	var d: float = r["degre"]
	var trous: Array = r["trous"]
	var longueur := s[n - 1]
	# Coupes : prolongées de RAMPE mètres sous le sol à chaque bout.
	var cp := PackedVector2Array()
	var cs := PackedFloat32Array()
	var cy := PackedFloat32Array()
	var t0 := (xz[1] - xz[0]).normalized()
	var t1 := (xz[n - 1] - xz[n - 2]).normalized()
	cp.append(xz[0] - t0 * RAMPE)
	cs.append(-RAMPE)
	cy.append(y[0] - ENFONCE)
	for i in n:
		cp.append(xz[i])
		cs.append(s[i])
		cy.append(y[i])
	cp.append(xz[n - 1] + t1 * RAMPE)
	cs.append(longueur + RAMPE)
	cy.append(y[n - 1] - ENFONCE)
	var m := cp.size()
	var sol := PackedFloat32Array()                       # sol sous chaque coupe (les rampes : le sol du bout)
	sol.append(h[0])
	sol.append_array(h)
	sol.append(h[n - 1])
	# Normales (vers la gauche) à chaque coupe.
	var gauche := PackedVector2Array()
	for i in m:
		var a := cp[maxi(i - 1, 0)]
		var b := cp[mini(i + 1, m - 1)]
		var t := (b - a).normalized()
		gauche.append(Vector2(-t.y, t.x))
	# Couleurs.
	var c_dessus := CHARTE.PONT_BALLAST if rail else (CHARTE.PONT_PLANCHES if chemin else CHARTE.PONT_TABLIER)
	var c_flanc: Color = CHARTE.PONT_PIERRE
	var c_garde: Color = CHARTE.PONT_GARDE
	var c_pile: Color = CHARTE.PONT_PILE
	var c_fer: Color = CHARTE.PONT_RAIL
	var gravite := RUINES.hasard(graine, 510)
	for k in range(m - 1):
		var milieu := 0.5 * (cs[k] + cs[k + 1])
		if dans_trou(trous, milieu):
			continue
		var avant_vide := dans_trou(trous, cs[k] - 0.01) or dans_trou(trous, 0.5 * (cs[maxi(k - 1, 0)] + cs[k]))
		var apres_vide := dans_trou(trous, 0.5 * (cs[k + 1] + cs[mini(k + 2, m - 1)]))
		var rampe := milieu < 0.0 or milieu > longueur
		var va := (k + 1) * 7 + graine
		var nuance := 0.9 + 0.2 * RUINES.hasard(va, 520)
		var u := _vieillir(c_dessus, d, nuance)
		var f := _vieillir(c_flanc, d, nuance)
		var la := Vector3(cp[k].x, cy[k], cp[k].y) + Vector3(gauche[k].x, 0, gauche[k].y) * (w * 0.5)
		var lb := Vector3(cp[k + 1].x, cy[k + 1], cp[k + 1].y) + Vector3(gauche[k + 1].x, 0, gauche[k + 1].y) * (w * 0.5)
		var ra := Vector3(cp[k].x, cy[k], cp[k].y) - Vector3(gauche[k].x, 0, gauche[k].y) * (w * 0.5)
		var rb := Vector3(cp[k + 1].x, cy[k + 1], cp[k + 1].y) - Vector3(gauche[k + 1].x, 0, gauche[k + 1].y) * (w * 0.5)
		var bas := Vector3(0, -ep, 0)
		_quad(sortie, la, lb, rb, ra, Vector3.UP, u)                      # dessus
		_quad(sortie, ra + bas, rb + bas, lb + bas, la + bas, Vector3.DOWN, f)   # dessous
		var vers_g := Vector3(gauche[k].x, 0, gauche[k].y)
		_quad(sortie, la, lb, lb + bas, la + bas, vers_g, f)               # flanc gauche
		_quad(sortie, rb, ra, ra + bas, rb + bas, -vers_g, f)              # flanc droit
		if not rampe:
			var tg := Vector3(cp[k + 1].x - cp[k].x, 0, cp[k + 1].y - cp[k].y).normalized()
			if avant_vide:
				_quad(sortie, ra, la, la + bas, ra + bas, -tg, f)          # tranche cassée, côté début
			if apres_vide:
				_quad(sortie, lb, rb, rb + bas, lb + bas, tg, f)           # tranche cassée, côté fin
		# Voie ferrée : deux rails sur le ballast.
		if rail:
			for e: float in [-0.72, 0.72]:
				var o0 := Vector3(gauche[k].x, 0, gauche[k].y) * e
				var o1 := Vector3(gauche[k + 1].x, 0, gauche[k + 1].y) * e
				var cg := Vector3(gauche[k].x, 0, gauche[k].y) * 0.06
				var ch := Vector3(gauche[k + 1].x, 0, gauche[k + 1].y) * 0.06
				var ha := Vector3(cp[k].x, cy[k] + 0.07, cp[k].y) + o0
				var hb := Vector3(cp[k + 1].x, cy[k + 1] + 0.07, cp[k + 1].y) + o1
				_quad(sortie, ha + cg, hb + ch, hb - ch, ha - cg, Vector3.UP, _vieillir(c_fer, d, nuance))
		# Garde-corps : un petit mur par côté, par blocs (certains tombés dans une ruine).
		if rampe:
			continue
		var bloc := floori(milieu / BLOC_GARDE)
		var milieu_avant := 0.5 * (cs[maxi(k - 1, 0)] + cs[k])
		var milieu_apres := 0.5 * (cs[k + 1] + cs[mini(k + 2, m - 1)])
		var bloc_avant := floori(milieu_avant / BLOC_GARDE)
		var bloc_apres := floori(milieu_apres / BLOC_GARDE)
		for cote: float in [1.0, -1.0]:
			if _tombe(graine, bloc, cote, r):
				continue                                  # bloc tombé
			var ga := Vector3(gauche[k].x, 0, gauche[k].y) * cote
			var gb := Vector3(gauche[k + 1].x, 0, gauche[k + 1].y) * cote
			var oa := Vector3(cp[k].x, cy[k], cp[k].y) + ga * (w * 0.5)
			var ob := Vector3(cp[k + 1].x, cy[k + 1], cp[k + 1].y) + gb * (w * 0.5)
			var ia := oa - ga * 0.25
			var ib := ob - gb * 0.25
			var haut := Vector3(0, HAUT_GARDE, 0)
			var g := _vieillir(c_garde, d, nuance)
			_quad(sortie, oa + haut, ob + haut, ib + haut, ia + haut, Vector3.UP, g)   # dessus du muret
			_quad(sortie, oa, ob, ob + haut, oa + haut, ga, g)                          # face dehors
			_quad(sortie, ib, ia, ia + haut, ib + haut, -ga, g)                         # face dedans
			var tg2 := Vector3(cp[k + 1].x - cp[k].x, 0, cp[k + 1].y - cp[k].y).normalized()
			if milieu_avant < 0.0 or avant_vide or (bloc_avant != bloc and _tombe(graine, bloc_avant, cote, r)):
				_quad(sortie, ia, oa, oa + haut, ia + haut, -tg2, g)                    # bout du muret, côté début
			if milieu_apres > longueur or apres_vide or (bloc_apres != bloc and _tombe(graine, bloc_apres, cote, r)):
				_quad(sortie, ob, ib, ib + haut, ob + haut, tg2, g)                     # bout du muret, côté fin
	# Piles : sous le tablier, tous les ECART_PILES mètres, là où le sol est assez bas.
	var nb_piles := int(floor(longueur / ECART_PILES))
	for j in range(1, nb_piles + 1):
		var sp := j * longueur / float(nb_piles + 1)
		var i := clampi(roundi(float(n - 1) * sp / longueur), 1, n - 2)   # coupe la plus proche
		var haut_pile := y[i] - h[i]
		if haut_pile < HAUT_PILE_MIN:
			continue
		var tpile := (xz[mini(i + 1, n - 1)] - xz[maxi(i - 1, 0)]).normalized()
		var npile := Vector2(-tpile.y, tpile.x)
		var cassee := dans_trou(trous, s[i])
		var haut_reste := y[i] - ep
		if cassee:
			if RUINES.hasard(graine + j, 530) < 0.5:
				continue                                  # pile tombée avec le tablier
			haut_reste = h[i] + haut_pile * 0.7 * RUINES.hasard(graine + j, 531)   # moignon
		var base := h[i] - 1.0
		var vp := _vieillir(c_pile, d, 0.9 + 0.2 * RUINES.hasard(graine + j, 532))
		_boite(sortie, xz[i], tpile, npile, 0.7, w * 0.5 - 0.5, base, haut_reste, vp)
	return sortie


# Teinte d'une face : la couleur de la charte, un peu salie et verdie par la mousse dans une ruine, avec nuance.
static func _vieillir(c: Color, degre: float, nuance: float) -> Color:
	var v := c
	if degre > 0.0:
		v = c.lerp(CHARTE.RUINE_MOUSSE, 0.35 * degre).darkened(0.12 * degre)
	return Color(clampf(v.r * nuance, 0.0, 1.0), clampf(v.g * nuance, 0.0, 1.0), clampf(v.b * nuance, 0.0, 1.0), 1.0)


# Une boîte verticale : centre (x, z), demi-longueur dl le long de t, demi-largeur da le long de nn, de bas à haut.
static func _boite(sortie: Dictionary, c: Vector2, t: Vector2, nn: Vector2, dl: float, da: float, bas: float, haut: float, col: Color) -> void:
	var p: Array[Vector2] = [c + t * dl + nn * da, c + t * dl - nn * da, c - t * dl - nn * da, c - t * dl + nn * da]
	for i in 4:
		var a := p[i]
		var b := p[(i + 1) % 4]
		var dehors := Vector3(((a + b) * 0.5 - c).x, 0, ((a + b) * 0.5 - c).y).normalized()
		_quad(sortie, Vector3(a.x, bas, a.y), Vector3(b.x, bas, b.y), Vector3(b.x, haut, b.y), Vector3(a.x, haut, a.y), dehors, col)


# Un quadrilatère (deux triangles) tourné vers « vers » : les sommets sont rangés dans le bon sens, la normale est posée.
static func _quad(sortie: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, vers: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.length() < 0.5:
		n = (c - a).cross(d - a).normalized()             # premier triangle plat : on prend l'autre
	var sommets: Array[Vector3] = [a, b, c, a, c, d]
	if n.dot(vers) * SENS < 0.0:
		n = -n
		sommets = [a, c, b, a, d, c]                      # sens inverse : face visible vers « vers »
	for v: Vector3 in sommets:                            # (ajout direct : un tableau lu dans un dictionnaire est une copie)
		sortie["pos"].append(v)
		sortie["nor"].append(n if SENS > 0.0 else -n)
		sortie["col"].append(col)


# Vrai si le bloc de garde-corps (numéro, côté) est tombé : seulement dans une ruine, au hasard fixe.
static func _tombe(graine: int, bloc: int, cote: float, r: Dictionary) -> bool:
	if float(r["degre"]) <= 0.0:
		return false
	return RUINES.hasard(graine * 31 + bloc, 600 + (1 if cote > 0.0 else 0)) < float(r["garde"])
