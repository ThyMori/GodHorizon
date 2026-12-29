# Apparence du personnage (1.79.0) : applique un visage (noyau/visage.gd) sur le modèle importé, dans le monde
# (joueur/corps.gd) comme dans l'aperçu du sac et du miroir (interface/apercu_personnage.gd) :
# teint et carrure (matière de la peau), iris, sourcils, cheveux et barbe (géométrie de joueur/coiffure.gd,
# accrochée à l'os de la tête pour suivre les animations).
extends RefCounted

const VISAGE := preload("res://noyau/visage.gd")          # choix possibles, couleurs
# (1.96.1) coiffures modelées dans Blender (outils/personnage_mh/cheveux.py) : rang de coiffure -> fichier
const COIFFURES_MODELEES := {
	2: "res://modeles/cheveux/courte.glb", 3: "res://modeles/cheveux/mi_longue.glb", 4: "res://modeles/cheveux/longue.glb",
	5: "res://modeles/cheveux/queue.glb", 6: "res://modeles/cheveux/crete.glb", 7: "res://modeles/cheveux/frisee.glb",
}
const COIFFURE := preload("res://joueur/coiffure.gd")     # formes des cheveux et de la barbe
const OEIL := preload("res://joueur/oeil.gdshader")       # iris recoloré

## Pièces dessinées sur la tête (yeux et sourcils, cheveux, barbe) : le corps les cache à la 1re personne.
var pieces: Array[GeometryInstance3D] = []

var _modele: Node3D                                       # le modèle importé
var _squelette: Skeleton3D                                # son squelette
var _peaux: Array[ShaderMaterial]                         # matières de la peau (teint)
var _yeux: ShaderMaterial                                 # matière de l'iris
var _sourcils: StandardMaterial3D                         # matière des sourcils
var _face: MeshInstance3D                                 # maillage des yeux et sourcils
var _attache: BoneAttachment3D                            # suit l'os de la tête : cheveux et barbe
var _tete := {}                                           # triangles de la tête du modèle : {sommets, normales}
var _coiffure_modelee: Array[MeshInstance3D] = []        # (1.96.1) pièces de la coiffure modelée dans Blender (cachées sous un bonnet)
var _calotte: MeshInstance3D                              # la calotte de cheveux (cachée sous un bonnet)
var _couvert := false                                     # vrai : un bonnet couvre la tête
var _courant := {}                                        # visage appliqué en dernier


## Prépare le modèle (à appeler une fois, après la création des matières de la peau).
## `peaux` : les matières de la peau déjà créées par l'appelant (elles reçoivent le teint).
func _init(modele: Node3D, peaux: Array[ShaderMaterial]) -> void:
	_modele = modele
	_peaux = peaux
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0] as Skeleton3D
	for n: Node in modele.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var importee := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if importee == null:
				continue
			if importee.resource_name.contains("Eyes"):
				_yeux = ShaderMaterial.new()
				_yeux.shader = OEIL
				_yeux.set_shader_parameter("texture_oeil", importee.albedo_texture)
				mi.set_surface_override_material(s, _yeux)
				_face = mi
			elif importee.resource_name.contains("Hair"):
				_sourcils = importee.duplicate() as StandardMaterial3D
				_sourcils.vertex_color_use_as_albedo = false        # la couleur des points du glTF est blanche
				mi.set_surface_override_material(s, _sourcils)
				_face = mi
			elif importee.resource_name.contains("Superhero") and _tete.is_empty():
				_tete = _triangles_tete(mi.mesh, s)
	if _face != null:
		pieces.append(_face)                              # yeux et sourcils : cachés à la 1re personne comme le reste


## (1.79.0) Un bonnet couvre la tête : la calotte de cheveux est cachée (rideau, queue et barbe restent).
func couvrir(oui: bool) -> void:
	_couvert = oui                                          # (1.97.2) en jeu, corps._tete_visible a le dernier mot (1re personne : tout caché)
	if _calotte != null and is_instance_valid(_calotte):
		_calotte.visible = not oui
	for m: MeshInstance3D in _coiffure_modelee:           # coiffure modelée : cachée sous un bonnet
		if is_instance_valid(m):
			m.visible = not oui


## (1.97.2) Vrai si cette pièce est cachée par un bonnet (calotte ou coiffure modelée) : la vue ne doit pas la remontrer.
func cachee_par_bonnet(piece: GeometryInstance3D) -> bool:
	return _couvert and (piece == _calotte or _coiffure_modelee.has(piece))


## Applique un visage. Rend vrai si les pièces de la tête ont changé (le corps doit alors refaire ses ombres).
func appliquer(v: Dictionary) -> bool:
	var visage := VISAGE.nettoyer(v)
	var cheveux := VISAGE.couleur_cheveux(visage)
	for m: ShaderMaterial in _peaux:
		m.set_shader_parameter("teint", Vector3(VISAGE.teint(visage).r, VISAGE.teint(visage).g, VISAGE.teint(visage).b))
	if _yeux != null:
		_yeux.set_shader_parameter("couleur_iris", VISAGE.couleur_yeux(visage))
	if _sourcils != null:
		var sc := cheveux.darkened(0.05)                  # (1.96.1) sourcils plus clairs et plus doux (moins durs)
		_sourcils.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sourcils.albedo_color = Color(sc.r, sc.g, sc.b, 0.6)
	if _modele != null:
		var f := VISAGE.facteur_carrure(visage)
		_modele.scale = Vector3(f, 1.0, f)                # carrure : largeur et épaisseur, pas la taille
	if not _courant.is_empty() and int(_courant["coiffure"]) == int(visage["coiffure"]) and int(_courant["barbe"]) == int(visage["barbe"]) \
			and _attache != null:
		_teinter(cheveux)                                 # seule la couleur change : on garde les formes
		_courant = visage
		return false
	_courant = visage
	_reconstruire(visage, cheveux)
	return true


# Refait les cheveux et la barbe de la tête.
func _reconstruire(visage: Dictionary, cheveux: Color) -> void:
	for p: GeometryInstance3D in pieces:
		if p != _face and is_instance_valid(p):
			p.queue_free()
	pieces.assign([_face] if _face != null else [])
	_calotte = null
	_coiffure_modelee.clear()
	if _squelette == null:
		return
	var os := _squelette.find_bone("Head")
	if os < 0:
		return
	if _attache == null:
		_attache = BoneAttachment3D.new()
		_attache.bone_name = "Head"
		_squelette.add_child(_attache)
	for n: Node in _attache.get_children():
		n.queue_free()
	var fixe := Node3D.new()                              # les formes sont données au repos : on les ramène à l'os
	fixe.transform = _squelette.get_bone_global_rest(os).affine_inverse()
	_attache.add_child(fixe)
	var rang := int(visage["coiffure"])
	if COIFFURES_MODELEES.has(rang):                      # (1.96.1) vraies mèches modelées dans Blender
		_poser_coiffure_modelee(fixe, rang, cheveux)
	else:
		var calotte := COIFFURE.calotte(rang)
		if calotte != null:
			_calotte = _ajouter(fixe, calotte, cheveux, bool((COIFFURE.CALOTTES[rang] as Dictionary).get("translucide", false)))
			_calotte.visible = not _couvert
		if rang == 6:
			_ajouter(fixe, COIFFURE.crete(), cheveux, false)
	var barbe: Dictionary = COIFFURE.barbe(int(visage["barbe"]), _tete.get("sommets", PackedVector3Array()), _tete.get("normales", PackedVector3Array()))
	if not barbe.is_empty():
		_ajouter(fixe, barbe["mesh"], cheveux, bool(barbe["translucide"]), true)


# (1.96.1) Pose une coiffure modelée : le glb donne les mèches (rubans à brins) et une calotte sombre sous elles.
func _poser_coiffure_modelee(parent: Node3D, rang: int, couleur: Color) -> void:
	var scene := load(COIFFURES_MODELEES[rang]) as PackedScene
	if scene == null:
		return
	var racine := scene.instantiate()
	for n: Node in racine.find_children("*", "MeshInstance3D", true, false):
		var source := n as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.mesh = source.mesh
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true               # dégradé racine sombre, pointe claire, par mèche
		m.cull_mode = BaseMaterial3D.CULL_DISABLED        # les rubans se voient des deux côtés
		m.roughness = 0.6
		m.albedo_color = couleur
		var d := source.mesh.surface_get_material(0) as StandardMaterial3D
		if d != null and d.albedo_texture != null:        # les mèches ont une texture de brins avec transparence
			m.albedo_texture = d.albedo_texture
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.45
		mi.set_surface_override_material(0, m)
		parent.add_child(mi)
		pieces.append(mi)
		_coiffure_modelee.append(mi)
		mi.visible = not _couvert
	racine.free()                                         # la scène importée ne sert plus : les maillages sont repris


# Une pièce de cheveux ou de barbe dans le nœud d'accroche.
func _ajouter(parent: Node3D, mesh: Mesh, couleur: Color, translucide: bool, fondu := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED            # fines nappes : visibles des deux côtés
	m.roughness = 0.65
	m.albedo_color = couleur
	if translucide or fondu:                               # barbe naissante, crâne rasé, bords de la barbe qui fondent
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(couleur.r, couleur.g, couleur.b, 0.45 if translucide else 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_surface_override_material(0, m)
	parent.add_child(mi)
	pieces.append(mi)
	return mi


# Change seulement la couleur des cheveux et de la barbe déjà posés.
func _teinter(couleur: Color) -> void:
	for p: GeometryInstance3D in pieces:
		if p == _face:
			continue
		var m := (p as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
		if m != null:
			m.albedo_color = Color(couleur.r, couleur.g, couleur.b, m.albedo_color.a)


# Triangles de la tête du modèle (sommets en rang de 3 et normales), pour dessiner la barbe dessus.
static func _triangles_tete(mesh: Mesh, surface: int) -> Dictionary:
	var a := mesh.surface_get_arrays(surface)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size():
			idx[i] = i
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	for t in idx.size() / 3:
		var p0 := v[idx[t * 3]]
		var p1 := v[idx[t * 3 + 1]]
		var p2 := v[idx[t * 3 + 2]]
		if minf(p0.y, minf(p1.y, p2.y)) < 1.50 or p0.z < -0.07:
			continue                                      # seulement la tête et le haut du cou
		sv.append(p0)
		sv.append(p1)
		sv.append(p2)
		sn.append(n[idx[t * 3]])
		sn.append(n[idx[t * 3 + 1]])
		sn.append(n[idx[t * 3 + 2]])
	return {"sommets": sv, "normales": sn}
