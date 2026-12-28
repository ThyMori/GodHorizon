# Formes des bateaux du trafic (1.98.0, retour de Thierry : « le cargo est une simple boîte », références Shipsim et Sailaway).
# Cinq formes, toutes construites par script (greybox soigné) : cargo porte-conteneurs, pétrolier, ferry, voilier, chalutier.
# Repère : l'origine est au milieu de la ligne de flottaison, la proue est vers -Z (comme les avions), x = tribord, y = haut.
# Couleurs des sommets : alpha 1 = partie teintée par bateau (coque), alpha 0 = couleur fixe (voir bateau.gdshader).
# Logique pure (aucun nœud) : `monde/trafic.gd` les place dans des MultiMesh.
extends RefCounted

const CHARTE := preload("res://interface/charte.gd")        # toutes les couleurs

## Types de bateau.
const CARGO := 0
const PETROLIER := 1
const FERRY := 2
const VOILIER := 3
const CHALUTIER := 4
const NOMS := ["cargo", "petrolier", "ferry", "voilier", "chalutier"]
## Hauteur (m) du feu de tête de mât de chaque type, à l'échelle 1.
const HAUTEUR_FEU := [32.0, 34.0, 30.0, 17.0, 11.0]
## Longueur (m) de chaque type, à l'échelle 1.
const LONGUEUR := [200.0, 230.0, 150.0, 12.0, 22.0]


## Maillage du type donné.
static func maillage(type: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match type:
		CARGO:
			_cargo(st)
		PETROLIER:
			_petrolier(st)
		FERRY:
			_ferry(st)
		VOILIER:
			_voilier(st)
		_:
			_chalutier(st)
	return st.commit()


# ─── Coque ────────────────────────────────────────────────────────────────────────────

## Coque en lofting : longueur l (de z = +l/2 à la poupe jusqu'à z = -l/2 à la proue), demi-largeur w, franc-bord f au-dessus de la
## flottaison, tirant d'eau d en dessous. `plein` : part de la longueur à bords parallèles (le reste, vers l'avant, s'affine) ;
## `couleur_pont` : le pont. Le côté (haut du bordé) est teinté, la carène est rouge antifouling.
static func _coque(st: SurfaceTool, l: float, w: float, f: float, d: float, plein: float, couleur_pont: Color) -> void:
	var n := 14                                              # stations
	var anc: Array[PackedVector2Array] = []                  # section de chaque station : (x, y), de bâbord haut à tribord haut
	var zs := PackedFloat32Array()
	for i in n + 1:
		var t := float(i) / n                                # 0 = poupe, 1 = proue
		var largeur := 0.86 + 0.14 * smoothstep(0.0, 0.18, t)                  # tableau arrière un peu plus étroit
		if t > plein:
			largeur *= 1.0 - pow((t - plein) / (1.0 - plein), 1.7)            # l'avant s'affine en pointe
		var wi := w * maxf(largeur, 0.0)
		var fi := f * (1.0 + 0.25 * smoothstep(0.8, 1.0, t))                  # étrave relevée
		var di := d * (1.0 - 0.7 * pow(maxf(0.0, (t - plein) / (1.0 - plein)), 2.0))   # carène moins profonde à l'avant
		anc.append(PackedVector2Array([Vector2(-wi, fi), Vector2(-wi, 0.0), Vector2(-wi * 0.72, -di), Vector2(wi * 0.72, -di), Vector2(wi, 0.0), Vector2(wi, fi)]))
		zs.append(l * 0.5 - t * l)
	var teinte := Color(1, 1, 1, 1)                          # alpha 1 : teinte du bateau
	var carene := Color(CHARTE.BATEAU_CARENE.r, CHARTE.BATEAU_CARENE.g, CHARTE.BATEAU_CARENE.b, 0.0)
	var pont := Color(couleur_pont.r, couleur_pont.g, couleur_pont.b, 0.0)
	var centre := Vector3(0, -d * 0.3, 0)
	for i in n:
		var a := anc[i]
		var b := anc[i + 1]
		for s in 5:                                          # les 5 pans de chaque tranche
			var couleur := teinte if (s == 0 or s == 4) else carene
			var p0 := Vector3(a[s].x, a[s].y, zs[i])
			var p1 := Vector3(a[s + 1].x, a[s + 1].y, zs[i])
			var p2 := Vector3(b[s + 1].x, b[s + 1].y, zs[i + 1])
			var p3 := Vector3(b[s].x, b[s].y, zs[i + 1])
			_quad(st, p0, p1, p2, p3, couleur, Vector3(0, centre.y, (zs[i] + zs[i + 1]) * 0.5))
		# pont : entre le bord bâbord et le bord tribord
		_quad(st, Vector3(a[0].x, a[0].y, zs[i]), Vector3(a[5].x, a[5].y, zs[i]), Vector3(b[5].x, b[5].y, zs[i + 1]), Vector3(b[0].x, b[0].y, zs[i + 1]), pont, Vector3(0, -50.0, (zs[i] + zs[i + 1]) * 0.5))
	# tableau arrière
	var a0 := anc[0]
	_quad(st, Vector3(a0[0].x, a0[0].y, zs[0]), Vector3(a0[1].x, a0[1].y, zs[0]), Vector3(a0[4].x, a0[4].y, zs[0]), Vector3(a0[5].x, a0[5].y, zs[0]), teinte, Vector3(0, 0, -50.0))
	_quad(st, Vector3(a0[1].x, a0[1].y, zs[0]), Vector3(a0[2].x, a0[2].y, zs[0]), Vector3(a0[3].x, a0[3].y, zs[0]), Vector3(a0[4].x, a0[4].y, zs[0]), carene, Vector3(0, 0, -50.0))


# ─── Cargo ────────────────────────────────────────────────────────────────────────────

static func _cargo(st: SurfaceTool) -> void:
	var l := 200.0
	_coque(st, l, 16.0, 13.0, 10.0, 0.7, CHARTE.BATEAU_PONT)
	# château et passerelle à l'arrière, cheminée derrière
	_boite(st, Vector3(0, 13.0 + 11.0, l * 0.5 - 24.0), Vector3(26.0, 22.0, 14.0), CHARTE.BATEAU_SUPERSTRUCTURE)
	_boite(st, Vector3(0, 13.0 + 24.0, l * 0.5 - 24.0), Vector3(30.0, 4.0, 10.0), CHARTE.BATEAU_SUPERSTRUCTURE)      # ailerons de passerelle
	_boite(st, Vector3(0, 13.0 + 27.0, l * 0.5 - 24.0), Vector3(22.0, 2.0, 8.0), CHARTE.BATEAU_VITRES)
	_boite(st, Vector3(0, 13.0 + 19.0, l * 0.5 - 12.0), Vector3(9.0, 12.0, 7.0), CHARTE.BATEAU_CHEMINEE)
	# conteneurs : des piles de 1 à 5 étages sur 3 files, par travées de 12 m
	var travees := int((l * 0.58) / 12.5)
	for k in travees:
		var z := l * 0.5 - 50.0 - k * 12.5
		var etages := 2 + int(_hasard(k, 1) * 3.99)           # hauteur de la travée (de 2 à 5 étages)
		for file in 3:
			var x := (file - 1) * 9.6
			var e := maxi(1, etages - int(_hasard(k, 10 + file) * 2.0))
			var c: Color = CHARTE.CONTENEURS[int(_hasard(k, 20 + file) * CHARTE.CONTENEURS.size()) % CHARTE.CONTENEURS.size()]
			_boite(st, Vector3(x, 13.0 + e * 1.45, z), Vector3(9.0, e * 2.9, 12.0), c)
	_boite(st, Vector3(0, 13.0 + 3.0, -l * 0.5 + 8.0), Vector3(2.0, 6.0, 2.0), CHARTE.BATEAU_SUPERSTRUCTURE)             # mât de proue


# ─── Pétrolier ────────────────────────────────────────────────────────────────────────

static func _petrolier(st: SurfaceTool) -> void:
	var l := 230.0
	_coque(st, l, 21.0, 6.0, 14.0, 0.72, CHARTE.PETROLIER_PONT)
	# château haut et étroit à l'arrière
	_boite(st, Vector3(0, 6.0 + 13.0, l * 0.5 - 22.0), Vector3(32.0, 26.0, 18.0), CHARTE.BATEAU_SUPERSTRUCTURE)
	_boite(st, Vector3(0, 6.0 + 27.0, l * 0.5 - 22.0), Vector3(34.0, 3.0, 12.0), CHARTE.BATEAU_VITRES)
	_boite(st, Vector3(0, 6.0 + 29.0, l * 0.5 - 22.0), Vector3(30.0, 1.5, 10.0), CHARTE.BATEAU_SUPERSTRUCTURE)
	_boite(st, Vector3(0, 6.0 + 17.0, l * 0.5 - 8.0), Vector3(8.0, 10.0, 6.0), CHARTE.BATEAU_CHEMINEE)
	# pont de cuves : deux tuyauteries le long du navire, collecteurs en travers, écoutilles
	for cote: float in [-1.0, 1.0]:
		_boite(st, Vector3(cote * 4.0, 6.0 + 1.0, -10.0), Vector3(1.4, 1.4, 150.0), CHARTE.PETROLIER_TUYAU)
	for k in 7:
		var z := l * 0.5 - 56.0 - k * 20.0
		_boite(st, Vector3(0, 6.0 + 1.3, z), Vector3(18.0, 1.0, 1.0), CHARTE.PETROLIER_TUYAU)
		for cote: float in [-1.0, 1.0]:
			_boite(st, Vector3(cote * 11.0, 6.0 + 0.7, z + 6.0), Vector3(4.0, 1.4, 4.0), CHARTE.PETROLIER_TUYAU)
	_boite(st, Vector3(0, 6.0 + 4.0, -l * 0.5 + 16.0), Vector3(3.0, 8.0, 3.0), CHARTE.BATEAU_SUPERSTRUCTURE)             # gaillard : mât de proue


# ─── Ferry ────────────────────────────────────────────────────────────────────────────

static func _ferry(st: SurfaceTool) -> void:
	var l := 150.0
	_coque(st, l, 13.0, 8.0, 6.0, 0.62, CHARTE.BATEAU_SUPERSTRUCTURE)
	# trois ponts de cabines : blanc, bandes de vitres, blanc, bandes de vitres, blanc
	var z0 := l * 0.5 - 12.0
	var longueur_cab := 92.0
	var zc := z0 - longueur_cab * 0.5
	for etage in 3:
		var y := 8.0 + etage * 3.6
		var largeur := 24.0 - etage * 2.0
		_boite(st, Vector3(0, y + 1.8, zc - etage * 2.0), Vector3(largeur, 3.6, longueur_cab - etage * 4.0), CHARTE.BATEAU_SUPERSTRUCTURE)
		_boite(st, Vector3(0, y + 2.1, zc - etage * 2.0), Vector3(largeur + 0.3, 1.2, longueur_cab - etage * 4.0 + 0.3), CHARTE.BATEAU_VITRES)   # bande de vitres
	_boite(st, Vector3(0, 8.0 + 3 * 3.6 + 1.6, zc + 6.0), Vector3(16.0, 3.2, 18.0), CHARTE.BATEAU_SUPERSTRUCTURE)                    # passerelle
	_boite(st, Vector3(0, 8.0 + 3 * 3.6 + 2.0, zc + 6.0), Vector3(16.3, 1.1, 18.3), CHARTE.BATEAU_VITRES)
	for dz: float in [-6.0, 10.0]:
		_boite(st, Vector3(0, 8.0 + 3 * 3.6 + 3.0, zc + dz - 26.0), Vector3(7.0, 6.0, 8.0), CHARTE.FERRY_CHEMINEE)


# ─── Voilier ──────────────────────────────────────────────────────────────────────────

static func _voilier(st: SurfaceTool) -> void:
	var l := 12.0
	_coque(st, l, 1.7, 0.9, 1.7, 0.45, CHARTE.BATEAU_PONT_BOIS)
	_boite(st, Vector3(0, 1.2, 0.5), Vector3(2.0, 0.8, 4.5), CHARTE.BATEAU_SUPERSTRUCTURE)                      # rouf
	_boite(st, Vector3(0, 1.6, 0.5), Vector3(2.05, 0.25, 4.0), CHARTE.BATEAU_VITRES)
	_boite(st, Vector3(0, 1.0, 0.0), Vector3(0.3, 4.0, 0.3), CHARTE.BATEAU_PONT_BOIS)                           # quille longue (visible sous l'eau)
	_boite(st, Vector3(0, 8.5, -1.0), Vector3(0.22, 16.0, 0.22), CHARTE.BATEAU_MAT)                              # mât
	_boite(st, Vector3(0, 2.4, 2.0), Vector3(0.14, 0.14, 4.4), CHARTE.BATEAU_MAT)                               # bôme
	# grand-voile et foc : triangles blancs
	_triangle(st, Vector3(0, 2.5, -0.9), Vector3(0, 15.5, -1.0), Vector3(0, 2.5, 4.1), CHARTE.BATEAU_VOILE)
	_triangle(st, Vector3(0, 1.3, -5.6), Vector3(0, 12.5, -1.1), Vector3(0, 1.3, -1.3), CHARTE.BATEAU_VOILE)


# ─── Chalutier ────────────────────────────────────────────────────────────────────────

static func _chalutier(st: SurfaceTool) -> void:
	var l := 22.0
	_coque(st, l, 3.2, 2.0, 2.6, 0.55, CHARTE.BATEAU_PONT)
	_boite(st, Vector3(0, 2.0 + 1.7, -l * 0.5 + 8.5), Vector3(4.6, 3.4, 5.0), CHARTE.BATEAU_SUPERSTRUCTURE)    # timonerie à l'avant
	_boite(st, Vector3(0, 2.0 + 2.2, -l * 0.5 + 8.5), Vector3(4.7, 1.0, 5.1), CHARTE.BATEAU_VITRES)
	_boite(st, Vector3(0, 2.0 + 4.3, -l * 0.5 + 8.5), Vector3(4.2, 0.4, 4.6), CHARTE.BATEAU_SUPERSTRUCTURE)
	_boite(st, Vector3(0, 2.0 + 3.4, 1.5), Vector3(0.25, 6.8, 0.25), CHARTE.BATEAU_MAT)                           # mât
	_boite(st, Vector3(0, 2.0 + 5.5, 5.5), Vector3(0.18, 0.18, 8.0), CHARTE.BATEAU_MAT)                          # tangon
	_boite(st, Vector3(0, 2.0 + 0.9, l * 0.5 - 3.0), Vector3(3.2, 1.8, 3.0), CHARTE.BATEAU_CHEMINEE)             # treuil et cabine arrière


# ─── Briques ──────────────────────────────────────────────────────────────────────────

## Nombre de 0 à 1 stable pour les entiers donnés (les conteneurs gardent leurs couleurs).
static func _hasard(a: int, b: int) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177 & 0x7FFFFFFF
	return float(h & 0xFFFF) / 65536.0


## Boîte pleine : centre, dimensions (x, y, z), couleur fixe (alpha 0).
static func _boite(st: SurfaceTool, centre: Vector3, taille: Vector3, couleur: Color) -> void:
	var c := Color(couleur.r, couleur.g, couleur.b, 0.0)
	var b := BoxMesh.new()
	b.size = taille
	var tab := b.get_mesh_arrays()
	var sommets: PackedVector3Array = tab[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = tab[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = tab[Mesh.ARRAY_INDEX]
	st.set_color(c)
	for i in indices:
		st.set_normal(normales[i])
		st.add_vertex(sommets[i] + centre)


## Quadrilatère dont la face avant est tournée à l'opposé du point `loin` (normale orientée vers l'extérieur).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, couleur: Color, dedans: Vector3) -> void:
	_triangle_oriente(st, a, b, c, couleur, dedans)
	_triangle_oriente(st, a, c, d, couleur, dedans)


static func _triangle_oriente(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, couleur: Color, dedans: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-9:
		return                                               # triangle plat (pointe de la proue)
	if n.dot((a + b + c) / 3.0 - dedans) < 0.0:
		var t := b                                           # mauvais sens : on inverse
		b = c
		c = t
		n = -n
	n = n.normalized()
	st.set_color(couleur)
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)


## Triangle simple (voile), visible des deux côtés.
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, couleur: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	var col := Color(couleur.r, couleur.g, couleur.b, 0.0)
	st.set_color(col)
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)
