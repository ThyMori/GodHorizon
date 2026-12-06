# Horizon lointain : une seule nappe de relief centrée sur le joueur, au-delà des morceaux proches
# (sol.gd), jusqu'à la distance de vue réglable (commande de console « vue »). Ses points sont
# espacés de 256, 512 ou 1024 m selon la distance et calés sur la grille des morceaux proches :
# le bord de la zone proche tombe sur une ligne de la nappe, et sol.gd « coud » ses bords dessus
# (pas de fente). Un seul dessin, sans ombre. Calculée quelques rangées par image ; refaite quand
# le joueur s'est éloigné de 4 points, quand ses tuiles arrivent, ou à la téléportation.
extends MeshInstance3D

const PAS_MIN := 256.0                                   # écart minimal entre deux points (= un morceau proche)
const PAS_MAX := 1024.0                                  # écart maximal (au-delà, plus de points)
const POINTS_MIN := 129                                  # au moins 129 points par côté
const BUDGET_MS := 4                                     # temps de calcul par image (ms)
const RAYON_FIN := 3000.0                                # + 4 pas : autour du centre, mêmes altitudes que le sol proche (raccords)

## Distance de vue en mètres (le bord de la nappe ; la brume finit un peu avant).
var distance := 20000.0
## Le sol proche (sol.gd) : son altitude et le carré qu'il couvre.
var sol: Node3D
## Le nœud qu'on suit (le joueur).
var cible: Node3D

var _centre := Vector2.INF                               # centre de la nappe affichée (m)
var _pas := 0.0                                          # écart entre deux points de la nappe affichée
var _zoom := 10                                          # zoom des tuiles de la nappe en cours
var _calcul := {}                                        # calcul en cours : centre, pas, zoom, rangée, hauteurs, attendues
var _a_refaire := false                                  # vrai = recommencer dès que possible (réglage, téléportation)
var _revoir := 0.0                                       # minuterie : tuiles attendues arrivées ?
var _attendues := 0                                      # points de la nappe affichée encore sans vraie tuile
var _indices := PackedInt32Array()                       # triangles de la grille (refaits si le nombre de points change)
var _points_indices := 0                                 # nombre de points par côté pour lequel _indices est fait


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # pas d'ombre au loin : trop cher
	var m := ShaderMaterial.new()
	m.shader = preload("res://monde/horizon.gdshader")
	material_override = m


# Triangles d'une grille de n × n points (deux par case).
func _faire_indices(n: int) -> void:
	_indices = PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			_indices.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	_points_indices = n


## Écart entre deux points pour une distance de vue : 256, 512 ou 1024 m (multiple d'un morceau proche).
static func pas_pour(d: float) -> float:
	var pas := PAS_MIN
	while pas < PAS_MAX and pas * (POINTS_MIN - 1) < 2.0 * d:
		pas *= 2.0                                       # on double tant que 129 points ne suffisent pas
	return pas


# Points par côté pour couvrir la distance de vue avec cet écart (nombre impair).
func _points_pour(d: float, pas: float) -> int:
	return maxi(POINTS_MIN, 2 * ceili(d / pas) + 1)


## Change la distance de vue (m) : la nappe est refaite avec des points plus ou moins espacés.
func regler_distance(d: float) -> void:
	distance = d
	if sol != null:
		sol.pas_horizon = pas_pour(d)                    # la zone proche se cale sur la grille de la nappe
	_a_refaire = true


## Oublie la nappe (téléportation) : elle sera refaite autour du joueur.
func vider() -> void:
	mesh = null
	_centre = Vector2.INF
	_calcul = {}
	_a_refaire = true


## Recalcule la nappe sans l'effacer (une carte terre / mer vient d'arriver).
func refaire() -> void:
	_a_refaire = true


# Zoom des tuiles adapté à l'écart entre deux points (un point de tuile ≈ la moitié de l'écart).
func _zoom_pour(pas: float) -> int:
	var z := 13
	var taille_point := 19.1                             # mètres par point de tuile au zoom 13 (à l'équateur)
	while z > 5 and taille_point * 2.0 < pas * 0.5:      # tant que les points de tuile sont bien plus fins que la nappe
		z -= 1
		taille_point *= 2.0
	return z


func _process(delta: float) -> void:
	if cible == null or sol == null:
		return
	# Le carré des morceaux proches est effacé de la nappe (ce sont eux qu'on voit là).
	var zp: Rect2 = sol.zone_proche()
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter("zone_proche", Vector4(zp.position.x, zp.position.y, zp.end.x, zp.end.y))
	mat.set_shader_parameter("masque", sol.texture_masque())   # quels morceaux proches sont déjà là
	if _calcul.is_empty():
		_revoir -= delta
		var pas := pas_pour(distance)
		var ici := Vector2(cible.position.x, cible.position.z)
		var loin := _centre == Vector2.INF or ici.distance_to(_centre) > 4.0 * _pas
		var tuiles_arrivees: bool = _attendues > 0 and _revoir <= 0.0 and sol.get_parent().get_node("Tuiles").en_attente() == 0
		if _revoir <= 0.0:
			_revoir = 3.0                                # on regarde les tuiles toutes les 3 s
		if _a_refaire or loin or tuiles_arrivees:
			_a_refaire = false
			var c := (ici / pas).round() * pas           # centre calé sur la grille : pas de glissement
			var n := _points_pour(distance, pas)
			var h := PackedFloat32Array()
			h.resize(n * n)
			_calcul = {"centre": c, "pas": pas, "zoom": _zoom_pour(pas), "rangee": 0, "h": h, "attendues": 0, "n": n}
		return
	_avancer()


# Calcule la nappe pendant le temps permis, en trois phases réparties sur plusieurs images (1.20.4 :
# une rangée entière, puis la pose d'un bloc, pouvaient prendre 25 ms) : 0 altitudes (par paquets de
# 16 points), 1 sommets et normales (par rangées), 2 maillage et pose.
func _avancer() -> void:
	var debut := Time.get_ticks_usec()
	var limite := BUDGET_MS * 1000                       # µs permises
	var c: Vector2 = _calcul["centre"]
	var pas: float = _calcul["pas"]
	var zoom: int = _calcul["zoom"]
	var n: int = _calcul["n"]
	var phase: int = _calcul.get("phase", 0)
	if phase == 0:
		var h: PackedFloat32Array = _calcul["h"]
		var j: int = _calcul["rangee"]
		var i0: int = _calcul.get("colonne", 0)
		var attendues: int = _calcul["attendues"]
		var moitie := (n - 1) / 2
		while j < n and Time.get_ticks_usec() - debut < limite:
			var z := c.y + (j - moitie) * pas
			var i1 := mini(i0 + 16, n)                   # un paquet de 16 points de la rangée
			for i in range(i0, i1):
				var x := c.x + (i - moitie) * pas
				var v: float
				if Vector2((i - moitie) * pas, (j - moitie) * pas).length() < RAYON_FIN + 4.0 * pas:
					# Près du sol proche : exactement la même altitude que lui (bords cousus par sol.gd).
					if sol.altitude.etat(x, z) == 0:     # tuile fine demandée, pas encore là
						attendues += 1
					v = sol.altitude.hauteur_sans_eau(x, z)   # sans creuser les lacs (pas d'eau dessinée au loin)
				else:
					v = sol.altitude.hauteur_loin(x, z, zoom)
					if is_nan(v):                        # tuile pas encore là
						if sol.altitude.etat(x, z, zoom) == 0:   # demandée : on la comptera comme attendue
							attendues += 1
						v = sol.altitude.hauteur_inventee(x, z)  # en attendant : relief de secours
				h[j * n + i] = v
			i0 = i1
			if i0 >= n:                                  # rangée finie : la suivante
				i0 = 0
				j += 1
		_calcul["rangee"] = j
		_calcul["colonne"] = i0
		_calcul["h"] = h                                 # le tableau est copié : on le remet
		_calcul["attendues"] = attendues
		if j >= n:
			var sommets := PackedVector3Array()
			sommets.resize(n * n)
			var normales := PackedVector3Array()
			normales.resize(n * n)
			_calcul.merge({"phase": 1, "rangee": 0, "sommets": sommets, "normales": normales}, true)
	elif phase == 1:
		var h: PackedFloat32Array = _calcul["h"]
		var sommets: PackedVector3Array = _calcul["sommets"]
		var normales: PackedVector3Array = _calcul["normales"]
		var j: int = _calcul["rangee"]
		var moitie := (n - 1) / 2
		while j < n and Time.get_ticks_usec() - debut < limite:
			for i in n:
				var k := j * n + i
				sommets[k] = Vector3((i - moitie) * pas, h[k], (j - moitie) * pas)
				var g := h[k - 1] if i > 0 else h[k]     # voisins (au bord : le point lui-même)
				var d := h[k + 1] if i < n - 1 else h[k]
				var no := h[k - n] if j > 0 else h[k]
				var su := h[k + n] if j < n - 1 else h[k]
				normales[k] = Vector3(g - d, 2.0 * pas, no - su).normalized()
			j += 1
		_calcul["rangee"] = j
		_calcul["sommets"] = sommets
		_calcul["normales"] = normales
		if j >= n:
			_calcul["phase"] = 2                         # la pose à l'image suivante
	else:
		_poser(c, pas, _calcul["sommets"], _calcul["normales"], n)
		_attendues = int(_calcul["attendues"])
		_zoom = zoom
		_calcul = {}


# Fabrique le maillage à partir des sommets et normales calculés, et le met à la place de l'ancien.
func _poser(c: Vector2, pas: float, sommets: PackedVector3Array, normales: PackedVector3Array, n: int) -> void:
	if _points_indices != n:
		_faire_indices(n)                                # nombre de points changé : nouveaux triangles
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = _indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	mesh = maillage
	position = Vector3(c.x, 0.0, c.y)
	_centre = c
	_pas = pas
