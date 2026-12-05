# Horizon lointain : une seule nappe de relief de 129 × 129 points centrée sur le joueur, au-delà
# des morceaux proches (sol.gd), jusqu'à la distance de vue réglable (commande de console « vue »).
# Plus on voit loin, plus les points sont espacés et plus les tuiles sont grossières : le coût
# reste le même (33 000 triangles, un seul dessin, sans ombre). Calculée quelques rangées par image ;
# refaite quand le joueur s'est éloigné de 8 points, quand ses tuiles arrivent, ou à la téléportation.
extends MeshInstance3D

const POINTS := 129                                      # points par côté de la nappe
const BUDGET_MS := 4                                     # temps de calcul par image (ms)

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
var _indices := PackedInt32Array()                       # triangles de la grille (toujours les mêmes)


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # pas d'ombre au loin : trop cher
	var m := ShaderMaterial.new()
	m.shader = preload("res://monde/horizon.gdshader")
	material_override = m
	for j in POINTS - 1:                                 # deux triangles par case
		for i in POINTS - 1:
			var a := j * POINTS + i
			_indices.append_array([a, a + 1, a + POINTS, a + 1, a + POINTS + 1, a + POINTS])


## Change la distance de vue (m) : la nappe est refaite avec des points plus ou moins espacés.
func regler_distance(d: float) -> void:
	distance = d
	_a_refaire = true


## Oublie la nappe (téléportation) : elle sera refaite autour du joueur.
func vider() -> void:
	mesh = null
	_centre = Vector2.INF
	_calcul = {}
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
	(material_override as ShaderMaterial).set_shader_parameter("zone_proche", Vector4(zp.position.x, zp.position.y, zp.end.x, zp.end.y))
	if _calcul.is_empty():
		_revoir -= delta
		var pas := 2.0 * distance / (POINTS - 1)
		var ici := Vector2(cible.position.x, cible.position.z)
		var loin := _centre == Vector2.INF or ici.distance_to(_centre) > 8.0 * _pas
		var tuiles_arrivees: bool = _attendues > 0 and _revoir <= 0.0 and sol.get_parent().get_node("Tuiles").en_attente() == 0
		if _revoir <= 0.0:
			_revoir = 3.0                                # on regarde les tuiles toutes les 3 s
		if _a_refaire or loin or tuiles_arrivees:
			_a_refaire = false
			var c := (ici / pas).round() * pas           # centre calé sur la grille : pas de glissement
			var h := PackedFloat32Array()
			h.resize(POINTS * POINTS)
			_calcul = {"centre": c, "pas": pas, "zoom": _zoom_pour(pas), "rangee": 0, "h": h, "attendues": 0}
		return
	_avancer()


# Calcule des rangées de la nappe pendant le temps permis ; la pose quand tout est calculé.
func _avancer() -> void:
	var debut := Time.get_ticks_msec()
	var c: Vector2 = _calcul["centre"]
	var pas: float = _calcul["pas"]
	var zoom: int = _calcul["zoom"]
	var h: PackedFloat32Array = _calcul["h"]
	var j: int = _calcul["rangee"]
	var attendues: int = _calcul["attendues"]
	var moitie := (POINTS - 1) / 2
	while j < POINTS and Time.get_ticks_msec() - debut < BUDGET_MS:
		var z := c.y + (j - moitie) * pas
		for i in POINTS:
			var x := c.x + (i - moitie) * pas
			var v: float = sol.altitude.hauteur_loin(x, z, zoom)
			if is_nan(v):                                # tuile pas encore là
				if sol.altitude.etat(x, z, zoom) == 0:   # demandée : on la comptera comme attendue
					attendues += 1
				v = sol.altitude.hauteur_inventee(x, z)  # en attendant : relief de secours
			h[j * POINTS + i] = v
		j += 1
	_calcul["rangee"] = j
	_calcul["h"] = h                                     # le tableau est copié : on le remet
	_calcul["attendues"] = attendues
	if j >= POINTS:
		_poser(c, pas, h)
		_attendues = attendues
		_zoom = zoom
		_calcul = {}


# Fabrique le maillage à partir des hauteurs et le met à la place de l'ancien.
func _poser(c: Vector2, pas: float, h: PackedFloat32Array) -> void:
	var moitie := (POINTS - 1) / 2
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	sommets.resize(POINTS * POINTS)
	normales.resize(POINTS * POINTS)
	for j in POINTS:
		for i in POINTS:
			var k := j * POINTS + i
			sommets[k] = Vector3((i - moitie) * pas, h[k], (j - moitie) * pas)
			var g := h[k - 1] if i > 0 else h[k]         # voisins (au bord : le point lui-même)
			var d := h[k + 1] if i < POINTS - 1 else h[k]
			var n := h[k - POINTS] if j > 0 else h[k]
			var s := h[k + POINTS] if j < POINTS - 1 else h[k]
			normales[k] = Vector3(g - d, 2.0 * pas, n - s).normalized()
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
