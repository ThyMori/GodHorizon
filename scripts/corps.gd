# Corps du joueur : humain texturé (Quaternius, CC0, modeles/personnage/) habillé par ce script,
# animé selon ce que fait le joueur (immobile, marche, course, saut, nage, assis dans l'eVTOL).
# Vue à la 1re personne : on voit son corps, ses bras et ses jambes en baissant les yeux (tête cachée).
# Touche O : vue à la 3e personne, caméra derrière l'épaule, qui ne traverse pas les murs.
# (F est gardée pour agir sur les objets : ouvrir, prendre…)
extends Node3D

const MODELE := "res://modeles/personnage/personnage.gltf"
const CACHER_TETE := preload("res://scripts/cacher_tete.gd")
const BRAS_VUE := preload("res://scripts/bras_vue.gd")
const HABITS := preload("res://shaders/personnage.gdshader")
# Couleurs (sRGB) des habits et des cheveux (la peau vient des textures du modèle).
const CHEVEUX := Color(0.23, 0.13, 0.11)
const VESTE := Color(0.24, 0.27, 0.22)         # veste de toile vert olive
const PANTALON := Color(0.17, 0.18, 0.21)      # pantalon sombre
const CHAUSSURES := Color(0.13, 0.11, 0.10)    # chaussures de marche brunes
# Vitesse (m/s) à laquelle chaque animation colle au sol sans glisser (mesurée à l'œil, à corriger).
const VITESSE_MARCHE := 1.5
const VITESSE_JOGGING := 3.3
const VITESSE_SPRINT := 6.5
const VITESSE_ACCROUPI := 1.0

## Vrai : vue à la 3e personne.
var troisieme := false

var _anim: AnimationPlayer                     # lecteur des animations du modèle
var _tete_cachee                               # modificateur qui cache la tête (1re personne)
var _bras                                      # modificateur qui montre les mains devant soi (1re personne)
var _pas := 0.0                                # avancement du balancement des mains en marchant
var _squelette: Skeleton3D                     # squelette du modèle
var _os_tete := -1                             # numéro de l'os de la tête
var _peau: Array[ShaderMaterial] = []          # matières de la peau et des habits
## Distance (m) entre la caméra et la tête du corps, vers l'arrière, en 1re personne.
const RECUL_TETE := 0.1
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
		_squelette = squelettes[0]
		_os_tete = _squelette.find_bone("Head")
		_tete_cachee = CACHER_TETE.new()
		squelettes[0].add_child(_tete_cachee)          # passe après l'animation, à chaque image
		_bras = BRAS_VUE.new()
		_bras.regler(_joueur, _tete)
		_bras.influence = 0.0                          # monte en douceur dès la 1re image
		squelettes[0].add_child(_bras)                 # mains devant soi, après l'animation
	for mi in modele.find_children("*", "MeshInstance3D", true, false):
		_habiller(mi as MeshInstance3D)                    # peau texturée, habits peints
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_O                    # O (même place sur AZERTY et QWERTY)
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
	for m in _peau:
		m.set_shader_parameter("cacher_tete", not troisieme)   # restes de la tête effacés en 1re personne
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
	_regler_bras(delta, assis)
	_placer_sous_camera(delta)


# 1re personne : le corps est déplacé pour que sa tête reste juste derrière la caméra, même quand
# l'animation penche le buste (course) : sinon on verrait ses épaules et son cou devant soi.
# 3e personne : le corps reprend sa place normale.
func _placer_sous_camera(delta: float) -> void:
	var part := minf(1.0, delta * 20.0)                    # correction rapide mais sans à-coups
	if troisieme or _squelette == null or _os_tete < 0:
		position.x = move_toward(position.x, 0.0, part)
		position.z = move_toward(position.z, 0.0, part)
		return
	var tete := _squelette.global_transform * _squelette.get_bone_global_pose(_os_tete).origin
	var ici := _joueur.to_local(tete)                      # tête dans le repère du joueur (caméra en x = z = 0)
	position.x -= ici.x * part                             # tête dans l'axe de la caméra
	position.z += (RECUL_TETE - ici.z) * part              # et un peu derrière elle


# Mains devant soi : seulement à pied ou immobile en 1re personne (pas en nageant ni aux commandes,
# où l'animation montre déjà les bras). Passage en douceur (un quart de seconde) et léger balancement.
func _regler_bras(delta: float, assis: bool) -> void:
	if _bras == null:
		return
	var voulu := 0.0 if troisieme or assis or _joueur.nage else 1.0
	_bras.influence = move_toward(_bras.influence, voulu, delta * 4.0)
	_bras.active = _bras.influence > 0.0                  # éteint : ne coûte rien
	var v := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()   # vitesse au sol (m/s)
	_pas += delta * minf(v, 9.0) * 1.3                     # avance au rythme des pas
	var force := clampf(v / 4.5, 0.0, 1.0)                 # rien à l'arrêt, plein en marchant
	_bras.balancement = Vector3(cos(_pas) * 0.012, -absf(sin(_pas)) * 0.015, 0.0) * force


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
	elif _joueur.accroupi:
		nom = "Crouch_Fwd_Loop" if v > 0.2 else "Crouch_Idle_Loop"   # accroupi (Ctrl)
		cadence = maxf(v, 0.5) / VITESSE_ACCROUPI
	elif v > 0.3:
		if v < 2.2:
			nom = "Walk_Loop"
			cadence = v / VITESSE_MARCHE
		elif v < 6.0:
			nom = "Jog_Fwd_Loop"                       # marche du jeu (4,5 m/s) : petite foulée de course
			cadence = v / VITESSE_JOGGING
		else:
			nom = "Sprint_Loop"                        # sprint du jeu (9 m/s)
			cadence = v / VITESSE_SPRINT
	if nom != _actuelle:
		var reel := _nom_reel(nom)
		if reel != "":
			_anim.get_animation(reel).loop_mode = Animation.LOOP_LINEAR   # toutes ces animations tournent en boucle
			_anim.play(reel, 0.25)                     # passage en douceur (0,25 s)
		_actuelle = nom
	_anim.speed_scale = clampf(cadence, 0.5, 2.2)


# Nom de l'animation dans le lecteur. À l'import, Godot retire le suffixe « _Loop » des noms
# (et met ces animations en boucle) : « Walk_Loop » devient « Walk ». On accepte les deux formes.
func _nom_reel(nom: String) -> String:
	if _anim.has_animation(nom):
		return nom
	var court := nom.trim_suffix("_Loop")                  # nom sans le suffixe
	for existant in _anim.get_animation_list():
		if existant.to_lower() == court.to_lower():
			return existant                                # même nom, à la casse près
	return ""                                              # animation absente : on garde la pose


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


# Habille le corps : la peau garde les textures du modèle, les habits sont peints par-dessus
# par shaders/personnage.gdshader (veste, pantalon, chaussures). Yeux et cheveux gardent
# leur matière, sans la couleur des points (le glTF les mettrait en blanc).
func _habiller(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var importee := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if importee == null:
			continue
		if importee.resource_name.contains("Superhero"):
			var matiere := ShaderMaterial.new()
			matiere.shader = HABITS
			matiere.set_shader_parameter("peau", importee.albedo_texture)          # couleur de la peau
			matiere.set_shader_parameter("relief_peau", importee.normal_texture)   # muscles, pores
			matiere.set_shader_parameter("rugosite", importee.roughness_texture)   # rugosité
			matiere.set_shader_parameter("couleur_veste", VESTE)
			matiere.set_shader_parameter("couleur_pantalon", PANTALON)
			matiere.set_shader_parameter("couleur_chaussures", CHAUSSURES)
			mi.set_surface_override_material(s, matiere)
			_peau.append(matiere)
		else:
			var copie := importee.duplicate() as StandardMaterial3D
			copie.vertex_color_use_as_albedo = false              # la couleur des points ne compte pas
			if importee.resource_name.contains("Hair"):
				copie.albedo_color = CHEVEUX                      # barbe et sourcils châtain foncé
			mi.set_surface_override_material(s, copie)
