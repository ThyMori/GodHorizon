# Fabrique les lampadaires d'un morceau de terrain, le long des rues et des routes en ville
# (OpenStreetMap, occupation.rues_dans). Trois sortes, selon le quartier (même règle que les maisons) :
# - lampadaire moderne : mât gris de 7 à 9 m, crosse et tête au-dessus de la chaussée ;
# - lanterne à l'ancienne : mât noir de 3,6 m et lanterne vitrée, dans les vieux centres ;
# - lampadaire abandonné : mât penché, lampe éteinte ou qui clignote, près des zones commerciales.
# Tout le morceau tient dans un seul maillage à deux surfaces : le métal (0) et les lampes (1).
# Les lampes brillent la nuit (shaders/lampadaire.gdshader) ; les vraies lumières (OmniLight3D)
# sont posées par eclairage.gd sur les lampes les plus proches du joueur.
extends RefCounted

const OCC := preload("res://scripts/occupation.gd")   # numéros des sols, largeur des rues
const ECART_RUE := 28.0            # mètres entre deux lampadaires d'une rue (alternés d'un côté à l'autre)
const ECART_ROUTE := 34.0          # sur les grands axes
const GRIS := Color(0.34, 0.35, 0.36)       # mât moderne en acier peint
const NOIR := Color(0.07, 0.07, 0.07)       # fonte noire des lanternes
const ROUILLE := Color(0.32, 0.20, 0.13)    # mât rouillé (abandonné)
const LUMIERE_RUE := Color(1.0, 0.78, 0.52)         # lampe moderne : blanc chaud
const LUMIERE_LANTERNE := Color(1.0, 0.62, 0.30)    # lanterne : jaune orangé, comme une flamme

## Lumières du dernier morceau construit : [[position, couleur, groupe], …] ; groupe 0 = fixe,
## 1 ou 2 = clignote (deux groupes, au rythme réglé par eclairage.gd). Les lampes éteintes n'y sont pas.
var lumieres := []

var _metal := SurfaceTool.new()    # mâts, crosses, toits des lanternes
var _verre := SurfaceTool.new()    # lampes (brillent la nuit)
var _t := Transform3D.IDENTITY     # placement du lampadaire en cours (pied au sol, penché ou non)


## Construit les lampadaires du morceau dont le coin nord-ouest est (x0, z0) et le côté « taille ».
## rues : occupation.rues_dans ; reperes : occupation.reperes_dans ; hauteur_sol(x, z) et classe(x, z)
## viennent du terrain et de l'occupation. Matières fournies par eclairage.gd. null s'il n'y en a aucun.
## « pilote » (le terrain) : on lui rend la main de temps en temps (await pilote.souffler()).
func construire(rues: Array, reperes: Array, x0: float, z0: float, taille: float, hauteur_sol: Callable,
		classe: Callable, matiere_metal: Material, matiere_lampe: Material, pilote = null) -> ArrayMesh:
	lumieres = []
	_metal.clear()
	_verre.clear()
	_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	_verre.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nombre := 0
	for r in rues:
		nombre += _le_long(r[0], r[1], r[2], reperes, x0, z0, taille, hauteur_sol, classe)
		if pilote != null:
			await pilote.souffler()                        # l'image est pleine : on reprend à la suivante
	if nombre == 0:
		return null
	var maillage := ArrayMesh.new()
	_metal.set_material(matiere_metal)
	_metal.commit(maillage)                                # surface 0 : métal
	_verre.set_material(matiere_lampe)
	_verre.commit(maillage)                                # surface 1 : lampes
	return maillage


# Pose les lampadaires d'une rue, tous les ECART mètres depuis son début, alternés d'un côté à l'autre.
# Seuls ceux dont le pied tombe dans le morceau sont gardés (chaque morceau fait les siens).
# Renvoie le nombre de lampadaires posés.
func _le_long(trace: PackedVector2Array, largeur: float, numero: int, reperes: Array, x0: float, z0: float,
		taille: float, hauteur_sol: Callable, classe: Callable) -> int:
	var rue := is_equal_approx(largeur, OCC.LARGEUR_RUE)   # rue de quartier : en ville par nature
	var ecart := ECART_RUE if largeur <= 7.0 else ECART_ROUTE
	var hasard := RandomNumberGenerator.new()
	hasard.seed = numero                                   # mêmes lampadaires à chaque passage
	var prochain := hasard.randf_range(4.0, ecart)         # distance du premier lampadaire depuis le début
	var parcouru := 0.0
	var cote := 1.0 if hasard.randf() < 0.5 else -1.0      # côté du premier lampadaire
	var poses := 0
	for i in trace.size() - 1:
		var a := trace[i]
		var b := trace[i + 1]
		var longueur := a.distance_to(b)
		if longueur < 0.01:
			continue
		var sens := (b - a) / longueur                         # direction de la rue
		while prochain <= parcouru + longueur:
			var p := a + sens * (prochain - parcouru)          # point sur l'axe de la rue
			prochain += ecart
			cote = -cote                                       # le suivant sera en face
			var tirage := hasard.randf()                       # tiré même si on ne pose rien : suite stable
			var vers_rue := Vector2(-sens.y, sens.x) * -cote    # du lampadaire vers la chaussée
			var pied := p - vers_rue * (largeur * 0.5 + (1.3 if rue else 0.9))   # sur le trottoir ou le bas-côté
			if pied.x < x0 or pied.x >= x0 + taille or pied.y < z0 or pied.y >= z0 + taille:
				continue                                       # appartient à un autre morceau
			var ici: int = classe.call(pied.x, pied.y)
			if ici == OCC.BATI or ici == OCC.EAU or ici == OCC.INCONNU:
				continue                                       # dans une maison, dans l'eau, ou sol inconnu
			if not rue:                                        # grande route ou route de campagne : en ville seulement
				var derriere: int = classe.call(pied.x - vers_rue.x * 8.0, pied.y - vers_rue.y * 8.0)
				if not (ici in [OCC.VILLE, OCC.TROTTOIR, OCC.PARC] or derriere in [OCC.VILLE, OCC.BATI]):
					continue
			_poser(pied, vers_rue, largeur, tirage, _quartier(pied, reperes), hasard, hauteur_sol)
			poses += 1
		parcouru += longueur
	return poses


# Quartier d'un point : [proximité d'un vieux centre, proximité d'une zone commerciale] (0 à 1),
# avec les mêmes distances que le vieillissement des maisons (batiments._vieillir).
func _quartier(p: Vector2, reperes: Array) -> Vector2:
	var q := Vector2.ZERO
	for r in reperes:
		var d: float = p.distance_to(r[0])
		if r[1] == 0:
			q.x = maxf(q.x, 1.0 - smoothstep(60.0, 260.0, d))
		else:
			q.y = maxf(q.y, 1.0 - smoothstep(40.0, 200.0, d))
	return q


# Un lampadaire : lanterne dans les vieux centres, abandonné près des zones commerciales, moderne ailleurs.
func _poser(pied: Vector2, vers_rue: Vector2, largeur: float, tirage: float, quartier: Vector2,
		hasard: RandomNumberGenerator, hauteur_sol: Callable) -> void:
	var y: float = hauteur_sol.call(pied.x, pied.y) - 0.3   # enfoncé un peu (pentes)
	var cap := atan2(vers_rue.x, vers_rue.y)                # rotation pour que +z local pointe vers la rue
	var base := Basis(Vector3.UP, cap)
	var p_lanterne := 0.08 + 0.7 * quartier.x               # loin de tout : quelques lanternes quand même
	var p_abandon := 0.06 + 0.6 * quartier.y
	if tirage < p_lanterne:
		_t = Transform3D(base, Vector3(pied.x, y, pied.y))
		_lanterne()
		return
	var abandonne := tirage < p_lanterne + p_abandon
	if abandonne:                                           # mât penché au hasard (choc, sol affaissé)
		var axe := Vector3(hasard.randf_range(-1, 1), 0, hasard.randf_range(-1, 1)).normalized()
		base = Basis(axe, deg_to_rad(hasard.randf_range(2.0, 11.0))) * base
	_t = Transform3D(base, Vector3(pied.x, y, pied.y))
	var etat := 0                                           # 0 fixe, 1 ou 2 clignote, -1 éteint
	if abandonne:
		var t := hasard.randf()
		etat = -1 if t < 0.55 else (1 if t < 0.75 else (2 if t < 0.9 else 0))
	_moderne(8.6 if largeur > 7.0 else 7.0, ROUILLE if abandonne else GRIS, etat)


# Lampadaire moderne : mât conique, crosse vers la rue, tête plate avec la lampe dessous.
func _moderne(haut: float, teinte: Color, etat: int) -> void:
	_cylindre(_metal, Vector3(0, 0, 0), Vector3(0, haut, 0), 0.10, 0.06, 8, teinte)   # mât (enfoncé de 30 cm)
	var bout := Vector3(0, haut + 0.25, 1.5)                # bout de la crosse, au-dessus de la chaussée
	_cylindre(_metal, Vector3(0, haut - 0.05, 0), bout, 0.05, 0.04, 6, teinte)        # crosse qui monte un peu
	_pave(_metal, bout + Vector3(0, 0, 0.25), Vector3(0.16, 0.06, 0.38), teinte)      # tête
	var lampe := bout + Vector3(0, -0.075, 0.25)
	var mode: float = [1.0, 0.66, 0.33][etat] if etat >= 0 else 0.0   # alpha : fixe, groupe 1, groupe 2, éteint
	var c := LUMIERE_RUE
	c.a = mode
	_pave(_verre, lampe, Vector3(0.12, 0.018, 0.32), c)    # vitre sous la tête
	if etat >= 0:
		lumieres.append([_t * (lampe + Vector3(0, -0.25, 0)), LUMIERE_RUE, etat])


# Lanterne à l'ancienne : socle, mât fin, lanterne vitrée évasée vers le haut, chapeau pointu.
func _lanterne() -> void:
	_cylindre(_metal, Vector3(0, 0, 0), Vector3(0, 0.9, 0), 0.17, 0.12, 8, NOIR)     # socle (dont 30 cm sous terre)
	_cylindre(_metal, Vector3(0, 0.9, 0), Vector3(0, 3.6, 0), 0.06, 0.045, 8, NOIR)   # mât
	_cylindre(_metal, Vector3(0, 3.6, 0), Vector3(0, 3.7, 0), 0.16, 0.16, 4, NOIR)    # support de la lanterne
	var c := LUMIERE_LANTERNE
	c.a = 1.0
	_cylindre(_verre, Vector3(0, 3.7, 0), Vector3(0, 4.2, 0), 0.13, 0.2, 4, c)        # vitres
	_cylindre(_metal, Vector3(0, 4.2, 0), Vector3(0, 4.48, 0), 0.26, 0.0, 4, NOIR)    # chapeau
	_cylindre(_metal, Vector3(0, 4.45, 0), Vector3(0, 4.6, 0), 0.02, 0.02, 4, NOIR)   # pointe
	lumieres.append([_t * Vector3(0, 3.95, 0), LUMIERE_LANTERNE, 0])


# Tronc de cône de a à b (rayons r0 en a et r1 en b), à « cotes » faces, avec un couvercle en haut.
func _cylindre(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, cotes: int, couleur: Color) -> void:
	var axe := (b - a).normalized()
	var u := axe.cross(Vector3.FORWARD if absf(axe.z) < 0.9 else Vector3.RIGHT).normalized()   # perpendiculaire à l'axe
	var v := axe.cross(u)
	var decale := PI / cotes                                # faces tournées pour qu'un carré soit bien droit
	for i in cotes:
		var t0 := TAU * i / cotes + decale
		var t1 := TAU * (i + 1) / cotes + decale
		var d0 := u * cos(t0) + v * sin(t0)                 # direction d'un bord de la face
		var d1 := u * cos(t1) + v * sin(t1)
		var n := (d0 + d1).normalized()                     # normale de la face (faces plates)
		_triangle(st, a + d0 * r0, b + d0 * r1, b + d1 * r1, n, couleur)
		_triangle(st, a + d0 * r0, b + d1 * r1, a + d1 * r0, n, couleur)
		if r1 > 0.0:
			_triangle(st, b, b + d1 * r1, b + d0 * r1, axe, couleur)   # couvercle
		if r0 > 0.0 and st == _verre:
			_triangle(st, a, a + d0 * r0, a + d1 * r0, -axe, couleur)  # fond de la lanterne (vu d'en dessous)


# Pavé centré en c, de demi-côtés d (dans le repère du lampadaire).
func _pave(st: SurfaceTool, c: Vector3, d: Vector3, couleur: Color) -> void:
	for axe in 3:
		for signe in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axe] = signe                                  # normale de cette face
			var u := Vector3.ZERO
			u[(axe + 1) % 3] = d[(axe + 1) % 3]
			var v := Vector3.ZERO
			v[(axe + 2) % 3] = d[(axe + 2) % 3]
			var centre := c + n * d[axe]
			var p0 := centre - u - v
			var p1 := centre + u - v
			var p2 := centre + u + v
			var p3 := centre - u + v
			if signe > 0.0:
				_triangle(st, p0, p2, p1, n, couleur)
				_triangle(st, p0, p3, p2, n, couleur)
			else:
				_triangle(st, p0, p1, p2, n, couleur)
				_triangle(st, p0, p2, p3, n, couleur)


# Un triangle placé par _t, tourné vers sa normale n (l'ordre des sommets est corrigé si besoin).
func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, couleur: Color) -> void:
	var nm := (_t.basis * n).normalized()                   # normale dans le monde
	var pa := _t * a
	var pb := _t * b
	var pc := _t * c
	if (pb - pa).cross(pc - pa).dot(nm) > 0.0:
		var e := pb                                         # Godot dessine les faces dans le sens des aiguilles d'une montre
		pb = pc
		pc = e
	for p in [pa, pb, pc]:
		st.set_color(couleur)
		st.set_normal(nm)
		st.add_vertex(p)
