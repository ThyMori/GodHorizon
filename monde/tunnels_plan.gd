# Tunnels (1.86.0) : logique pure, sans nœud. Un tunnel OpenStreetMap (« brunnel = tunnel ») est refait ainsi :
# la voie est un plancher qui suit la droite entre le sol des deux bouts ; là où le sol passe assez haut
# au-dessus (le « couvert »), un tube (murs et toit) est posé sous le relief, que l'on traverse par en dessous ;
# aux entrées, là où le couvert est faible, le relief est creusé en tranchée jusqu'au plancher (voir ponts.gd).
# Règle « là où c'est logique » : seulement si le relief passe au moins COUVERT_PLEIN au-dessus quelque part
# et pas plus de COUVERT_MAX (au-delà : trop profond, le filet de chute du jeu s'en mêlerait) ; sinon la route reste au sol.
extends RefCounted

const PLAN := preload("res://monde/ponts_plan.gd")        # largeur des voies, découpe des tracés
const CHARTE := preload("res://interface/charte.gd")      # couleurs

const LONGUEUR_MIN := 12.0                                # pas de tunnel plus court (m) : buses, passages
const HAUT_LIBRE := 4.4                                   # hauteur sous le toit (m)
const EPAISSEUR := 0.5                                    # épaisseur du toit (m)
const MUR := 0.45                                         # épaisseur des murs (m)
const COUVERT_TOIT := 2.5                                 # le tube existe là où le sol est au moins à ça au-dessus du plancher (m)
const COUVERT_PLEIN := 4.8                                # un tunnel doit avoir au moins ce couvert quelque part (m)
const COUVERT_CREUSE := 3.0                               # on creuse la tranchée là où le sol est à moins de ça au-dessus du plancher (m)
const COUVERT_TRAPPE := 6.0                               # le sol est percé au-dessus du tube tant qu'il est à moins de ça au-dessus du plancher (m)
const COUVERT_MAX := 14.0                                 # … et jamais plus (m)
const COUVERT_BAS := -1.5                                 # le sol ne passe jamais plus bas que ça sous le plancher (sinon : viaduc, pas tunnel)
const RAMPE := 6.0                                        # le plancher se prolonge sous le sol de chaque côté (m)
const ENFONCE := 0.45                                     # … et s'y enfonce de ça au bout
const CREUSE_SOUS := 0.3                                  # la tranchée est creusée un peu sous le plancher (m) : pas de bosse de collision
const FONDU := 3.0                                        # le flanc de la tranchée remonte sur cette largeur au-delà du plancher (m)


## Hauteur du plancher à chaque point : la droite entre le sol des deux bouts. h = hauteur naturelle du sol.
static func plancher(h: PackedFloat32Array, s: PackedFloat32Array) -> PackedFloat32Array:
	var n := h.size()
	var longueur := maxf(s[n - 1], 0.001)
	var y := PackedFloat32Array()
	y.resize(n)
	for i in n:
		y[i] = lerpf(h[0], h[n - 1], s[i] / longueur)
	return y


## Vrai si le tunnel mérite d'être construit.
static func utile(h: PackedFloat32Array, y: PackedFloat32Array, longueur: float) -> bool:
	if longueur < LONGUEUR_MIN:
		return false
	var haut := -1000.0
	var bas := 1000.0
	for i in h.size():
		haut = maxf(haut, h[i] - y[i])
		bas = minf(bas, h[i] - y[i])
	return haut >= COUVERT_PLEIN and haut <= COUVERT_MAX and bas >= COUVERT_BAS


## Pour chaque point : vrai si le tube existe là (sol assez haut au-dessus du plancher).
static func tube(h: PackedFloat32Array, y: PackedFloat32Array) -> PackedByteArray:
	var t := PackedByteArray()
	t.resize(h.size())
	for i in h.size():
		t[i] = 1 if h[i] - y[i] >= COUVERT_TOIT else 0
	return t


## Demi-largeur intérieure (m).
static func demi_largeur(classe: String) -> float:
	return PLAN.largeur(classe) * 0.5 + 0.3


## Poids de creusement d'un point à la distance d de l'axe : 1 dans le tunnel, puis décroît sur FONDU.
static func poids(d: float, demi: float) -> float:
	return clampf(1.0 - (d - demi) / FONDU, 0.0, 1.0)


## Triangles : plancher sur toute la longueur, murs et toit là où le tube existe, façades aux entrées.
## xz = points (repère du nœud), s = distances, y = plancher, h = sol, t = tube. Rend {pos, nor, col}.
static func construire(xz: PackedVector2Array, s: PackedFloat32Array, y: PackedFloat32Array, t: PackedByteArray, classe: String) -> Dictionary:
	var sortie := {"pos": PackedVector3Array(), "nor": PackedVector3Array(), "col": PackedColorArray()}
	var n := xz.size()
	var demi := demi_largeur(classe)
	# Coupes prolongées de RAMPE sous le sol à chaque bout.
	var cp := PackedVector2Array()
	var cy := PackedFloat32Array()
	var ct := PackedByteArray()
	var t0 := (xz[1] - xz[0]).normalized()
	var t1 := (xz[n - 1] - xz[n - 2]).normalized()
	cp.append(xz[0] - t0 * RAMPE)
	cy.append(y[0] - ENFONCE)
	ct.append(0)
	for i in n:
		cp.append(xz[i])
		cy.append(y[i])
		ct.append(t[i])
	cp.append(xz[n - 1] + t1 * RAMPE)
	cy.append(y[n - 1] - ENFONCE)
	ct.append(0)
	var m := cp.size()
	var gauche := PackedVector2Array()
	for i in m:
		var d := (cp[mini(i + 1, m - 1)] - cp[maxi(i - 1, 0)]).normalized()
		gauche.append(Vector2(-d.y, d.x))
	for i in range(m - 1):
		var a := i
		var b := i + 1
		# Plancher.
		var pa_g := _p(cp[a], gauche[a], demi, cy[a])
		var pa_d := _p(cp[a], gauche[a], -demi, cy[a])
		var pb_g := _p(cp[b], gauche[b], demi, cy[b])
		var pb_d := _p(cp[b], gauche[b], -demi, cy[b])
		_quad(sortie, pa_g, pb_g, pb_d, pa_d, Vector3.UP, CHARTE.TUNNEL_SOL)
		if ct[a] == 0 or ct[b] == 0:
			# Façades là où le tube commence ou finit (un côté seulement).
			if ct[a] != ct[b]:
				var c := a if ct[a] == 1 else b
				var vers := (Vector3(cp[b].x - cp[a].x, 0.0, cp[b].y - cp[a].y)) * (-1.0 if ct[a] == 1 else 1.0)
				_facade(sortie, cp[c], gauche[c], demi, cy[c], vers)
			continue
		# Murs (face intérieure, face extérieure), toit (dessous, dessus).
		for cote: float in [1.0, -1.0]:
			var d_int := demi * cote
			var d_ext := (demi + MUR) * cote
			var haut := HAUT_LIBRE + EPAISSEUR
			var i_a := _p(cp[a], gauche[a], d_int, cy[a])
			var i_b := _p(cp[b], gauche[b], d_int, cy[b])
			var e_a := _p(cp[a], gauche[a], d_ext, cy[a])
			var e_b := _p(cp[b], gauche[b], d_ext, cy[b])
			_quad(sortie, i_a, i_b, i_b + Vector3(0, HAUT_LIBRE, 0), i_a + Vector3(0, HAUT_LIBRE, 0), -Vector3(gauche[a].x, 0, gauche[a].y) * cote, CHARTE.TUNNEL_MUR)
			_quad(sortie, e_a, e_b, e_b + Vector3(0, haut, 0), e_a + Vector3(0, haut, 0), Vector3(gauche[a].x, 0, gauche[a].y) * cote, CHARTE.TUNNEL_MUR)
		var g_a := _p(cp[a], gauche[a], demi + MUR, cy[a])
		var g_b := _p(cp[b], gauche[b], demi + MUR, cy[b])
		var d_a := _p(cp[a], gauche[a], -demi - MUR, cy[a])
		var d_b := _p(cp[b], gauche[b], -demi - MUR, cy[b])
		var h1 := Vector3(0, HAUT_LIBRE, 0)
		var h2 := Vector3(0, HAUT_LIBRE + EPAISSEUR, 0)
		_quad(sortie, g_a + h1, g_b + h1, d_b + h1, d_a + h1, Vector3.DOWN, CHARTE.TUNNEL_TOIT)
		_quad(sortie, g_a + h2, g_b + h2, d_b + h2, d_a + h2, Vector3.UP, CHARTE.TUNNEL_TOIT)
	return sortie


# Point à « cote » m à gauche de l'axe, à la hauteur y.
static func _p(c: Vector2, g: Vector2, cote: float, y: float) -> Vector3:
	return Vector3(c.x + g.x * cote, y, c.y + g.y * cote)


# Façade d'entrée : l'épaisseur du toit au-dessus de l'ouverture et celle des deux murs.
static func _facade(sortie: Dictionary, c: Vector2, g: Vector2, demi: float, y: float, vers: Vector3) -> void:
	var haut := HAUT_LIBRE + EPAISSEUR
	for cote: float in [1.0, -1.0]:
		var a := _p(c, g, demi * cote, y)
		var b := _p(c, g, (demi + MUR) * cote, y)
		_quad(sortie, a, b, b + Vector3(0, haut, 0), a + Vector3(0, haut, 0), vers, CHARTE.TUNNEL_MUR)
	var l := _p(c, g, demi, y + HAUT_LIBRE)
	var r := _p(c, g, -demi, y + HAUT_LIBRE)
	_quad(sortie, l, r, r + Vector3(0, EPAISSEUR, 0), l + Vector3(0, EPAISSEUR, 0), vers, CHARTE.TUNNEL_TOIT)


# Un quadrilatère tourné vers « vers » (même règle que les ponts).
static func _quad(sortie: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, vers: Vector3, col: Color) -> void:
	PLAN._quad(sortie, a, b, c, d, vers, col)
