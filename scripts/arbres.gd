# Arbres plantés morceau par morceau : dans les vraies forêts et le long des haies du bocage
# (d'après OpenStreetMap, voir occupation.gd), quelques-uns isolés dans les prés et en ville.
# Sans données (hors ligne) : feuillus en plaine, sapins en altitude, regroupés en bosquets inventés.
# Chaque forme d'arbre est un seul « MultiMesh » : Godot dessine des milliers de copies d'un
# même arbre en une fois, ce qui coûte bien moins cher que des milliers de nœuds.
# Deux versions de chaque forme : détaillée près du joueur (branches, touffes), simplifiée
# au-delà de DISTANCE_DETAIL (quelques dizaines de triangles), pour avoir des forêts denses.
# Chaque arbre a sa taille, sa largeur et son inclinaison : aucun n'est la copie exacte d'un autre.
extends Node3D

## Nombre d'emplacements essayés par morceau de 256 m (seuls ceux qui conviennent reçoivent un arbre).
@export var essais: int = 900
## Graine du hasard pour la position des arbres.
@export var graine: int = 7
## Distance (m) au-delà de laquelle un morceau montre ses arbres simplifiés.
@export var distance_detail: float = 300.0

const FEUILLAGE := preload("res://shaders/feuillage.gdshader")  # shader des feuilles (couleur, vent, saisons)
const OCC := preload("res://scripts/occupation.gd")              # numéros des sols
const CLIMAT := preload("res://scripts/climat.gd")               # climat du lieu : densité, sapins, palmiers, limite des arbres
const TERRAIN_REEL := preload("res://scripts/terrain_reel.gd")   # lieu du monde (latitude, longitude)
const PALMIER := 5                                               # numéro de la forme du palmier
# Chance qu'un emplacement essayé reçoive un arbre, selon le sol réel (900 essais : forêts denses,
# environ un arbre pour 120 m² ; ailleurs la même quantité qu'avant).
const CHANCES := {OCC.FORET: 0.6, OCC.FORET_RESINEUX: 0.6, OCC.HAIE: 0.5, OCC.BROUSSAILLES: 0.04,
	OCC.PRAIRIE: 0.005, OCC.PARC: 0.02, OCC.VILLE: 0.035, OCC.ZONE_HUMIDE: 0.025}

# Formes de feuillus : [hauteur du tronc, rayon du houppier, étirement vertical du houppier,
# nombre de maîtresses branches, couleur des feuilles, couleur de l'écorce].
const MODELES_FEUILLUS := [
	[3.0, 3.4, 0.85, 5, Color(0.21, 0.34, 0.12), Color(0.33, 0.29, 0.24)],   # rond (chêne, tilleul)
	[4.5, 1.9, 1.9, 4, Color(0.25, 0.37, 0.14), Color(0.55, 0.52, 0.47)],   # élancé (peuplier, bouleau, frêne)
	[2.4, 4.3, 0.6, 6, Color(0.19, 0.31, 0.11), Color(0.30, 0.26, 0.22)],   # étalé (vieux chêne, noyer)
	[1.8, 1.9, 1.0, 4, Color(0.24, 0.36, 0.13), Color(0.36, 0.31, 0.26)],   # petit (charme, érable champêtre, jeune arbre)
]

var _matieres_feuilles: Array[ShaderMaterial] = []   # matières du feuillage, pour régler le vent
var _matieres_caduques: Array[ShaderMaterial] = []   # feuillages qui changent avec les saisons
var _bosquets := FastNoiseLite.new()                  # bruit qui dessine les zones boisées
var _formes: Array[ArrayMesh] = []                    # formes détaillées : 0 = sapin, 1 à 4 = feuillus, 5 = palmier
var _formes_loin: Array[ArrayMesh] = []               # mêmes formes, simplifiées
var _matieres_bois := []                              # [matière, conifère ?] : écorces à poser quand les photos arrivent


## Pose les photos d'écorce sur les troncs et les branches (feuillus et sapins).
func regler_ecorces(feuillu: Texture2D, feuillu_normale: Texture2D, sapin: Texture2D, sapin_normale: Texture2D) -> void:
	for paire in _matieres_bois:
		var m: StandardMaterial3D = paire[0]
		var photo: Texture2D = sapin if paire[1] else feuillu
		var relief: Texture2D = sapin_normale if paire[1] else feuillu_normale
		if photo == null:
			continue
		m.albedo_texture = photo
		m.albedo_color = Color(minf(m.albedo_color.r * 2.6, 1.0), minf(m.albedo_color.g * 2.6, 1.0), minf(m.albedo_color.b * 2.6, 1.0))   # la photo donne déjà la couleur
		if relief != null:
			m.normal_enabled = true
			m.normal_texture = relief
		m.uv1_triplanar = true                         # posée sur les trois faces : jamais étirée sur les branches
		m.uv1_scale = Vector3(0.9, 0.9, 0.9)           # une photo pour un peu plus d'un mètre d'écorce


## Règle les saisons des feuillus (valeurs de saisons.gd : feuilles, automne, printemps).
func regler_saison(etat: Dictionary) -> void:
	for m in _matieres_caduques:
		m.set_shader_parameter("feuilles", etat["feuilles"])
		m.set_shader_parameter("automne", etat["automne"])
		m.set_shader_parameter("printemps", etat["printemps"])


## Teinte des feuillages selon le climat (biome de climat.gd) : plus profonde aux tropiques, grise au sud.
func regler_climat(biome: Dictionary) -> void:
	var t: Color = biome.get("feuilles", Color(1, 1, 1))
	for m in _matieres_feuilles:
		m.set_shader_parameter("teinte_climat", Vector3(t.r, t.g, t.b))


## Règle le vent dans les feuillages : force (1 = vent moyen) et direction où il va.
func regler_vent(force: float, direction: Vector2) -> void:
	for m in _matieres_feuilles:
		m.set_shader_parameter("force_vent", 0.004 * force)
		m.set_shader_parameter("direction_vent", direction)


## Prépare les formes d'arbres et le bruit des bosquets (appelé une fois au démarrage).
func preparer() -> void:
	_bosquets.seed = graine
	_bosquets.frequency = 0.012                    # bosquets d'environ 80 m
	_formes.append(_sapin(false))
	_formes_loin.append(_sapin(true))
	for i in MODELES_FEUILLUS.size():
		_formes.append(_feuillu(MODELES_FEUILLUS[i], 100 + i, false))
		_formes_loin.append(_feuillu(MODELES_FEUILLUS[i], 100 + i, true))
	_formes.append(_palmier(false))                # 5 : palmier (tropiques, déserts, côtes chaudes)
	_formes_loin.append(_palmier(true))


## Plante les arbres d'un morceau de terrain (k = numéro du morceau, taille en mètres).
## « hauteur » donne l'altitude du sol en (x, z), « sol » le numéro du sol réel (occupation.gd).
## Renvoie le nœud qui porte les arbres.
## « pilote » (le terrain) : si donné, on lui rend la main tous les 60 essais (await pilote.souffler()).
func planter_morceau(k: Vector2i, taille: float, hauteur: Callable, sol: Callable, pilote: Object = null) -> Node3D:
	var hasard := RandomNumberGenerator.new()      # générateur de nombres aléatoires
	hasard.seed = hash(k) ^ graine                 # mêmes arbres à chaque passage dans ce morceau
	var places := []                               # pour chaque forme : liste des positions
	for i in _formes.size():
		places.append([])
	var centre := Vector3((k.x + 0.5) * taille, 0.0, (k.y + 0.5) * taille)   # milieu du morceau
	var lieu: Vector2 = TERRAIN_REEL.lat_lon(centre.x, centre.z)   # latitude, longitude du milieu du morceau
	var biome := CLIMAT.biome(lieu.x, lieu.y)       # climat de ce morceau (change quand on voyage)
	var densite: float = biome["densite"]          # désert : très peu d'arbres ; tropiques : davantage
	var limite: float = biome["limite_arbres"]     # altitude où les arbres s'arrêtent
	for i in essais:
		if pilote != null and i % 60 == 59:
			await pilote.souffler()                    # l'image est pleine : on reprend à la suivante
		var x := (k.x + hasard.randf()) * taille   # point au hasard dans le morceau
		var z := (k.y + hasard.randf()) * taille
		var cl: int = sol.call(x, z)               # sol réel à cet endroit
		var tirage := hasard.randf()               # tiré dans tous les cas : mêmes arbres à chaque passage
		if cl == OCC.INCONNU:                      # pas de données : bosquets inventés
			var bosquet := _bosquets.get_noise_2d(x, z)  # -1 à 1 : forêt là où c'est haut
			if (bosquet < 0.1 and tirage > 0.02 * densite) or tirage > 0.5 * minf(densite, 1.0):   # hors bosquet : quelques arbres isolés seulement
				continue
		elif cl == OCC.FORET or cl == OCC.FORET_RESINEUX:
			if tirage > CHANCES[cl] * clampf(densite, 0.5, 1.0):   # vraie forêt : dense même en climat sec
				continue
		elif tirage > CHANCES.get(cl, 0.0) * densite:   # route, champ, eau… : pas d'arbre
			continue
		var h: float = hauteur.call(x, z)          # altitude du sol
		if h < 4.0 or h > limite + (tirage - 0.5) * 200.0:   # pas sur la plage ni au-dessus de la limite des arbres
			continue
		var pente := Vector2(hauteur.call(x + 2.0, z) - hauteur.call(x - 2.0, z),
			hauteur.call(x, z + 2.0) - hauteur.call(x, z - 2.0)).length() / 4.0
		if pente > 0.6:                            # pas dans les pentes raides
			continue
		# Taille et silhouette propres à chaque arbre : hauteur de 0,55 à 1,6 fois, largeur indépendante.
		var grandeur := pow(hasard.randf(), 1.6) * 1.05 + 0.55   # beaucoup d'arbres moyens, quelques géants
		if cl == OCC.BROUSSAILLES:
			grandeur *= 0.45                                          # arbustes de la lande
		var largeur := grandeur * hasard.randf_range(0.75, 1.3)
		var penche := Vector3(hasard.randf_range(-1.0, 1.0), 0.0, hasard.randf_range(-1.0, 1.0)).normalized()
		var base := Basis(Vector3.UP, hasard.randf() * TAU)          # orientation au hasard
		base = Basis(penche.cross(Vector3.UP).normalized(), hasard.randf_range(0.0, 0.07)) * base   # tronc un peu penché (jusqu'à 4°)
		base = base * Basis.from_scale(Vector3(largeur, grandeur, largeur))
		var t := Transform3D(base, Vector3(x, h - 0.2, z) - centre)   # pied légèrement enfoncé, position dans le morceau
		# Conifères dans les forêts de résineux ; ailleurs selon le climat, et de plus en plus en montagne
		# (les 900 derniers mètres sous la limite des arbres).
		var part_sapins := maxf(biome["resineux"], smoothstep(limite - 900.0, limite - 300.0, h))
		if cl == OCC.FORET_RESINEUX:
			part_sapins = 0.9
		elif cl == OCC.FORET or cl == OCC.HAIE:
			part_sapins *= 0.3                                        # bois et haies bretons : surtout des feuillus
		var espece := hasard.randf()
		var palmier := hasard.randf() < float(biome["palmiers"]) and cl != OCC.FORET_RESINEUX
		if espece < part_sapins:
			places[0].append(t)
		elif palmier:
			places[PALMIER].append(t)
		else:
			var choix := hasard.randf()                               # rond 45 %, élancé 20 %, étalé 15 %, petit 20 %
			var forme := 1 if choix < 0.45 else (2 if choix < 0.65 else (3 if choix < 0.8 else 4))
			places[forme].append(t)
	var noeud := Node3D.new()
	var proches := Node3D.new()                    # version détaillée
	var lointains := Node3D.new()                  # version simplifiée
	noeud.add_child(proches)
	noeud.add_child(lointains)
	for i in _formes.size():
		_creer_foret(proches, _formes[i], places[i], centre, hasard, true)
		_creer_foret(lointains, _formes_loin[i], places[i], centre, hasard, false)
	return noeud


# Crée le MultiMesh d'une forme sous « parent », placé au milieu du morceau (la distance
# au joueur est mesurée depuis là), et le remplit avec ses positions.
func _creer_foret(parent: Node3D, maillage: Mesh, positions: Array, centre: Vector3, hasard: RandomNumberGenerator, detail: bool) -> void:
	if positions.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D   # positions en 3D
	mm.use_colors = true                           # une teinte par arbre
	mm.mesh = maillage
	mm.instance_count = positions.size()           # nombre d'arbres
	var teintes := RandomNumberGenerator.new()     # mêmes teintes pour les deux versions
	teintes.seed = hasard.seed + positions.size()
	for i in positions.size():
		mm.set_instance_transform(i, positions[i])
		var v := teintes.randf_range(0.8, 1.15)    # feuillage plus ou moins clair
		mm.set_instance_color(i, Color(v, v * teintes.randf_range(0.95, 1.05), v))
	var affichage := MultiMeshInstance3D.new()
	affichage.multimesh = mm
	affichage.position = centre                    # milieu du morceau
	if detail:
		affichage.visibility_range_end = distance_detail          # détaillé seulement près du joueur
		affichage.visibility_range_end_margin = 20.0
	else:
		affichage.visibility_range_begin = distance_detail        # simplifié au loin
		affichage.visibility_range_begin_margin = 20.0
		affichage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # trop loin pour les ombres
	parent.add_child(affichage)


# Matière du bois (tronc, branches), unie en attendant la photo d'écorce.
func _matiere_unie(couleur: Color, conifere: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = 1.0                              # écorce mate
	_matieres_bois.append([m, conifere])           # gardée pour lui poser l'écorce
	return m


# Matière du feuillage, avec la couleur de base de l'espèce (caduc : perd ses feuilles l'hiver).
# relief : bosses des touffes (m), -1 = valeur habituelle.
func _matiere_feuilles(couleur: Color, caduc: bool, lointain: bool, relief := -1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FEUILLAGE
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("caduc", caduc)
	m.set_shader_parameter("lointain", lointain)
	m.set_shader_parameter("bosses", relief if relief >= 0.0 else (0.7 if lointain else 1.0))
	_matieres_feuilles.append(m)                   # gardée pour régler le vent
	if caduc:
		_matieres_caduques.append(m)               # gardée pour régler les saisons
	return m


# Assemble un arbre en deux parties : le bois (partie 0) et le feuillage (partie 1).
func _assembler(bois: Array, feuilles: Array, couleur_bois: Color, couleur_feuilles: Color, caduc: bool, lointain: bool, relief := -1.0) -> ArrayMesh:
	var maillage := ArrayMesh.new()
	var st := SurfaceTool.new()
	for morceau in bois:                           # chaque morceau : [forme, position]
		st.append_from(morceau[0], 0, morceau[1])
	st.commit(maillage)                            # ajoute le bois au maillage
	st = SurfaceTool.new()
	for morceau in feuilles:
		st.append_from(morceau[0], 0, morceau[1])
	st.commit(maillage)                            # ajoute le feuillage
	maillage.surface_set_material(0, _matiere_unie(couleur_bois, not caduc))   # les sapins ne sont pas caducs
	maillage.surface_set_material(1, _matiere_feuilles(couleur_feuilles, caduc, lointain, relief))
	return maillage


# Cylindre qui s'affine, de « depart » à « bout » (tronc ou branche).
func _branche(depart: Vector3, bout: Vector3, rayon: float, faces := 5) -> Array:
	var c := CylinderMesh.new()
	c.top_radius = rayon * 0.5                     # s'affine vers le bout
	c.bottom_radius = rayon
	c.height = depart.distance_to(bout)
	c.radial_segments = faces                      # très peu de faces
	c.rings = 1
	c.cap_top = false                              # bouts invisibles : pas de couvercle
	c.cap_bottom = false
	var axe := (bout - depart).normalized()        # le cylindre est vertical : on le couche le long de la branche
	var cote := Vector3.UP.cross(axe)
	var base := Basis()
	if cote.length() > 0.001:
		base = Basis(cote.normalized(), Vector3.UP.angle_to(axe))
	return [c, Transform3D(base, (depart + bout) * 0.5)]


# Touffe de feuillage (sphère grossière que le shader rend bosselée).
func _touffe(rayon: float, centre: Vector3, aplati: float, segments: int, anneaux: int) -> Array:
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 2.0 * aplati
	sphere.radial_segments = segments
	sphere.rings = anneaux
	return [sphere, Transform3D(Basis(), centre)]


# Sapin : un tronc fin et trois cônes empilés (deux en version lointaine).
func _sapin(lointain: bool) -> ArrayMesh:
	var bois := [_branche(Vector3.ZERO, Vector3(0.0, 4.5, 0.0), 0.22, 3 if lointain else 6)]
	var feuilles := []
	var etages := 2 if lointain else 3
	for i in etages:                               # étages de plus en plus petits
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0                      # pointe
		cone.bottom_radius = 2.0 - i * (0.75 if lointain else 0.5)
		cone.height = (4.6 if lointain else 3.4) - i * 0.6
		cone.radial_segments = 5 if lointain else 9
		cone.rings = 1
		cone.cap_bottom = not lointain             # de loin on ne voit pas dessous
		var y := 2.2 + i * (2.6 if lointain else 1.8) + cone.height * 0.5   # hauteur du centre de l'étage
		feuilles.append([cone, Transform3D(Basis(), Vector3(0.0, y, 0.0))])
	return _assembler(bois, feuilles, Color(0.30, 0.22, 0.15), Color(0.13, 0.25, 0.12), false, lointain)


# Palmier : stipe (tronc) courbé et élancé, couronne de palmes qui retombent.
# Version lointaine : tronc plus simple, six palmes d'un seul tenant.
func _palmier(lointain: bool) -> ArrayMesh:
	var points := [Vector3.ZERO, Vector3(0.25, 3.0, 0.0), Vector3(0.65, 6.0, 0.0), Vector3(1.0, 8.5, 0.0)]   # stipe penché
	var bois := []
	for i in 3:
		bois.append(_branche(points[i], points[i + 1], 0.24 - i * 0.03, 3 if lointain else 6))
	var sommet: Vector3 = points[3]
	var feuilles := [_touffe(0.45, sommet, 1.0, 6, 3)]        # cœur de la couronne
	var nb := 6 if lointain else 9
	for i in nb:
		var cap := TAU * (i + 0.3 * sin(i * 2.7)) / nb       # palmes réparties tout autour
		var tourne := Basis(Vector3.UP, cap)
		var depart := sommet
		var morceaux := [[1.6, -0.25], [1.5, 0.55]] if not lointain else [[2.6, 0.2]]   # [longueur, retombée (rad)]
		for m in morceaux:
			var longueur: float = m[0]
			var penche := tourne * Basis(Vector3(0.0, 0.0, 1.0), -float(m[1]))   # la palme s'incline vers le bas
			var milieu: Vector3 = depart + penche * Vector3(longueur * 0.5, 0.0, 0.0)
			var sphere := SphereMesh.new()                     # foliole : ellipsoïde très aplati
			sphere.radius = 1.0
			sphere.height = 2.0
			sphere.radial_segments = 6 if lointain else 8
			sphere.rings = 3
			feuilles.append([sphere, Transform3D(penche * Basis.from_scale(Vector3(longueur * 0.5, 0.06, 0.42)), milieu)])
			depart = depart + penche * Vector3(longueur, 0.0, 0.0)
	return _assembler(bois, feuilles, Color(0.45, 0.40, 0.32), Color(0.20, 0.34, 0.10), false, lointain, 0.05)   # palmes lisses (pas de touffes)


# Feuillu fabriqué d'après un modèle (voir MODELES_FEUILLUS) : tronc, maîtresses branches,
# rameaux, et une touffe de feuilles au bout de chaque rameau. Version lointaine : tronc et
# deux ou trois grosses touffes seulement.
func _feuillu(modele: Array, numero: int, lointain: bool) -> ArrayMesh:
	var tronc_h: float = modele[0]
	var rayon: float = modele[1]
	var etire: float = modele[2]
	var nb_branches: int = modele[3]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = numero                           # même forme à chaque lancement
	var centre := Vector3(0.0, tronc_h + rayon * etire * 0.75, 0.0)   # milieu du houppier
	var bois := [_branche(Vector3.ZERO, Vector3(0.0, tronc_h + rayon * etire * 0.5, 0.0), 0.28, 3 if lointain else 6)]
	var feuilles := []
	if lointain:
		feuilles.append(_touffe(rayon * 0.85, centre, etire * 0.9, 6, 3))
		feuilles.append(_touffe(rayon * 0.55, centre + Vector3(rayon * 0.35, rayon * etire * 0.35, -rayon * 0.2), etire, 5, 3))
		return _assembler(bois, feuilles, modele[5], modele[4], true, true)
	for b in nb_branches:
		var angle := TAU * (b + hasard.randf_range(-0.2, 0.2)) / nb_branches   # réparties tout autour
		var depart := Vector3(0.0, tronc_h * hasard.randf_range(0.8, 1.15), 0.0)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var montee := hasard.randf_range(0.45, 1.0) * etire                  # branches plus ou moins dressées
		var bout := centre + dir * rayon * 0.6 + Vector3(0.0, (montee - 0.6) * rayon * 0.6, 0.0)
		bois.append(_branche(depart, bout, 0.13))
		for r in 2:                                                          # deux rameaux par branche
			var a2 := angle + hasard.randf_range(-0.7, 0.7)
			var bout2 := bout + Vector3(cos(a2), hasard.randf_range(0.2, 0.9) * etire, sin(a2)) * rayon * 0.42
			bois.append(_branche(bout, bout2, 0.06, 4))
			var taille := rayon * hasard.randf_range(0.34, 0.46)
			feuilles.append(_touffe(taille, bout2, 0.85, 7, 4))              # feuilles au bout du rameau
	feuilles.append(_touffe(rayon * 0.5, centre, etire * 0.8, 7, 4))         # cœur du houppier (bouche les trous)
	return _assembler(bois, feuilles, modele[5], modele[4], true, false)
