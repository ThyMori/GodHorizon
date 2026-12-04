# Corps du joueur : mannequin articulé (Quaternius, CC0, modeles/personnage/) habillé par ce script,
# animé selon ce que fait le joueur (immobile, marche, course, saut, nage, assis dans l'eVTOL).
# Vue à la 1re personne : on voit son corps, ses bras et ses jambes en baissant les yeux (tête cachée).
# Touche F : vue à la 3e personne, caméra derrière l'épaule, qui ne traverse pas les murs.
extends Node3D

const MODELE := "res://modeles/personnage/personnage.gltf"
const CACHER_TETE := preload("res://scripts/cacher_tete.gd")
# Couleurs (sRGB) des parties du corps, choisies d'après les os qui les portent.
const PEAU := Color(0.80, 0.62, 0.52)
const VESTE := Color(0.24, 0.27, 0.22)         # veste de toile vert olive
const PANTALON := Color(0.17, 0.18, 0.21)      # pantalon sombre
const CHAUSSURES := Color(0.13, 0.11, 0.10)    # chaussures de marche brunes
# Vitesse (m/s) à laquelle chaque animation colle au sol sans glisser (mesurée à l'œil, à corriger).
const VITESSE_MARCHE := 1.5
const VITESSE_JOGGING := 3.3
const VITESSE_SPRINT := 6.5

## Vrai : vue à la 3e personne.
var troisieme := false

var _anim: AnimationPlayer                     # lecteur des animations du modèle
var _tete_cachee                               # modificateur qui cache la tête (1re personne)
var _actuelle := ""                            # animation en cours
@onready var _joueur: CharacterBody3D = get_parent()
@onready var _tete: Node3D = _joueur.get_node("Tete")
@onready var _camera: Camera3D = _joueur.get_node("Tete/Camera")
@onready var _evtol = _joueur.get_parent().get_node_or_null("Evtol")


func _ready() -> void:
	var scene := load(MODELE) as PackedScene
	if scene == null:
		push_warning("Personnage introuvable : " + MODELE)   # le jeu continue sans corps
		return
	var modele := scene.instantiate()
	modele.rotation.y = PI                     # le modèle regarde vers +z, le joueur vers -z
	add_child(modele)
	_anim = modele.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for nom in _anim.get_animation_list():
			if nom.ends_with("_Loop"):
				_anim.get_animation(nom).loop_mode = Animation.LOOP_LINEAR   # marche, course… en boucle
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_tete_cachee = CACHER_TETE.new()
		squelettes[0].add_child(_tete_cachee)          # passe après l'animation, à chaque image
	for mi in modele.find_children("*", "MeshInstance3D", true, false):
		_habiller(mi as MeshInstance3D)
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_F                    # F (même place sur AZERTY et QWERTY)
	if not InputMap.has_action("vue"):
		InputMap.add_action("vue")
		InputMap.action_add_event("vue", touche)
	_appliquer_vue()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("vue"):
		troisieme = not troisieme                      # 1re ↔ 3e personne
		_appliquer_vue()


# Place le corps et la caméra selon la vue choisie.
func _appliquer_vue() -> void:
	if _tete_cachee != null:
		_tete_cachee.cachee = not troisieme
	# 1re personne : corps un peu en arrière de la caméra (on ne voit pas l'intérieur du cou).
	position.z = 0.0 if troisieme else 0.2
	if not troisieme:
		_camera.position = Vector3.ZERO                # caméra dans les yeux


func _process(delta: float) -> void:
	if _anim == null:
		return
	_choisir_animation()
	if troisieme:
		_placer_camera_derriere()
	# Assis dans l'eVTOL : le corps remonte sur le siège (la pose assise est plus basse).
	var assis: bool = _evtol != null and _evtol.pilote
	position.y = move_toward(position.y, 0.4 if assis else 0.0, delta * 2.0)


# Choisit l'animation d'après l'état du joueur et règle sa vitesse sur la vitesse réelle.
func _choisir_animation() -> void:
	var v := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()   # vitesse au sol (m/s)
	var nom := "Idle_Loop"
	var cadence := 1.0
	if _evtol != null and _evtol.pilote:
		nom = "Driving_Loop"                           # aux commandes : mains devant soi
	elif _joueur.nage:
		nom = "Swim_Fwd_Loop" if v > 0.3 else "Swim_Idle_Loop"
	elif not _joueur.is_on_floor() and absf(_joueur.velocity.y) > 1.0:
		nom = "Jump_Loop"                              # en l'air
	elif v > 0.3:
		if v < 2.2:
			nom = "Walk_Loop"
			cadence = v / VITESSE_MARCHE
		elif v < 6.0:
			nom = "Jog_Fwd_Loop"                       # marche du jeu (4,5 m/s) : petite foulée de course
			cadence = v / VITESSE_JOGGING
		else:
			nom = "Sprint_Loop"                        # course du jeu (9 m/s)
			cadence = v / VITESSE_SPRINT
	if nom != _actuelle and _anim.has_animation(nom):
		_anim.play(nom, 0.25)                          # passage en douceur (0,25 s)
		_actuelle = nom
	_anim.speed_scale = clampf(cadence, 0.5, 2.0)


# 3e personne : caméra 3,2 m derrière et 0,5 m à droite de la tête, avancée si un mur est entre les deux.
func _placer_camera_derriere() -> void:
	var voulue := Vector3(0.5, 0.25, 3.2)              # dans le repère de la tête (derrière = +z)
	var depart := _tete.global_position
	var arrivee := _tete.global_transform * voulue
	var requete := PhysicsRayQueryParameters3D.create(depart, arrivee)
	requete.exclude = [_joueur.get_rid()]             # le joueur lui-même ne bloque pas
	if _evtol != null:
		requete.exclude = [_joueur.get_rid(), _evtol.get_rid()]
	var choc := get_world_3d().direct_space_state.intersect_ray(requete)
	var part := 1.0
	if not choc.is_empty():
		part = maxf(depart.distance_to(choc["position"]) - 0.3, 0.3) / voulue.length()   # 30 cm avant l'obstacle
	_camera.position = voulue * minf(part, 1.0)


# Colorie le mannequin : chaque point prend la couleur de la partie du corps de son os principal
# (mains et tête : peau ; bras et buste : veste ; jambes : pantalon ; pieds : chaussures).
func _habiller(mi: MeshInstance3D) -> void:
	var maillage := mi.mesh as ArrayMesh
	if maillage == null or mi.skin == null:
		return
	var nouveau := ArrayMesh.new()
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var format := maillage.surface_get_format(s)
		var os_ : PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
		var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
		var nb: int = (tableaux[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var par_point := 8 if format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4   # os par point
		var couleurs := PackedColorArray()
		couleurs.resize(nb)
		for i in nb:
			var meilleur := 0                          # os qui pèse le plus sur ce point
			for k in par_point:
				if poids[i * par_point + k] > poids[i * par_point + meilleur]:
					meilleur = k
			var nom := _nom_os(mi, os_[i * par_point + meilleur])
			couleurs[i] = _couleur_partie(nom)
		tableaux[Mesh.ARRAY_COLOR] = couleurs
		nouveau.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], {}, format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		var matiere := StandardMaterial3D.new()
		matiere.vertex_color_use_as_albedo = true      # la couleur vient des points
		matiere.vertex_color_is_srgb = true
		matiere.roughness = 0.85                       # tissu et peau mats
		matiere.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		nouveau.surface_set_material(s, matiere)
	mi.mesh = nouveau


# Nom de l'os numéro « lien » de la peau du maillage.
func _nom_os(mi: MeshInstance3D, lien: int) -> String:
	var nom := mi.skin.get_bind_name(lien)
	if nom == "":
		var squelette := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if squelette != null:
			nom = squelette.get_bone_name(mi.skin.get_bind_bone(lien))
	return nom


# Couleur d'une partie du corps d'après le nom de son os.
func _couleur_partie(nom: String) -> Color:
	if nom.contains("hand") or nom.contains("f_") or nom.contains("thumb") or nom.contains("head") or nom.contains("neck"):
		return PEAU
	if nom.contains("foot") or nom.contains("toe"):
		return CHAUSSURES
	if nom.contains("thigh") or nom.contains("shin") or nom.contains("hips"):
		return PANTALON
	return VESTE                                       # buste, épaules, bras
