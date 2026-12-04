# Arbres plantés morceau par morceau : dans les vraies forêts et le long des haies du bocage
# (d'après OpenStreetMap, voir occupation.gd), quelques-uns isolés dans les prés et en ville.
# Sans données (hors ligne) : feuillus en plaine, sapins en altitude, regroupés en bosquets inventés.
# Chaque espèce est un seul « MultiMesh » : Godot dessine des milliers de copies d'un
# même arbre en une fois, ce qui coûte bien moins cher que des milliers de nœuds.
extends Node3D

## Nombre d'emplacements essayés par morceau de 256 m (seuls ceux qui conviennent reçoivent un arbre).
@export var essais: int = 400
## Graine du hasard pour la position des arbres.
@export var graine: int = 7

const FEUILLAGE := preload("res://shaders/feuillage.gdshader")  # shader des feuilles (couleur et vent)
const OCC := preload("res://scripts/occupation.gd")              # numéros des sols
# Chance qu'un emplacement essayé reçoive un arbre, selon le sol réel.
const CHANCES := {OCC.FORET: 0.6, OCC.FORET_RESINEUX: 0.6, OCC.HAIE: 0.9, OCC.BROUSSAILLES: 0.08,
	OCC.PRAIRIE: 0.012, OCC.PARC: 0.04, OCC.VILLE: 0.08, OCC.ZONE_HUMIDE: 0.05}

var _matieres_feuilles: Array[ShaderMaterial] = []   # matières du feuillage, pour régler le vent
var _bosquets := FastNoiseLite.new()                  # bruit qui dessine les zones boisées
var _forme_sapin: ArrayMesh                           # forme d'un sapin, partagée par tous
var _forme_feuillu: ArrayMesh                         # forme d'un feuillu rond (chêne, tilleul…)
var _forme_elance: ArrayMesh                          # forme d'un feuillu élancé (peuplier, bouleau…)
var _matieres_caduques: Array[ShaderMaterial] = []    # feuillages qui changent avec les saisons


## Règle les saisons des feuillus (valeurs de saisons.gd : feuilles, automne, printemps).
func regler_saison(etat: Dictionary) -> void:
	for m in _matieres_caduques:
		m.set_shader_parameter("feuilles", etat["feuilles"])
		m.set_shader_parameter("automne", etat["automne"])
		m.set_shader_parameter("printemps", etat["printemps"])


## Règle le vent dans les feuillages : force (1 = vent moyen) et direction où il va.
func regler_vent(force: float, direction: Vector2) -> void:
	for m in _matieres_feuilles:
		m.set_shader_parameter("force_vent", 0.004 * force)
		m.set_shader_parameter("direction_vent", direction)


## Prépare les formes d'arbres et le bruit des bosquets (appelé une fois au démarrage).
func preparer() -> void:
	_bosquets.seed = graine
	_bosquets.frequency = 0.012                    # bosquets d'environ 80 m
	_forme_sapin = _sapin()
	_forme_feuillu = _feuillu()
	_forme_elance = _elance()


## Plante les arbres d'un morceau de terrain (k = numéro du morceau, taille en mètres).
## « hauteur » donne l'altitude du sol en (x, z), « sol » le numéro du sol réel (occupation.gd).
## Renvoie le nœud qui porte les arbres.
func planter_morceau(k: Vector2i, taille: float, hauteur: Callable, sol: Callable) -> Node3D:
	var hasard := RandomNumberGenerator.new()      # générateur de nombres aléatoires
	hasard.seed = hash(k) ^ graine                 # mêmes arbres à chaque passage dans ce morceau
	var sapins: Array[Transform3D] = []            # positions retenues pour les sapins
	var feuillus: Array[Transform3D] = []          # positions retenues pour les feuillus ronds
	var elances: Array[Transform3D] = []           # positions retenues pour les feuillus élancés
	for i in essais:
		var x := (k.x + hasard.randf()) * taille   # point au hasard dans le morceau
		var z := (k.y + hasard.randf()) * taille
		var cl: int = sol.call(x, z)               # sol réel à cet endroit
		var tirage := hasard.randf()               # tiré dans tous les cas : mêmes arbres à chaque passage
		if cl == OCC.INCONNU:                      # pas de données : bosquets inventés
			var densite := _bosquets.get_noise_2d(x, z)  # -1 à 1 : forêt là où c'est haut
			if densite < 0.1 and tirage > 0.04:    # hors bosquet : quelques arbres isolés seulement
				continue
		elif tirage > CHANCES.get(cl, 0.0):        # route, champ, eau… : pas d'arbre
			continue
		var h: float = hauteur.call(x, z)          # altitude du sol
		if h < 4.0 or h > 700.0:                   # pas sur la plage ni en haute montagne
			continue
		var pente := Vector2(hauteur.call(x + 2.0, z) - hauteur.call(x - 2.0, z),
			hauteur.call(x, z + 2.0) - hauteur.call(x, z - 2.0)).length() / 4.0
		if pente > 0.6:                            # pas dans les pentes raides
			continue
		var echelle := hasard.randf_range(0.7, 1.4)                   # arbres de tailles variées
		if cl == OCC.BROUSSAILLES:
			echelle *= 0.5                                            # arbustes de la lande
		var base := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3.ONE * echelle)  # orientation au hasard
		var t := Transform3D(base, Vector3(x, h - 0.2, z))            # pied légèrement enfoncé
		# Conifères dans les forêts de résineux ; ailleurs feuillus en plaine, sapins en altitude (80 à 250 m).
		var part_sapins := smoothstep(80.0, 250.0, h)
		if cl == OCC.FORET_RESINEUX:
			part_sapins = 0.9
		elif cl == OCC.FORET or cl == OCC.HAIE:
			part_sapins *= 0.3                                        # bois et haies bretons : surtout des feuillus
		var espece := hasard.randf()
		if espece < part_sapins:
			sapins.append(t)
		elif espece > 0.78:                                           # un feuillu sur quatre ou cinq : élancé
			elances.append(t)
		else:
			feuillus.append(t)
	var noeud := Node3D.new()
	_creer_foret(noeud, _forme_sapin, sapins, hasard)
	_creer_foret(noeud, _forme_feuillu, feuillus, hasard)
	_creer_foret(noeud, _forme_elance, elances, hasard)
	return noeud


# Crée le MultiMesh d'une espèce sous « parent » et le remplit avec ses positions.
func _creer_foret(parent: Node3D, maillage: Mesh, positions: Array[Transform3D], hasard: RandomNumberGenerator) -> void:
	if positions.is_empty():
		return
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
	parent.add_child(affichage)


# Matière unie (tronc).
func _matiere_unie(couleur: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = 1.0                              # écorce mate
	return m


# Matière du feuillage, avec la couleur de base de l'espèce (caduc : perd ses feuilles l'hiver).
func _matiere_feuilles(couleur: Color, caduc: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FEUILLAGE
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("caduc", caduc)
	_matieres_feuilles.append(m)                   # gardée pour régler le vent
	if caduc:
		_matieres_caduques.append(m)               # gardée pour régler les saisons
	return m


# Assemble un arbre en deux parties : le tronc (partie 0) et le feuillage (partie 1).
func _assembler(tronc: Array, feuilles: Array, couleur_tronc: Color, couleur_feuilles: Color, caduc: bool) -> ArrayMesh:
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
	maillage.surface_set_material(1, _matiere_feuilles(couleur_feuilles, caduc))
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
		Color(0.30, 0.22, 0.15), Color(0.13, 0.25, 0.12), false)


# Branche : cylindre fin qui part de « depart » vers « bout » (pour les feuillus).
func _branche(depart: Vector3, bout: Vector3, rayon: float) -> Array:
	var c := CylinderMesh.new()
	c.top_radius = rayon * 0.45                    # s'affine vers le bout
	c.bottom_radius = rayon
	c.height = depart.distance_to(bout)
	c.radial_segments = 5                          # très peu de faces
	c.rings = 1
	var axe := (bout - depart).normalized()        # le cylindre est vertical : on le couche le long de la branche
	var cote := Vector3.UP.cross(axe)
	var base := Basis()
	if cote.length() > 0.001:
		base = Basis(cote.normalized(), Vector3.UP.angle_to(axe))
	return [c, Transform3D(base, (depart + bout) * 0.5)]


# Touffe de feuillage (sphère grossière que le shader rend bosselée).
func _touffe(rayon: float, centre: Vector3, aplati := 0.8) -> Array:
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 2.0 * aplati           # un peu aplatie
	sphere.radial_segments = 9
	sphere.rings = 5
	return [sphere, Transform3D(Basis(), centre)]


# Feuillu rond (chêne, tilleul) : tronc, quatre maîtresses branches, sept touffes de feuillage.
func _feuillu() -> ArrayMesh:
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.16
	tronc.bottom_radius = 0.3
	tronc.height = 3.4
	tronc.radial_segments = 6
	tronc.rings = 1
	var bois := [[tronc, Transform3D(Basis(), Vector3(0.0, 1.7, 0.0))]]
	var bouts := [Vector3(1.8, 5.0, 0.6), Vector3(-1.5, 5.4, -0.9), Vector3(0.3, 6.2, -1.6), Vector3(-0.4, 5.6, 1.7)]
	for b in bouts:                                # branches visibles l'hiver à travers les ramilles
		bois.append(_branche(Vector3(0.0, 3.0, 0.0), b, 0.13))
	var feuilles := []
	var touffes := [[1.9, Vector3(0.0, 5.4, 0.0)], [1.5, Vector3(1.6, 4.7, 0.5)], [1.4, Vector3(-1.4, 4.9, -0.8)],
		[1.3, Vector3(0.3, 6.3, -1.3)], [1.3, Vector3(-0.4, 5.3, 1.6)], [1.1, Vector3(1.0, 6.4, 0.9)], [1.2, Vector3(-1.2, 6.0, 0.7)]]
	for t in touffes:                              # chaque touffe : [rayon, position]
		feuilles.append(_touffe(t[0], t[1]))
	return _assembler(bois, feuilles, Color(0.33, 0.29, 0.24), Color(0.21, 0.34, 0.12), true)


# Feuillu élancé (peuplier, bouleau, frêne) : tronc haut et clair, houppier étroit.
func _elance() -> ArrayMesh:
	var tronc := CylinderMesh.new()
	tronc.top_radius = 0.1
	tronc.bottom_radius = 0.22
	tronc.height = 7.0
	tronc.radial_segments = 6
	tronc.rings = 1
	var bois := [[tronc, Transform3D(Basis(), Vector3(0.0, 3.5, 0.0))]]
	for b in [Vector3(0.9, 7.5, 0.3), Vector3(-0.7, 8.5, -0.5), Vector3(0.2, 9.5, 0.8)]:
		bois.append(_branche(Vector3(0.0, 4.5, 0.0), b, 0.08))
	var feuilles := []
	for t in [[1.3, Vector3(0.0, 5.8, 0.0)], [1.2, Vector3(0.4, 7.4, 0.2)], [1.1, Vector3(-0.3, 8.8, -0.2)], [0.8, Vector3(0.1, 10.0, 0.1)]]:
		feuilles.append(_touffe(t[0], t[1], 1.0))
	return _assembler(bois, feuilles, Color(0.52, 0.49, 0.44), Color(0.25, 0.37, 0.14), true)
