# Bâtiments remarquables, pour se repérer (genre lu dans OpenStreetMap par occupation.gd, MONU_*) :
# église (nef à vitraux, clocher et flèche), mosquée (coupole, minaret), château (créneaux, tours),
# phare, château d'eau : formes propres. École, mairie (avec drapeau), musée, gare, hôpital,
# grande surface (bandeau de couleur) : maison ordinaire avec une enseigne (Label3D posé par terrain.gd).
# Tout est ajouté au maillage du morceau par le constructeur de batiments.gd (« b »).
extends RefCounted

const OCC := preload("res://scripts/occupation.gd")
const SANS := Vector2(-1.0, -1.0)                     # coordonnées de toit : pas de fenêtres dessinées
const ARDOISE := Color(0.20, 0.21, 0.24)
const METAL := Color(0.18, 0.18, 0.19)
const ENSEIGNES := {OCC.MONU_ECOLE: "ÉCOLE", OCC.MONU_MAIRIE: "MAIRIE", OCC.MONU_MUSEE: "MUSÉE",
	OCC.MONU_GARE: "GARE", OCC.MONU_HOPITAL: "HÔPITAL"}
const BANDEAUX := [Color(0.62, 0.12, 0.10), Color(0.10, 0.25, 0.55), Color(0.85, 0.45, 0.10), Color(0.12, 0.42, 0.22)]


## Ajoute le bâtiment remarquable. Renvoie vrai si sa forme est complète (la maison ordinaire
## n'est alors pas dessinée), faux s'il ne reçoit qu'une enseigne ou un bandeau.
## pts : contour (sens direct), boite : [coins du rectangle englobant, longueur, largeur],
## base : bas des murs, haut : sol le plus haut sous le bâtiment, hauteur : hauteur OSM (m).
static func construire(b, genre: int, nom: String, pts: PackedVector2Array, boite: Array, base: float,
		haut: float, hauteur: float, aire: float, numero: int) -> bool:
	var pierre := Color(0.56, 0.55, 0.52) if b._region == 0 else Color(0.74, 0.70, 0.62)   # granit breton ou pierre claire
	pierre.a = fposmod(absf(numero) * 0.618, 1.0)                                               # tirage du bâtiment (shader)
	match genre:
		OCC.MONU_EGLISE:
			_eglise(b, pts, boite, base, haut, pierre)
			if nom != "":
				_enseigne(b, pts, haut + 3.2, nom)
			return true
		OCC.MONU_MOSQUEE:
			_mosquee(b, pts, boite, base, haut, maxf(hauteur, 6.0), numero)
			if nom != "":
				_enseigne(b, pts, haut + 3.2, nom)
			return true
		OCC.MONU_CHATEAU:
			_chateau(b, pts, boite, base, haut, maxf(hauteur, 9.0), pierre, numero)
			return true
		OCC.MONU_PHARE:
			_phare(b, boite, base, haut, hauteur)
			return true
		OCC.MONU_CHATEAU_EAU:
			_chateau_eau(b, boite, base, haut, hauteur)
			return true
		OCC.MONU_COMMERCE:
			if aire > 600.0:                                   # grande surface seulement
				var corniche := haut + maxf(2.6, maxf(hauteur, 7.0))
				var couleur: Color = BANDEAUX[absi(numero) % BANDEAUX.size()]
				_bandeau(b, pts, corniche, couleur)
				if nom != "":
					_enseigne(b, pts, corniche - 0.8, nom)
			return false
		_:
			if ENSEIGNES.has(genre):
				var texte: String = ENSEIGNES[genre]
				if nom != "" and not nom.to_upper().contains(texte.left(4)):
					texte += "\n" + nom                        # « MAIRIE » et le nom, s'il ne le dit pas déjà
				elif nom != "":
					texte = nom
				_enseigne(b, pts, haut + clampf(hauteur * 0.45, 2.6, 4.5), texte)
				if genre == OCC.MONU_MAIRIE and b._region <= 2:
					_drapeau(b, pts, haut, haut + maxf(hauteur, 6.0) + 2.0)   # en France : drapeau tricolore
	return false


# ---------- Église : nef à vitraux, toit d'ardoise très pentu, clocher à flèche à l'ouest ----------
static func _eglise(b, pts: PackedVector2Array, boite: Array, base: float, haut: float, pierre: Color) -> void:
	var r: PackedVector2Array = boite[0]
	var longueur: float = boite[1]
	var largeur: float = boite[2]
	var h_nef := clampf(largeur * 0.8, 5.0, 11.0)          # hauteur des murs de la nef
	var corniche := haut + h_nef
	_murs(b, pts, base, haut, corniche, pierre, true)      # murs de pierre, grands vitraux en ogive
	var faitage := minf(0.5 * (largeur + 1.0) * 1.15, 10.0)   # toit raide (environ 50°)
	b._toit_en_pente(r, corniche, faitage, ARDOISE, pierre, false, -1.0)
	# Clocher : tour carrée au bout ouest de la nef (le chœur regarde l'est), puis flèche.
	var bout0 := (r[0] + r[3]) * 0.5
	var bout1 := (r[1] + r[2]) * 0.5
	var ouest := bout0 if bout0.x < bout1.x else bout1
	var vers_est := ((bout1 if ouest == bout0 else bout0) - ouest).normalized()
	var cote := clampf(largeur * 0.5, 2.5, 7.0)           # côté de la tour
	if longueur < 9.0:
		cote = minf(cote, 2.5)                             # chapelle : petit clocheton
	var centre := ouest + vers_est * (cote * 0.5)
	var angle := atan2(vers_est.y, vers_est.x) + PI * 0.25  # tour alignée sur la nef
	var y_tour := corniche + faitage + clampf(cote * 1.6, 3.0, 12.0)
	_prisme(b, centre, cote * 0.7071, cote * 0.7071, 4, base, y_tour, pierre, angle)
	# Abat-sons sombres en haut de la tour (ouvertures du clocher), puis corniche.
	_prisme(b, centre, cote * 0.7071 + 0.02, cote * 0.7071 + 0.02, 4, y_tour - 2.2, y_tour - 0.6, pierre.darkened(0.55), angle)
	_prisme(b, centre, cote * 0.78, cote * 0.78, 4, y_tour - 0.1, y_tour + 0.3, pierre.lightened(0.05), angle)
	# Flèche : octogonale, en pierre en Bretagne, en ardoise ailleurs, avec quatre clochetons aux coins.
	var fleche := pierre.darkened(0.1) if b._region == 0 else ARDOISE
	var y_pointe := y_tour + 0.3 + cote * 2.6
	_cone(b, centre, cote * 0.5, 8, y_tour + 0.3, y_pointe, fleche, angle)
	for i in 4:
		var coin := centre + Vector2.from_angle(angle + i * PI * 0.5) * cote * 0.62
		_cone(b, coin, 0.35, 4, y_tour + 0.3, y_tour + 2.3, fleche, angle)
	# Croix en fer au sommet.
	var p := centre
	b._pave(p - vers_est * 0.06, p + vers_est * 0.06, y_pointe - 0.2, y_pointe - 0.2, 1.6, 0.12, METAL, true)
	b._pave(p - vers_est * 0.45, p + vers_est * 0.45, y_pointe + 0.8, y_pointe + 0.8, 0.12, 0.12, METAL, true)


# ---------- Mosquée : murs clairs, toit plat, coupole sur tambour, minaret ----------
static func _mosquee(b, pts: PackedVector2Array, boite: Array, base: float, haut: float, hauteur: float, numero: int) -> void:
	var r: PackedVector2Array = boite[0]
	var blanc := Color(0.90, 0.88, 0.82)
	blanc.a = fposmod(absf(numero) * 0.618, 1.0)
	var corniche := haut + hauteur
	_murs(b, pts, base, haut, corniche, blanc, false)
	b._toit_plat(pts, corniche)
	var centre := (r[0] + r[2]) * 0.5
	var rayon := clampf(minf(boite[1], boite[2]) * 0.35, 2.0, 12.0)
	var coupole := Color(0.30, 0.52, 0.50) if absi(numero) % 2 == 0 else Color(0.78, 0.78, 0.74)   # verte ou claire
	_prisme(b, centre, rayon, rayon, 16, corniche - 0.2, corniche + rayon * 0.35, blanc, 0.0)   # tambour
	_dome(b, centre, rayon, corniche + rayon * 0.35, coupole)
	# Minaret : tour octogonale fine dans un coin, balcon, toit pointu.
	var coin := r[0] + (r[2] - r[0]).normalized() * 1.6
	var y_haut := corniche + maxf(12.0, hauteur * 1.6)
	_prisme(b, coin, 1.1, 0.95, 8, base, y_haut, blanc, 0.0)
	_prisme(b, coin, 1.5, 1.5, 8, y_haut - 4.0, y_haut - 3.6, blanc.darkened(0.1), 0.0)   # balcon
	_cone(b, coin, 1.1, 8, y_haut, y_haut + 3.5, coupole, 0.0)


# ---------- Château, fort : murs de pierre crénelés, tours rondes aux coins ----------
static func _chateau(b, pts: PackedVector2Array, boite: Array, base: float, haut: float, hauteur: float, pierre: Color, numero: int) -> void:
	var r: PackedVector2Array = boite[0]
	var corniche := haut + hauteur
	_murs(b, pts, base, haut, corniche, pierre, false)
	b._toit_plat(pts, corniche)
	_creneaux(b, pts, corniche, pierre)
	var rayon := clampf(boite[2] * 0.12, 1.8, 4.0)          # rayon des tours d'angle
	var toits := absi(numero) % 2 == 0                      # un château sur deux : tours à toit pointu
	for coin in r:
		var y_tour := corniche + 3.0
		_prisme(b, coin, rayon, rayon, 10, base, y_tour, pierre, 0.0)
		if toits:
			_cone(b, coin, rayon + 0.3, 10, y_tour, y_tour + rayon * 2.4, ARDOISE, 0.0)
		else:
			var anneau := PackedVector2Array()
			for i in 11:
				anneau.append(coin + Vector2.from_angle(i * TAU / 10.0) * rayon)
			_creneaux(b, anneau, y_tour, pierre)


# ---------- Phare : tour ronde blanche, haut rouge, galerie et lanterne ----------
static func _phare(b, boite: Array, base: float, haut: float, hauteur: float) -> void:
	var r: PackedVector2Array = boite[0]
	var centre := (r[0] + r[2]) * 0.5
	var rayon := clampf(minf(boite[1], boite[2]) * 0.5, 2.5, 6.0)
	var h := hauteur if hauteur > 12.0 else 25.0
	var y := haut + h
	var blanc := Color(0.92, 0.92, 0.90)
	var rouge := Color(0.62, 0.12, 0.10)
	_prisme(b, centre, rayon, rayon * 0.75, 14, base, y - h * 0.15, blanc, 0.0)   # fût blanc, puis haut rouge
	_prisme(b, centre, rayon * 0.75, rayon * 0.7, 14, y - h * 0.15, y, rouge, 0.0)
	_prisme(b, centre, rayon * 0.95, rayon * 0.95, 14, y, y + 0.4, METAL, 0.0)            # galerie
	_disque(b, centre, rayon * 0.95, y + 0.4, METAL)
	_prisme(b, centre, rayon * 0.45, rayon * 0.45, 8, y + 0.4, y + 2.6, Color(0.15, 0.18, 0.20), 0.0)   # lanterne vitrée
	_cone(b, centre, rayon * 0.55, 8, y + 2.6, y + 3.9, rouge, 0.0)


# ---------- Château d'eau : pied en béton, cuve évasée ----------
static func _chateau_eau(b, boite: Array, base: float, haut: float, hauteur: float) -> void:
	var r: PackedVector2Array = boite[0]
	var centre := (r[0] + r[2]) * 0.5
	var rayon := clampf(minf(boite[1], boite[2]) * 0.5, 3.0, 10.0)
	var h := hauteur if hauteur > 15.0 else 25.0
	var y := haut + h
	var beton := Color(0.70, 0.70, 0.67)
	_prisme(b, centre, rayon * 0.35, rayon * 0.35, 12, base, y - rayon * 0.9, beton, 0.0)          # pied
	_prisme(b, centre, rayon * 0.35, rayon, 12, y - rayon * 0.9, y - rayon * 0.5, beton, 0.0)       # cuve évasée
	_prisme(b, centre, rayon, rayon, 12, y - rayon * 0.5, y, beton.lightened(0.05), 0.0)
	_cone(b, centre, rayon, 12, y, y + 1.2, beton.darkened(0.1), 0.0)


# ---------- Pièces communes ----------

# Murs sur le contour, de « base » à « corniche ». vitraux : grandes fenêtres en ogive (le shader les
# reconnaît à une hauteur de mur négative) ; sinon fenêtres ordinaires.
static func _murs(b, pts: PackedVector2Array, base: float, sol: float, corniche: float, couleur: Color, vitraux: bool) -> void:
	var n := pts.size()
	var pied := couleur * 0.85
	pied.a = couleur.a
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var longueur := (q - p).length()
		if longueur < 0.05:
			continue
		var d := (q - p) / longueur
		var dehors := Vector3(d.y, 0.0, -d.x)
		var dims := Vector2(-(corniche - sol) if vitraux else corniche - sol, longueur)
		b._triangle(Vector3(q.x, corniche, q.y), Vector3(p.x, corniche, p.y), Vector3(p.x, base, p.y), dehors,
			couleur, couleur, pied, Vector2(longueur, corniche - sol), Vector2(0.0, corniche - sol), Vector2(0.0, base - sol), dims)
		b._triangle(Vector3(q.x, corniche, q.y), Vector3(p.x, base, p.y), Vector3(q.x, base, q.y), dehors,
			couleur, pied, pied, Vector2(longueur, corniche - sol), Vector2(0.0, base - sol), Vector2(longueur, base - sol), dims)


# Prisme (ou tronc de pyramide) à « cotes » faces autour de « centre » : rayon r0 en bas, r1 en haut.
static func _prisme(b, centre: Vector2, r0: float, r1: float, cotes: int, bas: float, haut: float, couleur: Color, angle0: float) -> void:
	for i in cotes:
		var a0 := angle0 + i * TAU / cotes
		var a1 := angle0 + (i + 1) * TAU / cotes
		var da := Vector2.from_angle(a0)
		var db := Vector2.from_angle(a1)
		var milieu := (da + db).normalized()
		var dehors := Vector3(milieu.x, (r0 - r1) / maxf(haut - bas, 0.01), milieu.y)   # penché si le haut est plus étroit
		b._quad(Vector3(centre.x + da.x * r0, bas, centre.y + da.y * r0), Vector3(centre.x + db.x * r0, bas, centre.y + db.y * r0),
			Vector3(centre.x + db.x * r1, haut, centre.y + db.y * r1), Vector3(centre.x + da.x * r1, haut, centre.y + da.y * r1), dehors, couleur)


# Cône (flèche, toit de tour) à « cotes » faces, de rayon « rayon » à « y_bas » jusqu'à la pointe à « y_haut ».
static func _cone(b, centre: Vector2, rayon: float, cotes: int, y_bas: float, y_haut: float, couleur: Color, angle0: float) -> void:
	var pointe := Vector3(centre.x, y_haut, centre.y)
	for i in cotes:
		var da := Vector2.from_angle(angle0 + i * TAU / cotes)
		var db := Vector2.from_angle(angle0 + (i + 1) * TAU / cotes)
		var milieu := (da + db).normalized()
		var dehors := Vector3(milieu.x * (y_haut - y_bas), rayon, milieu.y * (y_haut - y_bas))   # perpendiculaire à la pente
		b._triangle(Vector3(centre.x + da.x * rayon, y_bas, centre.y + da.y * rayon), Vector3(centre.x + db.x * rayon, y_bas, centre.y + db.y * rayon),
			pointe, dehors, couleur, couleur, couleur, SANS, SANS, SANS, Vector2.ZERO)


# Disque horizontal (plancher de galerie), vu d'en haut.
static func _disque(b, centre: Vector2, rayon: float, y: float, couleur: Color) -> void:
	var c := Vector3(centre.x, y, centre.y)
	for i in 14:
		var da := Vector2.from_angle(i * TAU / 14.0) * rayon
		var db := Vector2.from_angle((i + 1) * TAU / 14.0) * rayon
		b._triangle(c, Vector3(centre.x + da.x, y, centre.y + da.y), Vector3(centre.x + db.x, y, centre.y + db.y), Vector3.UP,
			couleur, couleur, couleur, SANS, SANS, SANS, Vector2.ZERO)


# Coupole (demi-sphère, 16 côtés × 5 rangs) posée à la hauteur « y ».
static func _dome(b, centre: Vector2, rayon: float, y: float, couleur: Color) -> void:
	var c := Vector3(centre.x, y, centre.y)
	for j in 5:
		var t0 := j * PI * 0.5 / 5.0                           # hauteur angulaire du rang
		var t1 := (j + 1) * PI * 0.5 / 5.0
		for i in 16:
			var p := []
			for t in [t0, t1]:
				for a in [i * TAU / 16.0, (i + 1) * TAU / 16.0]:
					p.append(c + Vector3(cos(a) * cos(t), sin(t), sin(a) * cos(t)) * rayon)
			var milieu: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25 - c
			b._quad(p[0], p[1], p[3], p[2], milieu, couleur)


# Créneaux le long d'un contour, posés à la hauteur « y » : merlons de 0,9 m tous les 1,8 m.
static func _creneaux(b, pts: PackedVector2Array, y: float, couleur: Color) -> void:
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var longueur := p.distance_to(q)
		if longueur < 0.5:
			continue
		var d := (q - p) / longueur
		var x := 0.3
		while x + 0.9 <= longueur:
			b._pave(p + d * x, p + d * (x + 0.9), y, y, 0.9, 0.5, couleur, true)
			x += 1.8


# Bandeau de couleur (grande surface) en haut de tous les murs, 1,2 m de haut, un peu en avant.
static func _bandeau(b, pts: PackedVector2Array, corniche: float, couleur: Color) -> void:
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var longueur := p.distance_to(q)
		if longueur < 0.05:
			continue
		var d := (q - p) / longueur
		var dehors := Vector2(d.y, -d.x) * 0.08
		b._quad(Vector3(p.x + dehors.x, corniche - 1.4, p.y + dehors.y), Vector3(q.x + dehors.x, corniche - 1.4, q.y + dehors.y),
			Vector3(q.x + dehors.x, corniche - 0.2, q.y + dehors.y), Vector3(p.x + dehors.x, corniche - 0.2, p.y + dehors.y),
			Vector3(d.y, 0.0, -d.x), couleur)


# Enseigne sur le plus long mur, texte posé à l'altitude « y ».
static func _enseigne(b, pts: PackedVector2Array, y: float, texte: String) -> void:
	var n := pts.size()
	var meilleur := -1
	var plus_long := 0.0
	for i in n:
		var l := pts[i].distance_to(pts[(i + 1) % n])
		if l > plus_long:
			plus_long = l
			meilleur = i
	if meilleur < 0:
		return
	var p := pts[meilleur]
	var q := pts[(meilleur + 1) % n]
	var d := (q - p).normalized()
	var dehors := Vector3(d.y, 0.0, -d.x)
	var milieu := (p + q) * 0.5
	b.panneaux.append([Vector3(milieu.x, y, milieu.y) + dehors * 0.15, dehors, texte])


# Mât et drapeau tricolore devant la mairie, au bout du plus long mur.
static func _drapeau(b, pts: PackedVector2Array, haut: float, y_haut: float) -> void:
	var n := pts.size()
	var meilleur := 0
	var plus_long := 0.0
	for i in n:
		var l := pts[i].distance_to(pts[(i + 1) % n])
		if l > plus_long:
			plus_long = l
			meilleur = i
	var p := pts[meilleur]
	var q := pts[(meilleur + 1) % n]
	var d := (q - p).normalized()
	var dehors := Vector2(d.y, -d.x)
	var pied := p + d * 1.0 + dehors * 1.2                    # 1,2 m devant la façade
	b._pave(pied - d * 0.05, pied + d * 0.05, haut - 0.3, haut - 0.3, y_haut - haut + 0.3, 0.1, Color(0.85, 0.85, 0.85), true)
	var couleurs := [Color(0.0, 0.15, 0.55), Color(0.95, 0.95, 0.95), Color(0.85, 0.10, 0.15)]   # bleu, blanc, rouge
	for k in 3:
		var a := pied + d * (0.05 + k * 0.5)
		var c := pied + d * (0.05 + (k + 1) * 0.5)
		var bas := y_haut - 1.0
		var coins := [Vector3(a.x, bas, a.y), Vector3(c.x, bas, c.y), Vector3(c.x, y_haut, c.y), Vector3(a.x, y_haut, a.y)]
		b._quad(coins[0], coins[1], coins[2], coins[3], Vector3(dehors.x, 0.0, dehors.y), couleurs[k])     # face avant
		b._quad(coins[0], coins[1], coins[2], coins[3], -Vector3(dehors.x, 0.0, dehors.y), couleurs[k])    # face arrière
