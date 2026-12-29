# Corps visible du joueur : humain texturé (Quaternius, CC0, modeles/personnage/), habillé par ce
# script et animé selon ce que fait le joueur (immobile, marche, course, sprint, discrétion, saut, nage).
# Vue à la 1re personne : on voit son corps, ses bras et ses jambes en baissant les yeux (tête effacée
# pour la caméra seulement : son ombre garde une tête). Touche F (comme Skyrim) : vue à la 3e personne,
# caméra derrière l'épaule, qui s'avance devant les murs, plafonds et cloisons (intérieurs compris).
# Habits par emplacement (veste, pantalon, chaussures) : « porter » et « retirer » préparent les
# vêtements du jalon « survivre une nuit » (chaleur, froid, humidité viendront avec).
extends Node3D

const MODELE := "res://modeles/personnage_neuf/personnage.glb"   # (1.96.0) corps MakeHuman + 42 animations (outils/personnage_mh/modeliser.py)
const BRAS_VUE := preload("res://joueur/bras_vue.gd")        # mains devant soi en 1re personne
const PEAU := preload("res://joueur/personnage.gdshader")    # peau du modèle + habits peints par-dessus
const APPARENCE := preload("res://joueur/apparence.gd")      # (1.79.0) cheveux, barbe, yeux, teint, carrure
const VISAGE := preload("res://noyau/visage.gd")             # (1.79.0) choix du visage
const ACCESSOIRES := preload("res://joueur/accessoires.gd")  # (1.71.0) bonnet, gants, manteau en formes simples

## Emplacements d'habits dessinés sur le corps (une zone de la couleur des points chacun).
const EMPLACEMENTS: Array[String] = ["veste", "pantalon", "chaussures"]
## Habits du départ (couleurs sRGB) : veste de toile olive, pantalon sombre, chaussures de marche.
const HABITS_DEPART := {
	"veste": Color(0.24, 0.27, 0.22),
	"pantalon": Color(0.17, 0.18, 0.21),
	"chaussures": Color(0.13, 0.11, 0.10),
}
# Vitesse (m/s) à laquelle chaque animation colle au sol sans glisser (mesurée à l'œil dans l'ancien jeu).
const VITESSE_MARCHE := 1.5
const VITESSE_JOGGING := 3.3
const VITESSE_SPRINT := 6.5
const VITESSE_ACCROUPI := 1.0
const VITESSE_NAGE := 1.0
## Distance (m) entre la caméra et la tête du corps, vers l'arrière, en 1re personne.
const COUCHE_TETE := 19   # (1.99.1) couche que SEULE la caméra du miroir voit : tête, yeux, cheveux et bonnet vus dans le reflet
const RECUL_TETE := 0.165   # (1.96.0) corps MakeHuman : les yeux sont 15 cm devant l'os de la tête (8,7 cm sur l'ancien corps)
## Place voulue de la caméra en 3e personne, dans le repère de la tête (x à droite, y en haut, +z derrière).
const CAMERA_DERRIERE := Vector3(0.45, 0.25, 3.0)
## Rayon (m) de la boule lancée de la tête vers la caméra : elle s'arrête avant tout obstacle.
const RAYON_CAMERA := 0.2
## Vitesse (m/s) à laquelle la caméra recule quand l'obstacle n'est plus là (elle avance d'un coup).
const RECUL_CAMERA := 4.0

## Vrai : vue à la 3e personne.
var troisieme := false
## Habits portés : emplacement → couleur sRGB. Un emplacement absent = on voit la peau.
var habits := {}
## (1.79.0) Visage du personnage (rangs, voir noyau/visage.gd) : sauvegardé, changé devant un miroir.
var visage := VISAGE.defaut()

var _modele: Node3D                            # le modèle importé (tourné face à -z)
var _anim: AnimationPlayer                     # lecteur des animations du modèle
var _bras                                      # modificateur qui montre les mains devant soi (1re personne)
var _bob := 0.0                               # (1.87.1) force du balancement de la tête (0 à 1)
var _fov_base := 0.0                          # (1.87.1) champ de vision de la caméra au repos
var _pas := 0.0                                # avancement du balancement des mains en marchant
var _squelette: Skeleton3D                     # squelette du modèle
var _os_tete := -1                             # numéro de l'os de la tête
var _peau: Array[ShaderMaterial] = []          # matières de la peau et des habits
var _apparence                                 # (1.79.0) pose cheveux, barbe, yeux, teint (joueur/apparence.gd)
var _visage: Array[GeometryInstance3D] = []    # yeux, cheveux, barbe : cachés en 1re personne (ombre gardée)
var _actuelle := ""                            # animation en cours
var _distance_camera := 0.0                    # recul actuel de la caméra en 3e personne (part de CAMERA_DERRIERE)
var _boule := SphereShape3D.new()              # forme lancée vers la caméra (contre les murs)
@onready var _joueur: CharacterBody3D = get_parent()
@onready var _tete: Node3D = _joueur.get_node("Tete")
@onready var _camera: Camera3D = _joueur.get_node("Tete/Camera3D")
@onready var _silhouette: MeshInstance3D = _joueur.get_node("Silhouette")


func _ready() -> void:
	_boule.radius = RAYON_CAMERA
	habits = HABITS_DEPART.duplicate()                     # habits du départ
	var scene := load(MODELE) as PackedScene
	if scene == null:
		push_warning("Personnage introuvable : " + MODELE)   # le jeu continue avec la capsule
		_appliquer_vue()
		return
	_modele = scene.instantiate() as Node3D
	_modele.rotation.y = PI                                # le modèle regarde vers +z, le joueur vers -z
	add_child(_modele)
	_silhouette.visible = false                            # la capsule orange ne sert plus
	_anim = _modele.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var squelettes := _modele.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0] as Skeleton3D
		_os_tete = _squelette.find_bone("Head")
		_bras = BRAS_VUE.new()
		_bras.regler(_joueur, _tete)
		_bras.influence = 0.0                              # monte en douceur dès la 1re image
		_squelette.add_child(_bras)                        # mains devant soi, après l'animation
	for n: Node in _modele.find_children("*", "MeshInstance3D", true, false):
		_habiller(n as MeshInstance3D)                     # peau texturée, habits peints
		(n as MeshInstance3D).extra_cull_margin = 2.0      # (1.87.1) les mains ramenées devant l'œil sortent de la boîte du modèle au repos : jamais écartées
	_apparence = APPARENCE.new(_modele, _peau)             # (1.79.0) visage choisi : cheveux, barbe, yeux, teint
	regler_visage(visage)
	_regler_habits()
	_appliquer_vue()


## (1.79.0) Change le visage du personnage (rangs de noyau/visage.gd) : cheveux, barbe, yeux, teint, carrure.
func regler_visage(v: Dictionary) -> void:
	visage = VISAGE.nettoyer(v)
	if _apparence == null:
		return                                             # pas de modèle : rien à dessiner
	_apparence.appliquer(visage)
	_visage.assign(_apparence.pieces)                      # les pièces de la tête : cachées à la 1re personne
	_appliquer_vue()


## Passe d'une vue à l'autre (touche F, ou commande « vue »).
func basculer() -> void:
	troisieme = not troisieme
	_appliquer_vue()


## Met un habit (couleur sRGB) à un emplacement de EMPLACEMENTS.
func porter(emplacement: String, couleur: Color) -> void:
	if emplacement in EMPLACEMENTS:
		habits[emplacement] = couleur
		_regler_habits()


## (1.71.0) Pose les accessoires des habits portés (emplacement → objet) : bonnet, gants, jupe du manteau.
func accessoires(portes: Dictionary) -> void:
	ACCESSOIRES.mettre(_squelette, portes)
	if _apparence != null:
		_apparence.couvrir(portes.has("tete"))            # (1.79.0) bonnet sur la tête : pas de cheveux qui dépassent
		_tete_visible()                                   # (1.97.2) la vue (1re personne) décide de ce qui se voit


## Retire l'habit d'un emplacement : la peau apparaît.
func retirer(emplacement: String) -> void:
	habits.erase(emplacement)
	_regler_habits()


## (1.89.0) Vrai quand un miroir montre le personnage (la tête reste visible à la caméra du reflet).
var _reflet := false


func _unhandled_input(event: InputEvent) -> void:
	if _joueur.commandes_actives and event.is_action_pressed("vue") and not event.is_echo():
		basculer()                                         # 1re ↔ 3e personne


## (1.89.0) Devant un miroir en 1re personne : la tête et le visage doivent se voir dans le reflet.
func regler_reflet(actif: bool) -> void:
	if actif == _reflet:
		return
	_reflet = actif
	_tete_visible()


# (1.99.1) Le bonnet est une sphère de 12 cm de rayon autour de la tête : accroupi, la caméra en sort et on le voit
# devant soi comme « une tête ». Il n'existe donc qu'en 3e personne ou devant un miroir.
func _regler_bonnet() -> void:
	if _squelette == null:
		return
	for n: Node in _squelette.get_children():
		if n.name.begins_with(ACCESSOIRES.PREFIXE + "bonnet"):
			(n as Node3D).visible = troisieme or _reflet
			for m: Node in n.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).layers = _couche_tete()


# (1.99.1) Couche des pièces de la tête : en 1re personne devant un miroir, seule la caméra du reflet les voit
# (jamais celle du joueur, même si un drapeau de visibilité se trompe) ; sinon la couche normale.
func _couche_tete() -> int:
	return 1 << (COUCHE_TETE - 1) if (_reflet and not troisieme) else 1


# Tête effacée et visage sans ombre pour la caméra du joueur, sauf en 3e personne ou devant un miroir.
func _tete_visible() -> void:
	_camera.cull_mask &= ~(1 << (COUCHE_TETE - 1))         # (1.99.1) la caméra du joueur ne voit jamais la couche « reflet »
	_regler_bonnet()                                       # (1.99.1) le bonnet suit la même règle que la tête
	for m: ShaderMaterial in _peau:
		m.set_shader_parameter("cacher_tete", not troisieme)   # (1.99.1) tête effacée pour la caméra du joueur ; le reflet la voit par sa couche
	for v: GeometryInstance3D in _visage:
		v.layers = _couche_tete()
		v.visible = (troisieme or _reflet) and (_apparence == null or not _apparence.cachee_par_bonnet(v))   # (1.97.2) un bonnet garde les cheveux cachés
		# (1.96.0) 1re personne : yeux, sourcils et cheveux cachés (ils sont devant les yeux)
		v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (troisieme or _reflet) \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 1re personne : (1.87.1) plus d'ombre, elle tombait en taches noires sur les mains


# Règle ce qui change avec la vue : tête effacée, visage caché, caméra dans les yeux.
func _appliquer_vue() -> void:
	_tete_visible()
	if _modele == null:
		_silhouette.layers = 1 if troisieme else 2        # sans modèle : capsule vue en 3e personne seulement
	if not troisieme:
		_camera.position = Vector3.ZERO                    # caméra dans les yeux
	_distance_camera = 0.0                                 # en 3e personne, la caméra part de la tête


func _process(delta: float) -> void:
	if troisieme:
		_placer_camera_derriere(delta)
	if _anim == null:
		return
	_choisir_animation(delta)
	_regler_bras(delta)
	_placer_sous_camera(delta)
	_regler_vue(delta)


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


# (1.87.1) Immersion à la 1re personne : léger balancement de la tête en marchant (haut-bas à chaque pas, un
# soupçon de côté) et champ de vision qui s'élargit un peu quand on va vite. Tout est doux et proportionnel à la
# vitesse ; rien à l'arrêt, en nageant, en vol, en l'air ou en 3e personne.
func _regler_vue(delta: float) -> void:
	if _fov_base <= 0.0:
		_fov_base = _camera.fov                            # champ de vision de départ de la caméra
	var v := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()   # vitesse au sol (m/s)
	var marche: bool = not troisieme and not _joueur.nage and not _joueur.vol and _joueur.is_on_floor()
	var cible_bob := clampf(v / 4.5, 0.0, 1.0) if marche else 0.0
	_bob = move_toward(_bob, cible_bob, delta * 3.0)        # entre et sort du balancement en douceur
	if not troisieme:
		_camera.position = Vector3(cos(_pas) * 0.007, sin(_pas * 2.0) * 0.011, 0.0) * _bob   # 1 cm : à peine perceptible
	var elargi := clampf((v - 3.5) / 5.5, 0.0, 1.0) * 7.0 if not troisieme and not _joueur.vol else 0.0   # jusqu'à +7° au sprint
	_camera.fov = lerpf(_camera.fov, _fov_base + elargi, minf(1.0, delta * 4.0))


# Mains devant soi : seulement à pied en 1re personne (pas en nageant ni en vol, où l'animation
# montre déjà les bras). Passage en douceur (un quart de seconde) et léger balancement.
func _regler_bras(delta: float) -> void:
	if _bras == null:
		return
	var voulu := 0.0 if troisieme or _joueur.nage or _joueur.vol else 1.0
	_bras.influence = move_toward(_bras.influence, voulu, delta * 4.0)
	_bras.active = _bras.influence > 0.0                  # éteint : ne coûte rien
	var v := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()   # vitesse au sol (m/s)
	_pas += delta * minf(v, 9.0) * 1.3                     # avance au rythme des pas
	var force := clampf(v / 4.5, 0.0, 1.0)                 # rien à l'arrêt, plein en marchant
	_bras.balancement = Vector3(cos(_pas) * 0.012, -absf(sin(_pas)) * 0.015, 0.0) * force


# Choisit l'animation d'après l'état du joueur, règle sa vitesse sur la vitesse réelle (à l'envers
# quand on recule) et, en 3e personne, tourne le corps vers où il va (pas de côté).
func _choisir_animation(delta: float) -> void:
	var local := _joueur.global_basis.inverse() * _joueur.velocity   # vitesse dans le repère du joueur (devant = -z)
	var v := Vector2(local.x, local.z).length()            # vitesse au sol (m/s)
	var angle := atan2(-local.x, -local.z) if v > 0.3 else 0.0   # direction du pas : 0 devant, + à gauche
	var recule := absf(angle) > deg_to_rad(100.0)          # on recule : l'animation passe à l'envers
	if recule:
		angle = wrapf(angle - PI, -PI, PI)                 # le corps garde la face vers l'avant
	var nom := "Idle_Loop"
	var cadence := 1.0
	if _joueur.endormi:
		nom = "Sitting_Idle_Loop"                          # (1.45.0) endormi : assis (greybox, pas d'animation couchée)
	elif _joueur.occupe:
		nom = _joueur.geste if _joueur.geste != "" else "Fixing_Kneeling"   # (1.69.0) à l'ouvrage : accroupi ; (1.88.0) ou le geste du travail (hache)
	elif _joueur.vol:
		nom = "Idle_Loop"                                  # mode vol : debout, immobile
	elif _joueur.nage:
		nom = "Swim_Fwd_Loop" if v > 0.3 else "Swim_Idle_Loop"
		cadence = maxf(v, 0.5) / VITESSE_NAGE
	elif not _joueur.is_on_floor() and absf(_joueur.velocity.y) > 1.0:
		nom = "Jump_Loop"                                  # en l'air
	elif _joueur.discretion:
		nom = "Crouch_Fwd_Loop" if v > 0.2 else "Crouch_Idle_Loop"   # accroupi (Ctrl)
		cadence = maxf(v, 0.5) / VITESSE_ACCROUPI
	elif v > 0.3:
		if v < 2.2:
			nom = "Walk_Loop"                              # marche (1,4 m/s)
			cadence = v / VITESSE_MARCHE
		elif v < 6.0:
			nom = "Jog_Fwd_Loop"                           # course du jeu (3,5 m/s)
			cadence = v / VITESSE_JOGGING
		else:
			nom = "Sprint_Loop"                            # sprint du jeu (9 m/s)
			cadence = v / VITESSE_SPRINT
	if nom != _actuelle:
		var reel := _nom_reel(nom)
		if reel != "":
			_anim.get_animation(reel).loop_mode = Animation.LOOP_LINEAR   # toutes ces animations tournent en boucle
			_anim.play(reel, 0.25)                         # passage en douceur (0,25 s)
		_actuelle = nom
	var signe := -1.0 if recule and nom != "Idle_Loop" and not _joueur.nage else 1.0
	_anim.speed_scale = clampf(cadence, 0.5, 2.2) * signe  # vitesse négative = animation à l'envers
	var cap := angle if troisieme and not _joueur.nage and not _joueur.vol else 0.0
	_modele.rotation.y = lerp_angle(_modele.rotation.y, PI + cap, minf(1.0, delta * 8.0))   # se tourne en douceur


# Nom de l'animation dans le lecteur. À l'import, Godot retire le suffixe « _Loop » des noms
# (et met ces animations en boucle) : « Walk_Loop » devient « Walk ». On accepte les deux formes.
func _nom_reel(nom: String) -> String:
	if _anim.has_animation(nom):
		return nom
	var court := nom.trim_suffix("_Loop")                  # nom sans le suffixe
	for existant: StringName in _anim.get_animation_list():
		if String(existant).to_lower() == court.to_lower():
			return existant                                # même nom, à la casse près
	return ""                                              # animation absente : on garde la pose


# 3e personne : caméra derrière et à droite de la tête. Une boule de 20 cm est lancée de la tête
# vers cette place : la caméra s'arrête là où elle touche (mur, plafond, cloison, arbre). Elle
# avance d'un coup (jamais à travers un mur) et recule en douceur quand la place se libère.
func _placer_camera_derriere(delta: float) -> void:
	var depart := _tete.global_position
	var arrivee := _tete.global_transform * CAMERA_DERRIERE
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = _boule
	requete.transform = Transform3D(Basis.IDENTITY, depart)
	requete.motion = arrivee - depart
	requete.exclude = [_joueur.get_rid()]                 # le joueur lui-même ne bloque pas
	var parts := get_world_3d().direct_space_state.cast_motion(requete)   # [part sûre, part au choc]
	var libre: float = parts[0] if parts.size() == 2 else 1.0
	if libre < _distance_camera:
		_distance_camera = libre                           # obstacle : la caméra avance tout de suite
	else:
		_distance_camera = move_toward(_distance_camera, libre, delta * RECUL_CAMERA / CAMERA_DERRIERE.length())
	_camera.position = CAMERA_DERRIERE * _distance_camera


# Envoie les habits portés au shader de la peau (emplacement absent = peau nue).
func _regler_habits() -> void:
	for m: ShaderMaterial in _peau:
		for e: String in EMPLACEMENTS:
			m.set_shader_parameter("porte_" + e, habits.has(e))
			if habits.has(e):
				var c: Color = habits[e]
				m.set_shader_parameter("couleur_" + e, c)


# Habille le corps : la peau garde les textures du modèle, les habits sont peints par-dessus
# par joueur/personnage.gdshader (veste, pantalon, chaussures). Les yeux et les sourcils sont réglés par
# joueur/apparence.gd (couleur de l'iris, des cheveux).
func _habiller(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s: int in mi.mesh.get_surface_count():
		var importee := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if importee == null:
			continue
		if importee.resource_name.contains("Superhero"):
			var matiere := ShaderMaterial.new()
			matiere.shader = PEAU
			matiere.set_shader_parameter("peau", importee.albedo_texture)          # couleur de la peau
			matiere.set_shader_parameter("relief_peau", importee.normal_texture)   # muscles, pores
			matiere.set_shader_parameter("rugosite", importee.roughness_texture)   # rugosité
			mi.set_surface_override_material(s, matiere)
			_peau.append(matiere)
