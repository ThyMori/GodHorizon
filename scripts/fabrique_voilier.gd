# Fabrique le maillage du voilier à partir de son plan de formes (plan_voilier.gd) :
# coque, pont en teck, liston, rouf et timonerie, cockpit, safran et barre franche, mâts, gréement,
# filières, chaîne de mouillage. Deux maillages : « solide » (on marche dessus : il sert aussi
# aux collisions) et « fin » (câbles, hublots, barre… : dessinés seulement).
# La couleur (sRGB) est dans les sommets ; l'alpha donne la matière (couche) lue par voilier.gdshader.
extends RefCounted

const PLAN := preload("res://scripts/plan_voilier.gd")
const FORMES := preload("res://scripts/formes.gd")
const INTERIEUR := preload("res://scripts/interieur_voilier.gd")

# Matières (alpha de la couleur des sommets, voir voilier.gdshader).
const COQUE := 0.0        # acier peint de la coque (bande de flottaison et antifouling selon la hauteur)
const PONT := 0.1         # lattes de teck du pont
const BOIS := 0.2         # bois verni (hiloires, barre, bancs)
const PEINTURE := 0.3     # acier peint des superstructures
const METAL := 0.4        # inox, aluminium
const TOILE := 0.5        # taud de voile, voile enroulée
const NOIR := 0.6         # caoutchouc, chaîne
const VERRE := 0.7        # vitres et hublots
const BRONZE := 0.8       # cerclages des hublots
const JOUR := 0.9         # vitre vue de l'intérieur : laisse voir la lumière du jour (lumineuse)
const AMPOULE := 1.0      # ampoule des lampes de la cabine (allumée la nuit)

# Couleurs choisies (sRGB) : coque rouge sombre façon Joshua, pont de teck grisé par le sel.
const ROUGE_COQUE := Color(0.46, 0.10, 0.07)
const TECK_GRIS := Color(0.60, 0.55, 0.47)
const TECK_VERNI := Color(0.50, 0.29, 0.13)
const CREME := Color(0.86, 0.83, 0.74)
const SABLE := Color(0.72, 0.70, 0.63)
const ALU := Color(0.78, 0.79, 0.78)
const INOX := Color(0.66, 0.67, 0.66)
const TAUD := Color(0.50, 0.38, 0.25)       # taud en toile tannée (rustique)
const VOILE := Color(0.84, 0.81, 0.72)
const SOMBRE := Color(0.10, 0.10, 0.10)
const VITRE := Color(0.06, 0.08, 0.09)
const LAITON := Color(0.62, 0.45, 0.22)

## Surfaces portantes (avec collisions).
var solide := FORMES.new()
## Détails sans collision.
var fin := FORMES.new()
## Filières : pour chaque travée, [pied avant, pied arrière] (pour des barrières de collision).
var filieres: Array = []


## Construit tout ; renvoie {"solide": ArrayMesh, "fin": ArrayMesh}.
func fabriquer() -> Dictionary:
	solide.commencer()
	fin.commencer()
	_coque()
	_pont()
	_liston()
	_rouf()
	_cockpit()
	_safran_et_barre()
	_mats()
	_greement()
	_filieres()
	_mouillage()
	INTERIEUR.new().fabriquer(self)                       # aménagement intérieur (étape 2)
	var m_solide := ArrayMesh.new()
	solide.ajouter_a(m_solide, null)
	var m_fin := ArrayMesh.new()
	fin.ajouter_a(m_fin, null)
	return {"solide": m_solide, "fin": m_fin}


# Couleur + matière (dans l'alpha).
static func _c(rgb: Color, couche: float) -> Color:
	return Color(rgb.r, rgb.g, rgb.b, couche)


# Quadrilatère dont la normale est tournée du côté de « vers » (sens des sommets indifférent).
func _quad(f: RefCounted, a: Vector3, b: Vector3, c: Vector3, d: Vector3, vers: Vector3, couleur: Color) -> void:
	var n := (c - a).cross(d - b)
	if n.length() < 1e-7:
		return                                             # quadrilatère plat (deux coupes confondues)
	n = n.normalized()
	if n.dot(vers) < 0.0:
		n = -n
	f.quad(a, b, c, d, n, couleur)


# Points de la coupe placés à la position z, côté « cote » (1 = tribord, -1 = bâbord).
static func _point(p: Vector2, z: float, cote: float) -> Vector3:
	return Vector3(p.x * cote, p.y, z)


# --- Coque ---------------------------------------------------------------------------------------

# Places (s) des coupes de la coque : régulières, plus deux au bord de fuite de la quille.
func _stations_coque() -> PackedFloat32Array:
	var liste := PackedFloat32Array()
	for i in 97:
		liste.append(float(i) / 96.0)
	liste.append(PLAN.S_FIN_COCKPIT)
	liste.append(PLAN.S_FIN_COCKPIT + 0.003)
	liste.sort()
	return liste


func _coque() -> void:
	var nb := 22                                           # points d'une demi-coupe (sans la quille)
	var ss := _stations_coque()
	var coupes: Array[PackedVector2Array] = []
	for s: float in ss:
		coupes.append(PLAN.coupe(s, nb))
	var m := nb + 2                                        # points par coupe, quille comprise
	var couleur := _c(ROUGE_COQUE, COQUE)
	for cote: float in [-1.0, 1.0]:
		# Points et normales lissées de toute la grille.
		var pts: Array[PackedVector3Array] = []
		for i in ss.size():
			var rang := PackedVector3Array()
			for j in m:
				rang.append(_point(coupes[i][j], PLAN.z_de(ss[i]), cote))
			pts.append(rang)
		var nors: Array[PackedVector3Array] = []
		for i in ss.size():
			var rang := PackedVector3Array()
			for j in m:
				rang.append(_normale_coque(pts, i, j, cote))
			nors.append(rang)
		for i in ss.size() - 1:
			for j in m - 1:
				var a := pts[i][j]
				var b := pts[i + 1][j]
				var c := pts[i + 1][j + 1]
				var d := pts[i][j + 1]
				if (b - a).cross(d - a).length() > 1e-8:
					solide.triangle_lisse(a, b, d, nors[i][j], nors[i + 1][j], nors[i][j + 1], couleur)
				if (c - b).cross(d - b).length() > 1e-8:
					solide.triangle_lisse(b, c, d, nors[i + 1][j], nors[i + 1][j + 1], nors[i][j + 1], couleur)


# Normale d'un point de la coque, d'après ses voisins, tournée vers l'extérieur.
func _normale_coque(pts: Array[PackedVector3Array], i: int, j: int, cote: float) -> Vector3:
	var p := pts[i][j]
	var long := pts[mini(i + 1, pts.size() - 1)][j] - pts[maxi(i - 1, 0)][j]    # le long de la coque
	var tour := pts[i][mini(j + 1, pts[i].size() - 1)] - pts[i][maxi(j - 1, 0)]  # le long de la coupe
	var n := long.cross(tour)
	# Direction « dehors » approchée : loin de l'axe et vers le bas, vers la pointe aux extrémités.
	var dehors := Vector3(cote * maxf(absf(p.x), 0.05), (p.y - 0.4) * 0.5, signf(p.z) * maxf(0.0, absf(p.z) - 5.0))
	if n.length() < 1e-6:
		return dehors.normalized() if dehors.length() > 1e-6 else Vector3(0, 0, signf(p.z))
	n = n.normalized()
	return -n if n.dot(dehors) < 0.0 else n


# --- Pont ----------------------------------------------------------------------------------------

func _pont() -> void:
	var lignes: Array[Vector2] = []                        # (s, demi-largeur du trou) de chaque rangée
	for i in 97:
		var s := float(i) / 96.0
		lignes.append(Vector2(s, PLAN.trou_pont(s, true)))
	for limite: float in [PLAN.S_ROUF, PLAN.S_FIN_ROUF, PLAN.S_COCKPIT, PLAN.S_FIN_COCKPIT]:
		lignes.append(Vector2(limite - 1e-6, PLAN.trou_pont(limite, false)))   # juste avant la limite
		lignes.append(Vector2(limite, PLAN.trou_pont(limite, true)))           # juste après
	lignes.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var nk := 8                                            # lattes de points en travers, par bord
	var couleur := _c(TECK_GRIS, PONT)
	for cote: float in [-1.0, 1.0]:
		for i in lignes.size() - 1:
			var r0 := _rangee_pont(lignes[i].x, lignes[i].y, nk, cote)
			var r1 := _rangee_pont(lignes[i + 1].x, lignes[i + 1].y, nk, cote)
			for k in nk:
				_quad(solide, r0[k], r1[k], r1[k + 1], r0[k + 1], Vector3.UP, couleur)


# Une rangée de points du pont, du bord du trou (x = w) jusqu'au livet.
func _rangee_pont(s: float, w: float, nk: int, cote: float) -> PackedVector3Array:
	var b := PLAN.demi_largeur(s)
	var z := PLAN.z_de(clampf(s, 0.0, 1.0))
	var rang := PackedVector3Array()
	for k in nk + 1:
		var x := w + (b - w) * float(k) / float(nk)
		rang.append(Vector3(x * cote, PLAN.pont(x, s), z))
	return rang


# --- Lofts : profils (x, y) posés à des z successifs, reliés par des faces planes -------------

# « profils » : un profil par place s ; « centre » : un point (x, y) dans la matière (ou dans le vide si
# vers_centre) qui oriente les faces ; « couleurs » : une couleur par segment du profil.
func _lofter(f: RefCounted, ss: PackedFloat32Array, profils: Array[PackedVector2Array], centres: PackedVector2Array,
		couleurs: Array[Color], vers_centre: bool) -> void:
	for i in ss.size() - 1:
		var z0 := PLAN.z_de(ss[i])
		var z1 := PLAN.z_de(ss[i + 1])
		for j in profils[i].size() - 1:
			var a := Vector3(profils[i][j].x, profils[i][j].y, z0)
			var b := Vector3(profils[i + 1][j].x, profils[i + 1][j].y, z1)
			var c := Vector3(profils[i + 1][j + 1].x, profils[i + 1][j + 1].y, z1)
			var d := Vector3(profils[i][j + 1].x, profils[i][j + 1].y, z0)
			var milieu := (a + b + c + d) * 0.25
			var centre := centres[i].lerp(centres[i + 1], 0.5)
			var vers := Vector3(milieu.x - centre.x, milieu.y - centre.y, 0.0)
			if vers_centre:
				vers = -vers
			_quad(f, a, b, c, d, vers, couleurs[mini(j, couleurs.size() - 1)])


# Face plane qui ferme un profil (polygone) à la place s, tournée vers +z (arriere = vrai) ou -z.
func _fermer(f: RefCounted, profil: PackedVector2Array, s: float, arriere: bool, couleur: Color) -> void:
	var z := PLAN.z_de(s)
	var indices := Geometry2D.triangulate_polygon(profil)
	var n := Vector3(0, 0, 1.0 if arriere else -1.0)
	for t in range(0, indices.size(), 3):
		var a := profil[indices[t]]
		var b := profil[indices[t + 1]]
		var c := profil[indices[t + 2]]
		f.triangle(Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), n, couleur)


# Places régulières entre deux s, avec des places imposées en plus.
static func _places(debut: float, fin_: float, pas: int, en_plus: Array[float]) -> PackedFloat32Array:
	var liste := PackedFloat32Array()
	for i in pas + 1:
		liste.append(lerpf(debut, fin_, float(i) / float(pas)))
	for s: float in en_plus:
		if s > debut and s < fin_:
			liste.append(s)
	liste.sort()
	return liste


# --- Liston (pavois bas en teck le long du livet) -----------------------------------------------

func _liston() -> void:
	var ss := _places(0.0, 1.0, 96, [])
	var couleur := _c(TECK_VERNI, BOIS)
	for cote: float in [-1.0, 1.0]:
		var profils: Array[PackedVector2Array] = []
		var centres := PackedVector2Array()
		for s: float in ss:
			var b := PLAN.demi_largeur(s)
			var f := PLAN.franc_bord(s)
			var dedans := maxf(b - 0.05, 0.0)
			profils.append(PackedVector2Array([Vector2(b * cote, f - 0.02), Vector2(b * cote, f + 0.08),
				Vector2(dedans * cote, f + 0.08), Vector2(dedans * cote, PLAN.pont(dedans, s))]))
			centres.append(Vector2((b - 0.025) * cote, f + 0.03))
		_lofter(solide, ss, profils, centres, [couleur], false)


# --- Rouf et timonerie -------------------------------------------------------------------------

# Profil du rouf en s : du pont bâbord au pont tribord en passant par le toit bombé.
# Les points du toit tombent aux bords de l'ouverture du capot (x = ± DEMI_DESCENTE) : 11 points en tout.
func _profil_rouf(s: float) -> PackedVector2Array:
	var w := PLAN.demi_rouf(s)
	var yd := PLAN.pont(w, s)
	var ws := w - 0.07                                       # côtés légèrement rentrés
	var d := PLAN.DEMI_DESCENTE
	var profil := PackedVector2Array([Vector2(-w, yd)])
	for x: float in [-ws, -0.7 * ws, -d, -d * 0.5, 0.0, d * 0.5, d, 0.7 * ws, ws]:
		profil.append(Vector2(x, _toit(x, s)))             # toit bombé de 6 cm
	profil.append(Vector2(w, yd))
	return profil


# Hauteur du toit du rouf en (x, s).
func _toit(x: float, s: float) -> float:
	var ws := PLAN.demi_rouf(s) - 0.07
	var u := clampf(x / ws, -1.0, 1.0)
	return PLAN.pont(0.0, s) + PLAN.haut_rouf(s) - 0.06 * u * u


func _rouf() -> void:
	var s_capot := PLAN.S_FIN_ROUF - PLAN.LONG_CAPOT / PLAN.LONGUEUR    # avant de l'ouverture du capot
	var ss := _places(PLAN.S_ROUF, PLAN.S_FIN_ROUF, 30, [PLAN.S_ROUF + 0.015, PLAN.S_PARE_BRISE, PLAN.S_TIMONERIE, s_capot])
	var cote := _c(CREME, PEINTURE)
	var toit := _c(SABLE, PEINTURE)
	# Avant de l'ouverture : profil entier ; ensuite : deux moitiés (l'ouverture du capot au milieu du toit).
	var avant := PackedFloat32Array()
	var apres := PackedFloat32Array()
	for s: float in ss:
		if s <= s_capot + 1e-6:
			avant.append(s)
		if s >= s_capot - 1e-6:
			apres.append(s)
	var profils: Array[PackedVector2Array] = []
	var centres := PackedVector2Array()
	for s: float in avant:
		profils.append(_profil_rouf(s))
		centres.append(Vector2(0.0, PLAN.pont(0.0, s) + 0.2))
	var couleurs: Array[Color] = [cote, toit, toit, toit, toit, toit, toit, toit, toit, cote]
	_lofter(solide, avant, profils, centres, couleurs, false)
	_fermer(solide, profils[0], avant[0], false, cote)                  # petite face avant
	for c: float in [-1.0, 1.0]:
		var moities: Array[PackedVector2Array] = []
		var cm := PackedVector2Array()
		for s: float in apres:
			var pr := _profil_rouf(s)
			var m := PackedVector2Array()
			for k in 4:
				m.append(pr[k] if c < 0.0 else pr[10 - k])          # bord du pont → bord de l'ouverture
			moities.append(m)
			cm.append(Vector2(0.0, PLAN.pont(0.0, s) + 0.2))
		_lofter(solide, apres, moities, cm, [cote, toit, toit], false)
	# Ouverture du capot : petites hiloires de chaque côté et à l'avant, sur lesquelles glisse le capot.
	var bois := _c(TECK_VERNI, BOIS)
	var d := PLAN.DEMI_DESCENTE
	var zc := PLAN.z_de(s_capot)
	var zf := PLAN.z_de(PLAN.S_FIN_ROUF)
	for c: float in [-1.0, 1.0]:
		var y0 := _toit(d, PLAN.S_FIN_ROUF)
		solide.pave(Vector3((d + 0.02) * c, y0 + 0.02, (zc + zf) * 0.5 - 0.4), Vector3(0.02, 0.035, (zf - zc) * 0.5 + 0.4), bois)
	solide.pave(Vector3(0.0, _toit(0.0, s_capot) + 0.02, zc - 0.02), Vector3(d + 0.04, 0.035, 0.02), bois)
	# Face arrière de la timonerie, ouverte pour la descente : deux côtés et un seuil à enjamber.
	var sf := PLAN.S_FIN_ROUF
	var pr := _profil_rouf(sf)
	var gauche := PackedVector2Array([pr[0], pr[1], pr[2], pr[3], Vector2(-d, PLAN.pont(d, sf))])
	var droite := PackedVector2Array([Vector2(d, PLAN.pont(d, sf)), pr[7], pr[8], pr[9], pr[10]])
	_fermer(solide, gauche, sf, true, cote)
	_fermer(solide, droite, sf, true, cote)
	var yd := PLAN.pont(0.0, sf)
	solide.pave(Vector3(0.0, yd + PLAN.SEUIL * 0.5, zf - 0.03), Vector3(d, PLAN.SEUIL * 0.5, 0.06), bois)   # seuil
	# Rails du capot sur le toit (il glisse vers l'avant pour ouvrir).
	for c: float in [-1.0, 1.0]:
		var y1 := _toit(d + 0.06, sf)
		fin.pave(Vector3((d + 0.07) * c, y1 + 0.015, zc - 0.35), Vector3(0.015, 0.02, 0.4), bois)
	# Hublots ronds cerclés de laiton sur les côtés du rouf bas.
	for s: float in [0.335, 0.375, 0.415, 0.455]:
		for c: float in [-1.0, 1.0]:
			_hublot(s, c)
	# Vitres de la timonerie : deux par côté, et trois au pare-brise.
	for c: float in [-1.0, 1.0]:
		for paire: Vector2 in [Vector2(0.536, 0.562), Vector2(0.568, 0.594)]:
			_vitre_cote(paire.x, paire.y, c)
	for bornes: Vector2 in [Vector2(-0.85, -0.32), Vector2(-0.26, 0.26), Vector2(0.32, 0.85)]:
		_vitre_pare_brise(bornes.x, bornes.y)


# Point du flanc du rouf en s, à la part « a » de la hauteur (0 = pont, 1 = toit), côté c, et sa normale.
func _flanc(s: float, a: float, c: float) -> Array:
	var w := PLAN.demi_rouf(s)
	var bas := Vector2(w, PLAN.pont(w, s))
	var haut := Vector2(w - 0.07, PLAN.pont(0.0, s) + PLAN.haut_rouf(s) - 0.06)
	var p := bas.lerp(haut, a)
	var t := haut - bas
	var n := Vector2(t.y, -t.x).normalized()               # perpendiculaire au flanc, vers l'extérieur
	return [Vector3(p.x * c, p.y, PLAN.z_de(s)), Vector3(n.x * c, n.y, 0.0)]


func _hublot(s: float, c: float) -> void:
	var lieu: Array = _flanc(s, 0.5, c)
	var p: Vector3 = lieu[0]
	var n: Vector3 = lieu[1]
	fin.cylindre(p - n * 0.01, p + n * 0.022, 0.095, 0.095, 16, _c(LAITON, BRONZE))   # cerclage
	fin.cylindre(p, p + n * 0.03, 0.072, 0.072, 16, _c(VITRE, VERRE))                 # verre
	fin.cylindre(p - n * 0.03, p - n * 0.012, 0.085, 0.085, 16, _c(LAITON, BRONZE), true)   # cerclage intérieur
	fin.cylindre(p - n * 0.034, p - n * 0.03, 0.07, 0.07, 16, _c(Color.WHITE, JOUR), true)   # le jour vu de dedans


func _vitre_cote(s0: float, s1: float, c: float) -> void:
	var a0: Array = _flanc(s0, 0.45, c)
	var a1: Array = _flanc(s1, 0.45, c)
	var b1: Array = _flanc(s1, 0.85, c)
	var b0: Array = _flanc(s0, 0.85, c)
	var n: Vector3 = a0[1]
	var e := n * 0.012                                     # posée un peu en avant du flanc
	_quad(fin, a0[0] + e, a1[0] + e, b1[0] + e, b0[0] + e, n, _c(VITRE, VERRE))
	_quad(fin, a0[0] - e, a1[0] - e, b1[0] - e, b0[0] - e, -n, _c(Color.WHITE, JOUR))   # le jour vu de dedans


func _vitre_pare_brise(x0: float, x1: float) -> void:
	var d := PLAN.S_TIMONERIE - PLAN.S_PARE_BRISE
	var s0 := PLAN.S_PARE_BRISE + d * 0.12
	var s1 := PLAN.S_TIMONERIE - d * 0.12
	var e := Vector3(0.0, 0.012, -0.012)                   # un peu devant le pare-brise
	var a := Vector3(x0, _toit(x0, s0), PLAN.z_de(s0)) + e
	var b := Vector3(x1, _toit(x1, s0), PLAN.z_de(s0)) + e
	var c := Vector3(x1, _toit(x1, s1), PLAN.z_de(s1)) + e
	var dd := Vector3(x0, _toit(x0, s1), PLAN.z_de(s1)) + e
	_quad(fin, a, b, c, dd, Vector3(0, 1, -1), _c(VITRE, VERRE))
	_quad(fin, a - e * 2.5, b - e * 2.5, c - e * 2.5, dd - e * 2.5, Vector3(0, -1, 1), _c(Color.WHITE, JOUR))   # vu de dedans


# --- Cockpit -----------------------------------------------------------------------------------

func _cockpit() -> void:
	var ss := _places(PLAN.S_COCKPIT, PLAN.S_FIN_COCKPIT, 16, [])
	var profils: Array[PackedVector2Array] = []
	var centres := PackedVector2Array()
	for s: float in ss:
		var w := PLAN.demi_cockpit(s)
		var yd := PLAN.pont(w, s)
		var assise := PLAN.franc_bord(s) - PLAN.ASSISE
		var plancher := PLAN.franc_bord(s) - PLAN.PLANCHER
		var p := PLAN.PUITS
		profils.append(PackedVector2Array([Vector2(-w, yd), Vector2(-w, assise), Vector2(-p, assise), Vector2(-p, plancher),
			Vector2(p, plancher), Vector2(p, assise), Vector2(w, assise), Vector2(w, yd)]))
		centres.append(Vector2(0.0, PLAN.franc_bord(s) + 0.6))
	var paroi := _c(CREME, PEINTURE)
	var banc := _c(TECK_VERNI, BOIS)
	var fond_ := _c(TECK_GRIS, PONT)
	_lofter(solide, ss, profils, centres, [paroi, banc, paroi, fond_, paroi, banc, paroi], true)
	_fermer(solide, profils[0], ss[0], true, paroi)                     # paroi avant, tournée vers l'arrière
	_fermer(solide, profils[profils.size() - 1], ss[ss.size() - 1], false, paroi)   # paroi arrière
	# Hiloires : planches de teck autour du cockpit, au-dessus du pont (dossier des bancs).
	for c: float in [-1.0, 1.0]:
		var hp: Array[PackedVector2Array] = []
		var hc := PackedVector2Array()
		for s: float in ss:
			var w := PLAN.demi_cockpit(s)
			var yd := PLAN.pont(w, s)
			hp.append(PackedVector2Array([Vector2(w * c, yd - 0.01), Vector2(w * c, yd + 0.22),
				Vector2((w + 0.045) * c, yd + 0.22), Vector2((w + 0.045) * c, PLAN.pont(w + 0.045, s) - 0.01)]))
			hc.append(Vector2((w + 0.022) * c, yd + 0.1))
		_lofter(solide, ss, hp, hc, [banc], false)
		_fermer(solide, hp[0], ss[0], false, banc)
		_fermer(solide, hp[hp.size() - 1], ss[ss.size() - 1], true, banc)


# --- Safran et barre franche ------------------------------------------------------------------

func _safran_et_barre() -> void:
	var z0 := PLAN.z_de(PLAN.S_FIN_COCKPIT) + 0.03         # bord d'attaque, juste derrière la quille
	var z1 := z0 + 0.85                                    # bord de fuite
	var profil := PackedVector2Array([Vector2(z0, PLAN.BAS_QUILLE + 0.12), Vector2(z1 - 0.12, PLAN.BAS_QUILLE + 0.26),
		Vector2(z1, PLAN.BAS_QUILLE + 0.42)])
	for k in 7:                                            # bord haut, collé sous la carène
		var z := lerpf(z1, z0, float(k) / 6.0)
		profil.append(Vector2(z, PLAN.fond(PLAN.s_de(z)) - 0.02))
	_plaque(solide, profil, 0.045, _c(ROUGE_COQUE, COQUE))
	# Tête de mèche sur le pont arrière (prise de la barre de secours), puis la roue sur son piédestal.
	var zm := PLAN.z_de(PLAN.S_MECHE)
	var yp := PLAN.pont(0.0, PLAN.S_MECHE)
	fin.cylindre(Vector3(0.0, yp - 0.05, zm), Vector3(0.0, yp + 0.04, zm), 0.07, 0.07, 10, _c(INOX, METAL))
	_roue()


# Roue de barre (choix de Thierry, 0.43.1) : piédestal au fond du puits, à l'arrière du cockpit, compas sur le
# dessus, roue verticale de 90 cm face à l'avant (jante en bois, rayons et poignées en inox).
func _roue() -> void:
	var s := PLAN.S_FIN_COCKPIT - 0.035                    # 45 cm devant la paroi arrière du cockpit
	var z := PLAN.z_de(s)
	var plancher := PLAN.franc_bord(s) - PLAN.PLANCHER
	var axe := Vector3(0.0, plancher + 0.98, z)             # moyeu de la roue
	var inox := _c(INOX, METAL)
	solide.cylindre(Vector3(0.0, plancher, z + 0.08), Vector3(0.0, plancher + 0.88, z + 0.08), 0.09, 0.075, 12, inox)   # piédestal
	solide.pave(Vector3(0.0, plancher + 0.03, z + 0.08), Vector3(0.16, 0.03, 0.16), inox)                              # semelle
	fin.cylindre(Vector3(0.0, plancher + 0.88, z + 0.08), Vector3(0.0, plancher + 1.02, z + 0.08), 0.11, 0.11, 14, _c(SOMBRE, NOIR))   # habitacle du compas
	fin.cylindre(Vector3(0.0, plancher + 1.02, z + 0.08), Vector3(0.0, plancher + 1.09, z + 0.08), 0.09, 0.0, 14, _c(VITRE, VERRE))    # dôme du compas
	fin.cylindre(axe + Vector3(0, 0, 0.08), axe - Vector3(0, 0, 0.06), 0.035, 0.035, 10, inox)   # arbre de la roue
	var rayon := 0.45
	var bois := _c(TECK_VERNI, BOIS)
	var cotes := 24
	for i in cotes:                                         # jante : petits tronçons de bois en cercle
		var a0 := TAU * i / cotes
		var a1 := TAU * (i + 1) / cotes
		var p0 := axe + Vector3(cos(a0), sin(a0), 0.0) * rayon - Vector3(0, 0, 0.06)
		var p1 := axe + Vector3(cos(a1), sin(a1), 0.0) * rayon - Vector3(0, 0, 0.06)
		fin.cylindre(p0, p1, 0.022, 0.022, 6, bois)
	for i in 6:                                             # six rayons, avec une poignée qui dépasse de la jante
		var a := TAU * i / 6.0 + PI * 0.5
		var d := Vector3(cos(a), sin(a), 0.0)
		fin.cylindre(axe - Vector3(0, 0, 0.06), axe + d * rayon - Vector3(0, 0, 0.06), 0.012, 0.012, 6, inox)
		fin.cylindre(axe + d * rayon - Vector3(0, 0, 0.06), axe + d * (rayon + 0.11) - Vector3(0, 0, 0.06), 0.017, 0.014, 6, bois, true)


# Plaque épaisse (safran) : contour (z, y) dans le plan de symétrie, demi-épaisseur e.
func _plaque(f: RefCounted, contour: PackedVector2Array, e: float, couleur: Color) -> void:
	var indices := Geometry2D.triangulate_polygon(contour)
	for c: float in [-1.0, 1.0]:
		for t in range(0, indices.size(), 3):
			var a := contour[indices[t]]
			var b := contour[indices[t + 1]]
			var d := contour[indices[t + 2]]
			f.triangle(Vector3(e * c, a.y, a.x), Vector3(e * c, b.y, b.x), Vector3(e * c, d.y, d.x), Vector3(c, 0, 0), couleur)
	var milieu := Vector2.ZERO
	for p: Vector2 in contour:
		milieu += p / contour.size()
	for i in contour.size():
		var a := contour[i]
		var b := contour[(i + 1) % contour.size()]
		var m := (a + b) * 0.5 - milieu
		_quad(f, Vector3(-e, a.y, a.x), Vector3(-e, b.y, b.x), Vector3(e, b.y, b.x), Vector3(e, a.y, a.x), Vector3(0, m.y, m.x), couleur)


# --- Mâts, bômes, voiles ferlées, beaupré ------------------------------------------------------

# Pied d'un mât (sur le pont, dans l'axe) à la place s.
static func _pied(s: float) -> Vector3:
	return Vector3(0.0, PLAN.pont(0.0, s), PLAN.z_de(s))


## Haut du grand mât et du mât d'artimon (m au-dessus du pont).
const HAUT_GRAND_MAT := 15.0
const HAUT_ARTIMON := 10.5


func _mats() -> void:
	var alu := _c(ALU, METAL)
	var taud := _c(TAUD, TOILE)
	for mat: Array in [[PLAN.S_GRAND_MAT, HAUT_GRAND_MAT, 0.10, 8.0, 0.85, 1.4, 3.7],
			[PLAN.S_ARTIMON, HAUT_ARTIMON, 0.08, 5.8, 0.6, 1.75, 3.2]]:
		var pied := _pied(mat[0])
		var haut: float = mat[1]
		var r: float = mat[2]
		solide.cylindre(pied - Vector3(0, 0.05, 0), pied + Vector3(0, haut, 0), r, r * 0.65, 12, alu)
		solide.pave(pied + Vector3(0, haut + 0.05, 0), Vector3(r * 0.8, 0.07, r * 1.3), alu)       # tête de mât
		var barres: float = mat[3]
		fin.pave(pied + Vector3(0, barres, 0), Vector3(mat[4], 0.025, 0.04), alu)                 # barres de flèche
		var hb: float = mat[5]
		var lb: float = mat[6]
		var b0 := pied + Vector3(0.0, hb, 0.12)
		var b1 := pied + Vector3(0.0, hb, lb)
		solide.cylindre(b0, b1, 0.065, 0.055, 10, alu, true)                                     # bôme
		var hauteur_taud := Vector3(0.0, 0.11, 0.0)
		solide.cylindre(b0 + hauteur_taud + Vector3(0, 0, 0.15), b1 + hauteur_taud - Vector3(0, 0.03, 0.25),
			0.17, 0.10, 12, taud, true)                                                           # voile ferlée sous son taud
		fin.cylindre(pied + Vector3(0, 0.0, 0.0), pied + Vector3(0, 0.45, 0), r * 1.25, r * 1.15, 12, _c(INOX, METAL))  # étambrai
	# Beaupré en bois, dans l'axe, qui dépasse de l'étrave.
	var etrave := Vector3(0.0, PLAN.franc_bord(0.0), PLAN.z_de(0.0))
	fin.cylindre(etrave + Vector3(0, 0.08, 1.0), _bout_beaupre(), 0.075, 0.06, 10, _c(TECK_VERNI, BOIS), true)
	# Sous-barbe : du bout du beaupré à l'étrave, près de l'eau.
	fin.cylindre(_bout_beaupre(), Vector3(0.0, 0.3, _z_etrave(0.3)), 0.011, 0.011, 6, _c(INOX, METAL))


# Bout du beaupré (point d'amure du génois).
static func _bout_beaupre() -> Vector3:
	return Vector3(0.0, PLAN.franc_bord(0.0) + 0.2, PLAN.z_de(0.0) - 1.6)


# Position z de l'étrave à la hauteur y (cherchée pas à pas sur le profil avant).
static func _z_etrave(y: float) -> float:
	for i in 200:
		var s := 0.25 * float(i) / 200.0
		if PLAN.fond(s) <= y:
			return PLAN.z_de(s)
	return PLAN.z_de(0.0)


# --- Gréement dormant (haubans, étais) ---------------------------------------------------------

func _cable(a: Vector3, b: Vector3) -> void:
	fin.cylindre(a, b, 0.0065, 0.0065, 5, _c(INOX, METAL))


# Cadène (point d'attache d'un hauban) sur le livet, côté c, à la place s.
static func _cadene(s: float, c: float) -> Vector3:
	var b := PLAN.demi_largeur(s) - 0.03
	return Vector3(b * c, PLAN.franc_bord(s) + 0.08, PLAN.z_de(s))


func _greement() -> void:
	var gm := _pied(PLAN.S_GRAND_MAT)
	var tete := gm + Vector3(0, HAUT_GRAND_MAT, 0)
	var ar := _pied(PLAN.S_ARTIMON)
	var tete_ar := ar + Vector3(0, HAUT_ARTIMON, 0)
	for c: float in [-1.0, 1.0]:
		# Grand mât : haubans par les barres de flèche, bas-haubans avant et arrière.
		var fleche := gm + Vector3(0.85 * c, 8.0, 0.0)
		var cad := _cadene(PLAN.S_GRAND_MAT + 0.012, c)
		_cable(tete, fleche)
		_cable(fleche, cad)
		_cable(gm + Vector3(0, 7.9, 0), _cadene(PLAN.S_GRAND_MAT - 0.04, c))
		_cable(gm + Vector3(0, 7.9, 0), _cadene(PLAN.S_GRAND_MAT + 0.06, c))
		# Artimon.
		var fleche_ar := ar + Vector3(0.6 * c, 5.8, 0.0)
		_cable(tete_ar, fleche_ar)
		_cable(fleche_ar, _cadene(PLAN.S_ARTIMON + 0.01, c))
		_cable(ar + Vector3(0, 5.7, 0), _cadene(PLAN.S_ARTIMON - 0.035, c))
	_cable(tete, _bout_beaupre())                                               # étai de génois
	var tete_etrave := Vector3(0.0, PLAN.franc_bord(0.0) + 0.12, PLAN.z_de(0.0) + 0.25)
	_cable(gm + Vector3(0, 12.0, 0), tete_etrave)                               # étai de trinquette
	_cable(tete, tete_ar)                                                       # étai entre les deux mâts
	_cable(tete_ar, Vector3(0.0, PLAN.franc_bord(0.985) + 0.12, PLAN.z_de(0.985)))   # pataras d'artimon
	# Voiles d'avant enroulées autour de leurs étais (génois, trinquette).
	var bas := _bout_beaupre()
	fin.cylindre(bas.lerp(tete, 0.03), bas.lerp(tete, 0.93), 0.07, 0.025, 8, _c(VOILE, TOILE))
	var bt := tete_etrave
	var ht := gm + Vector3(0, 12.0, 0)
	fin.cylindre(bt.lerp(ht, 0.05), bt.lerp(ht, 0.92), 0.06, 0.022, 8, _c(VOILE, TOILE))


# --- Filières (garde-corps) --------------------------------------------------------------------

func _filieres() -> void:
	var inox := _c(INOX, METAL)
	var places: Array[float] = []
	for i in 12:
		places.append(lerpf(0.07, 0.95, float(i) / 11.0))
	for c: float in [-1.0, 1.0]:
		var pieds: Array[Vector3] = []
		for s: float in places:
			var x := PLAN.demi_largeur(s) - 0.08
			var p := Vector3(x * c, PLAN.pont(x, s), PLAN.z_de(s))
			fin.cylindre(p, p + Vector3(0, 0.63, 0), 0.014, 0.013, 6, inox)   # chandelier
			pieds.append(p)
		for i in pieds.size() - 1:
			for h: float in [0.33, 0.62]:
				_cable(pieds[i] + Vector3(0, h, 0), pieds[i + 1] + Vector3(0, h, 0))
			filieres.append([pieds[i], pieds[i + 1]])
		# Balcon avant et balcon arrière : les filières se rejoignent dans l'axe.
		var avant := Vector3(0.0, PLAN.franc_bord(0.025) + 0.63, PLAN.z_de(0.025))
		var arriere := Vector3(0.0, PLAN.franc_bord(0.975) + 0.63, PLAN.z_de(0.975))
		fin.cylindre(pieds[0] + Vector3(0, 0.62, 0), avant, 0.016, 0.016, 6, inox)
		fin.cylindre(pieds[pieds.size() - 1] + Vector3(0, 0.62, 0), arriere, 0.016, 0.016, 6, inox)
		filieres.append([pieds[0], Vector3(0.0, PLAN.franc_bord(0.025), PLAN.z_de(0.025))])
		filieres.append([pieds[pieds.size() - 1], Vector3(0.0, PLAN.franc_bord(0.975), PLAN.z_de(0.975))])


# --- Mouillage ---------------------------------------------------------------------------------

func _mouillage() -> void:
	var davier := Vector3(0.0, PLAN.franc_bord(0.0) + 0.1, PLAN.z_de(0.0) - 0.05)
	fin.pave(davier + Vector3(0, -0.02, 0.15), Vector3(0.06, 0.05, 0.25), _c(INOX, METAL))    # davier (rouleau d'étrave)
	# La chaîne part vers l'ancre, devant le bateau, et plonge (la suite est sous l'eau).
	fin.cylindre(davier, Vector3(0.0, -4.0, PLAN.z_de(0.0) - 7.0), 0.022, 0.022, 6, _c(SOMBRE, NOIR))
