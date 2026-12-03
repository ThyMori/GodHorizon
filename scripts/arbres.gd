# Arbres de l'île : sapins en altitude, feuillus en bas, regroupés en bosquets.
# Chaque espèce est un seul « MultiMesh » : Godot dessine des milliers de copies d'un
# même arbre en une fois, ce qui coûte bien moins cher que des milliers de nœuds.
extends Node3D

## Nombre d'emplacements essayés (seuls ceux qui conviennent reçoivent un arbre).
@export var essais: int = 14000
## Graine du hasard pour la position des arbres.
@export var graine: int = 7

const FEUILLAGE := preload("res://shaders/feuillage.gdshader")  # shader des feuilles (couleur et vent)

var _matieres_feuilles: Array[ShaderMaterial] = []   # matières du feuillage, pour régler le vent


## Règle le vent dans les feuillages : force (1 = vent moyen) et direction où il va.
func regler_vent(force: float, direction: Vector2) -> void:
	for m in _matieres_feuilles:
		m.set_shader_parameter("force_vent", 0.004 * force)
		m.set_shader_parameter("direction_vent", direction)


## Plante les arbres sur l'île donnée (appelé par monde.gd au démarrage).
func planter(ile) -> void:
	var hasard := RandomNumberGenerator.new()      # générateur de nombres aléatoires
	hasard.seed = graine                           # mêmes arbres à chaque lancement
	var bosquets := FastNoiseLite.new()            # bruit qui dessine les zones boisées
	bosquets.seed = graine
	bosquets.frequency = 0.012                     # bosquets d'environ 80 m
	var sapins: Array[Transform3D] = []            # positions retenues pour les sapins
	var feuillus: Array[Transform3D] = []          # positions retenues pour les feuillus
	var demi: float = ile.taille * 0.5
	for i in essais:
		var x := hasard.randf_range(-demi, demi)   # point au hasard sur la zone
		var z := hasard.randf_range(-demi, demi)
		var h: float = ile.hauteur_grille(x, z)    # altitude du sol
		if h < 5.0 or h > 80.0:                    # pas sur la plage ni sur les sommets
			continue
		if ile.pente_grille(x, z) > 0.6:           # pas dans les pentes raides
			continue
		var densite := bosquets.get_noise_2d(x, z) # -1 à 1 : forêt là où c'est haut
		if densite < 0.1 and hasard.randf() > 0.04:  # hors bosquet : quelques arbres isolés seulement
			continue
		var echelle := hasard.randf_range(0.7, 1.4)                   # arbres de tailles variées
		var base := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3.ONE * echelle)  # orientation au hasard
		var t := Transform3D(base, Vector3(x, h - 0.2, z))            # pied légèrement enfoncé
		# Sapins au-dessus de 35 m, feuillus en dessous, mélangés entre 20 et 50 m.
		if hasard.randf() < smoothstep(20.0, 50.0, h):
			sapins.append(t)
		else:
			feuillus.append(t)
	_creer_foret(_sapin(), sapins, hasard)
	_creer_foret(_feuillu(), feuillus, hasard)


# Crée le MultiMesh d'une espèce et le remplit avec ses positions.
func _creer_foret(maillage: Mesh, positions: Array[Transform3D], hasard: RandomNumberGenerator) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D   # positions en 3D
	mm.use_colors = true                           # une teinte par arbre
	mm.mesh = maillage
	mm.instance_count = positions.size()           # nombre d'arbres
	for i in positions.size():
		mm.set_instance_transform(i, positions[i])
		var v := hasard.randf_range(0.8, 1.15)     # feuillage plus ou moins clair
		mm.set_instance_color(i, Color(v, v * hasard.randf_range(0.95, 1.05), v))
	var affichage := MultiMeshInstance3D.new()
	affichage.multimesh = mm
	add_child(affichage)


# Matière unie (tronc).
func _matiere_unie(couleur: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = 1.0                              # écorce mate
	return m


# Matière du feuillage, avec la couleur de base de l'espèce.
func _matiere_feuilles(couleur: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FEUILLAGE
	m.set_shader_parameter("couleur", couleur)
	_matieres_feuilles.append(m)                   # gardée pour régler le vent
	return m


# Assemble un arbre en deux parties : le tronc (partie 0) et le feuillage (partie 1).
func _assembler(tronc: Array, feuilles: Array, couleur_tronc: Color, couleur_feuilles: Color) -> ArrayMesh:
	var maillage := ArrayMesh.new()
	var st := SurfaceTool.new()
	for morceau in tronc:                          # chaque morceau : [forme, position]
		st.append_from(morceau[0], 0, morceau[1])
	st.commit(maillage)                            # ajoute le tronc au maillage
	st = SurfaceTool.new()
	for morceau in feuilles:
		st.append_from(morceau[0], 0, morceau[1])
	st.commit(maillage)                            # ajoute le feuillage
	maillage.surface_set_material(0, _matiere_unie(couleur_tronc))
	maillage.surface_set_material(1, _matiere_feuilles(couleur_feuilles))
	return maillage


# Sapin : un tronc fin et trois cônes empilés.
func _sapin() -> ArrayMesh:
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.1
	tronc.bottom_radius = 0.22
	tronc.height = 3.0
	tronc.radial_segments = 6                      # peu de faces : léger
	tronc.rings = 1
	var feuilles := []
	for i in 3:                                    # trois étages, de plus en plus petits
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0                      # pointe
		cone.bottom_radius = 2.0 - i * 0.5
		cone.height = 3.4 - i * 0.6
		cone.radial_segments = 9
		cone.rings = 1
		var y := 2.2 + i * 1.8 + cone.height * 0.5 # hauteur du centre de l'étage
		feuilles.append([cone, Transform3D(Basis(), Vector3(0.0, y, 0.0))])
	return _assembler([[tronc, Transform3D(Basis(), Vector3(0.0, 1.5, 0.0))]], feuilles,
		Color(0.30, 0.22, 0.15), Color(0.13, 0.25, 0.12))


# Feuillu : un tronc et trois boules de feuillage.
func _feuillu() -> ArrayMesh:
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.16
	tronc.bottom_radius = 0.28
	tronc.height = 3.6
	tronc.radial_segments = 6
	tronc.rings = 1
	var feuilles := []
	var boules := [[2.0, Vector3(0.0, 4.6, 0.0)], [1.4, Vector3(1.1, 3.8, 0.5)], [1.5, Vector3(-0.9, 4.0, -0.6)]]
	for b in boules:                               # chaque boule : [rayon, position]
		var sphere := SphereMesh.new()
		sphere.radius = b[0]
		sphere.height = b[0] * 1.7                 # un peu aplatie
		sphere.radial_segments = 10
		sphere.rings = 6
		feuilles.append([sphere, Transform3D(Basis(), b[1])])
	return _assembler([[tronc, Transform3D(Basis(), Vector3(0.0, 1.8, 0.0))]], feuilles,
		Color(0.33, 0.25, 0.17), Color(0.22, 0.36, 0.12))
