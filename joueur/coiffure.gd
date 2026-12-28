# Cheveux et barbe du personnage (1.79.0) : la géométrie, calculée par le code (le modèle d'origine est chauve
# et sans barbe). Tout est dessiné dans le repère du modèle au repos (la tête à y ≈ 1,7 m, le visage vers +z) ;
# joueur/apparence.gd l'accroche à l'os de la tête.
# - Cheveux : calottes posées sur un ellipsoïde qui épouse le crâne, plus des pièces (rideau, queue, crête).
# - Barbe : une « peau » de triangles du visage du modèle, choisis selon la zone puis gonflés d'un peu.
# Logique pure, sans accès au jeu : les mêmes formes servent au personnage du monde et à l'aperçu.
extends RefCounted

## Crâne : centre et rayons (largeur, hauteur, profondeur) mesurés sur le modèle.
const CENTRE := Vector3(0.0, 1.715, 0.052)
const RAYONS := Vector3(0.080, 0.100, 0.100)
const LONGITUDES := 48                                    # découpe autour de la tête
const LATITUDES := 10                                     # découpe du bord au sommet

## Coiffures calottes, par rang de visage.COIFFURES : bord (degrés de latitude au front, aux tempes, au-dessus de
## l'oreille, à la nuque), épaisseur (m), échelle, bosses (relief, m). Rang absent : pas de calotte.
const CALOTTES := {
	1: {"bord": [34.0, 26.0, 16.0, 4.0], "epaisseur": 0.0025, "echelle": 1.0, "bosses": 0.0, "translucide": true},   # rasée
	2: {"bord": [36.0, 30.0, 22.0, 2.0], "epaisseur": 0.011, "echelle": 1.0, "bosses": 0.002},     # courte
	3: {"bord": [42.0, 28.0, -2.0, -26.0], "epaisseur": 0.014, "echelle": 1.04, "bosses": 0.003},  # mi-longue
	4: {"bord": [42.0, 30.0, 8.0, -30.0], "epaisseur": 0.014, "echelle": 1.04, "bosses": 0.003},   # longue (+ rideau)
	5: {"bord": [38.0, 30.0, 22.0, 6.0], "epaisseur": 0.011, "echelle": 1.0, "bosses": 0.002},     # queue de cheval
	6: {"bord": [34.0, 26.0, 16.0, 4.0], "epaisseur": 0.0025, "echelle": 1.0, "bosses": 0.0, "translucide": true},   # crête (côtés rasés)
	7: {"bord": [47.0, 40.0, 22.0, -2.0], "epaisseur": 0.012, "echelle": 1.34, "bosses": 0.012},   # frisée
}
const POINTS_BORD: Array[float] = [0.0, 60.0, 100.0, 180.0]   # angles (degrés autour de la tête, 0 = face) des 4 valeurs de « bord »


## Latitude (degrés) du bord d'une calotte à un angle autour de la tête (radians, 0 = devant), par interpolation.
static func latitude_bord(bord: Array, phi: float) -> float:
	var a := rad_to_deg(absf(wrapf(phi, -PI, PI)))
	for i in 3:
		if a <= POINTS_BORD[i + 1]:
			var t := inverse_lerp(POINTS_BORD[i], POINTS_BORD[i + 1], a)
			return lerpf(float(bord[i]), float(bord[i + 1]), smoothstep(0.0, 1.0, t))
	return float(bord[3])


# Point d'un ellipsoïde du crâne (rayons agrandis de « e » et mis à l'échelle) vu sous la latitude et la longitude données.
static func point_crane(lat: float, phi: float, echelle: float, e: float) -> Vector3:
	var d := Vector3(cos(lat) * sin(phi), sin(lat), cos(lat) * cos(phi))
	return CENTRE + Vector3(d.x * (RAYONS.x * echelle + e), d.y * (RAYONS.y * echelle + e), d.z * (RAYONS.z * echelle + e))


# Petit hasard stable (0 à 1) d'après deux entiers : mèches un peu plus claires ou plus sombres.
static func _alea(i: int, j: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + float(j) * 78.233) * 43758.5453, 1.0)


## Calotte de cheveux d'une coiffure (rang de visage.COIFFURES), vide si la coiffure n'en a pas.
static func calotte(rang: int) -> ArrayMesh:
	if not CALOTTES.has(rang):
		return null
	var c: Dictionary = CALOTTES[rang]
	var bord: Array = c["bord"]
	var e: float = c["epaisseur"]
	var ech: float = c["echelle"]
	var bosses: float = c["bosses"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in LONGITUDES + 1:
		var phi := -PI + TAU * float(i) / float(LONGITUDES)
		var lat0 := deg_to_rad(latitude_bord(bord, phi))
		for j in LATITUDES + 1:
			var lat := lerpf(lat0, PI * 0.5, float(j) / float(LATITUDES))
			var p := point_crane(lat, phi, ech, e)
			var d := Vector3(cos(lat) * sin(phi), sin(lat), cos(lat) * cos(phi))
			if bosses > 0.0:
				p += d * bosses * sin(phi * 9.0 + lat * 3.0) * sin(lat * 7.0 + phi * 2.0)
			verts.append(p)
			norms.append(d)
			var v := 0.9 + 0.16 * _alea(i % LONGITUDES, j)         # (le dernier méridien répète le premier)
			cols.append(Color(v, v, v))
	for i in LONGITUDES:
		for j in LATITUDES:
			var a := i * (LATITUDES + 1) + j
			var b := a + LATITUDES + 1
			idx.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
	return _maillage(verts, norms, cols, idx)


## Rideau de cheveux longs : des tempes jusqu'aux épaules, par-derrière et sur les côtés (pas devant les oreilles).
static func rideau(rang: int) -> ArrayMesh:
	var c: Dictionary = CALOTTES[rang]
	var bord: Array = c["bord"]
	var e: float = c["epaisseur"]
	var ech: float = c["echelle"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var pas := 22
	var debut := deg_to_rad(78.0)                         # de la tempe droite, par la nuque, à la tempe gauche
	for k in pas + 1:
		var phi := lerpf(debut, TAU - debut, float(k) / float(pas))
		var haut := point_crane(deg_to_rad(latitude_bord(bord, phi)), phi, ech, e)
		var dehors := Vector3(sin(phi), 0.0, cos(phi))
		var bas := Vector3(CENTRE.x + dehors.x * 0.098, 1.47, CENTRE.z + dehors.z * 0.115)   # un peu évasé aux épaules
		var mi := haut.lerp(bas, 0.5) + dehors * 0.006
		for p: Vector3 in [haut, mi, bas]:
			verts.append(p)
			norms.append(dehors)
			var v := 0.88 + 0.18 * _alea(k, int(p.y * 100.0))
			cols.append(Color(v, v, v))
	for k in pas:
		for r in 2:
			var a := k * 3 + r
			var b := a + 3
			idx.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
	return _maillage(verts, norms, cols, idx)


## Queue de cheval : un tube effilé qui part de la nuque, vers l'arrière puis vers le bas.
static func queue() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var tranches := 12
	var cotes := 8
	var centres: Array[Vector3] = []
	for k in tranches + 1:
		var t := float(k) / float(tranches)
		centres.append(Vector3(0.0, 1.742 - 0.19 * pow(t, 1.4) + 0.025 * sin(PI * t), -0.044 - 0.07 * pow(t, 0.7)))
	for k in tranches + 1:
		var t := float(k) / float(tranches)
		var rayon := lerpf(0.026, 0.008, pow(t, 0.8))
		var av: Vector3 = centres[mini(k + 1, tranches)] - centres[maxi(k - 1, 0)]
		var u := av.normalized().cross(Vector3.RIGHT).normalized()     # deux axes perpendiculaires à la queue
		var w := av.normalized().cross(u).normalized()
		for c in cotes:
			var a := TAU * float(c) / float(cotes)
			var n := u * cos(a) + w * sin(a)
			verts.append(centres[k] + n * rayon)
			norms.append(n)
			var v := 0.88 + 0.18 * _alea(c, k)
			cols.append(Color(v, v, v))
	for k in tranches:
		for c in cotes:
			var a := k * cotes + c
			var b := k * cotes + (c + 1) % cotes
			idx.append_array(PackedInt32Array([a, b, a + cotes, a + cotes, b, b + cotes]))
	return _maillage(verts, norms, cols, idx)


## Crête (iroquoise) : une lame de cheveux du front à la nuque, sur le dessus du crâne.
static func crete() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var pas := 24
	for k in pas + 1:
		var t := float(k) / float(pas)
		var a := deg_to_rad(lerpf(36.0, 176.0, t))        # angle dans le plan de profil : 0 devant, 90° au sommet, 180° derrière
		var haut := 0.012 + 0.045 * pow(sin(PI * t), 0.6)
		var dehors := Vector3(0.0, sin(a), cos(a))
		var pied := CENTRE + Vector3(0.0, RAYONS.y * sin(a), RAYONS.z * cos(a)) - dehors * 0.004
		var pointe := pied + dehors * haut
		for s: float in [-0.008, 0.008]:
			verts.append(pied + Vector3(s, 0.0, 0.0))
			norms.append(Vector3(signf(s), 0.0, 0.0))
			verts.append(pointe + Vector3(s, 0.0, 0.0))
			norms.append(Vector3(signf(s), 0.0, 0.0))
			var v := 0.9 + 0.16 * _alea(k, int(s * 1000.0))
			cols.append(Color(v, v, v))
			cols.append(Color(v, v, v))
	for k in pas:                                         # 4 sommets par tranche : pied G, pointe G, pied D, pointe D
		var a := k * 4
		var b := a + 4
		idx.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))          # face gauche
		idx.append_array(PackedInt32Array([a + 2, b + 2, a + 3, a + 3, b + 2, b + 3]))   # face droite
		idx.append_array(PackedInt32Array([a + 1, a + 3, b + 1, b + 1, a + 3, b + 3]))   # dessus
	return _maillage(verts, norms, cols, idx)


# --- barbe -------------------------------------------------------------------------------------------------------

## Réglages de barbe par rang de visage.BARBES : épaisseur (m), translucide (barbe naissante), allongée (menton qui descend).
const BARBES := {
	1: {"epaisseur": 0.0008, "translucide": true, "allongee": false},   # trois jours
	2: {"epaisseur": 0.004, "translucide": false, "allongee": false},   # moustache
	3: {"epaisseur": 0.005, "translucide": false, "allongee": false},   # bouc
	4: {"epaisseur": 0.005, "translucide": false, "allongee": false},   # bouc et moustache
	5: {"epaisseur": 0.004, "translucide": false, "allongee": false},   # courte
	6: {"epaisseur": 0.008, "translucide": false, "allongee": false},   # pleine
	7: {"epaisseur": 0.010, "translucide": false, "allongee": true},    # longue
}


const DECAL_VISAGE := Vector3(0.0, 0.013, 0.07)   # (1.96.1) écart entre l'ancien visage et celui du corps MakeHuman


## « Marge » de la barbe en un point du visage (m) : positive dedans, négative dehors, assez douce pour fondre
## sur les bords (zones mesurées sur le modèle). La bouche et les narines restent dégagées.
static func marge_barbe(rang: int, p: Vector3) -> float:
	var ax := absf(p.x)
	# (1.96.1) zones mesurées sur le corps de 1.95 : le nouveau visage est 1,3 cm plus haut et 7 cm plus en avant,
	# on ramène donc le point dans l'ancien repère (y, z) avant de comparer
	var pr := Vector3(p.x, p.y - DECAL_VISAGE.y, p.z - DECAL_VISAGE.z)
	var levres := maxf(ax - 0.028, absf(pr.y - 1.616) - 0.0125)      # > 0 hors de la bouche
	var marge_levres := levres if pr.z > 0.05 else 1.0
	var moustache := minf(minf(0.034 - ax, pr.y - 1.622), minf(1.640 - pr.y, pr.z - 0.045))      # moustache : entre le nez et la lèvre
	var menton := minf(minf(0.036 - ax, 1.606 - pr.y), minf(pr.y - 1.559, pr.z - 0.04))
	var limite := 1.665 + (0.012 if rang >= 6 else 0.0) - 0.30 * clampf(pr.z, 0.0, 0.1)
	var joues := minf(minf(minf(limite - pr.y, pr.y - 1.558), pr.z + 0.018), 0.060 - ax)   # pas jusqu'aux oreilles
	var narines := maxf(ax - 0.033, 1.633 - pr.y) if pr.z > 0.05 else 1.0
	match rang:
		1, 5, 6, 7:
			return maxf(minf(minf(joues, marge_levres), narines), minf(moustache, marge_levres))
		2:
			return moustache
		3:
			return minf(menton, marge_levres)
		4:
			return maxf(minf(menton, marge_levres), moustache)
	return -1.0


## Barbe d'un rang de visage.BARBES à partir des triangles de la tête du modèle (sommets en rang de 3, normales).
## Rend {mesh, translucide}, ou {} si ce rang n'a pas de barbe. Les bords fondent (couleur des points : alpha).
static func barbe(rang: int, sommets: PackedVector3Array, normales: PackedVector3Array) -> Dictionary:
	if not BARBES.has(rang):
		return {}
	var b: Dictionary = BARBES[rang]
	var e: float = b["epaisseur"]
	var allongee: bool = b["allongee"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var n := sommets.size() / 3
	for t in n:
		var m0 := marge_barbe(rang, sommets[t * 3])
		var m1 := marge_barbe(rang, sommets[t * 3 + 1])
		var m2 := marge_barbe(rang, sommets[t * 3 + 2])
		if maxf(m0, maxf(m1, m2)) <= 0.0:
			continue                                      # aucun coin dans la zone
		var marges := [m0, m1, m2]
		for k in 3:
			var p := sommets[t * 3 + k] + normales[t * 3 + k] * e
			if allongee and p.y < 1.638 and p.z > 0.07:
				var f := clampf((1.638 - p.y) / 0.05, 0.0, 1.0)
				p.y -= 0.04 * f                           # la barbe descend sous le menton
				p.z += 0.012 * f
			idx.append(verts.size())
			verts.append(p)
			norms.append(normales[t * 3 + k])
			var v := 0.9 + 0.16 * _alea(int(p.x * 1000.0), int(p.y * 1000.0 + p.z * 700.0))
			var marge: float = marges[k]
			cols.append(Color(v, v, v, smoothstep(0.0, 0.005, marge)))   # fond sur 5 mm au bord
	if verts.is_empty():
		return {}
	return {"mesh": _maillage(verts, norms, cols, idx), "translucide": bool(b["translucide"])}


# Maillage à partir de tableaux (sommets, normales, couleurs, triangles).
static func _maillage(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
