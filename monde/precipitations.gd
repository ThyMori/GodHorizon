# Pluie et neige autour de la caméra, selon la météo (noyau/meteo.gd) : traits de pluie ou flocons,
# plus ou moins nombreux selon l'intensité, penchés et poussés par le vent. Greybox : formes simples.
# (1.43.1) Sous un toit (un rayon lancé vers le ciel touche quelque chose : plafond, toit), plus rien ne tombe.
extends Node3D

const MAX_PLUIE := 6000                                # gouttes au plus (averse très forte)
const MAX_NEIGE := 5000                                # flocons au plus

@onready var _meteo: Node = $"../Meteo"
var _pluie := GPUParticles3D.new()                     # traits de pluie
var _neige := GPUParticles3D.new()                     # flocons
## Vrai quand la caméra est sous un toit ou un plafond (pas de pluie ni de neige).
var abrite := false
const HAUT_ABRI := 60.0                                # (m) hauteur où l'on cherche un toit au-dessus de la caméra


func _ready() -> void:
	_preparer(_pluie, MAX_PLUIE, 1.6, Vector2(0.012, 0.55), Color(0.75, 0.8, 0.88, 0.35), 9.0, 0.0)
	_preparer(_neige, MAX_NEIGE, 10.0, Vector2(0.05, 0.05), Color(0.95, 0.96, 1.0, 0.9), 1.2, 0.6)


# Fabrique un nuage de particules : nombre, durée de vie (s), taille (m), couleur, vitesse de chute, tourbillon.
func _preparer(p: GPUParticles3D, nombre: int, vie: float, taille: Vector2, couleur: Color, chute: float, tourbillon: float) -> void:
	p.amount = nombre
	p.lifetime = vie
	p.preprocess = vie                                 # déjà en train de tomber quand on les allume
	p.local_coords = false                             # les gouttes restent où elles sont quand on bouge
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var forme := QuadMesh.new()                        # un petit rectangle toujours tourné vers nous
	forme.size = taille
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = couleur
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if taille.y > taille.x else BaseMaterial3D.BILLBOARD_ENABLED
	matiere.billboard_keep_scale = true
	forme.material = matiere
	p.draw_pass_1 = forme
	var calcul := ParticleProcessMaterial.new()        # comment naissent et bougent les particules
	calcul.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	calcul.emission_box_extents = Vector3(30.0, 8.0, 30.0)
	calcul.direction = Vector3.DOWN
	calcul.spread = 2.0
	calcul.initial_velocity_min = chute * 0.9
	calcul.initial_velocity_max = chute * 1.1
	calcul.gravity = Vector3.ZERO                      # vitesse constante (le vent est ajouté plus bas)
	if tourbillon > 0.0:
		calcul.turbulence_enabled = true               # les flocons virevoltent
		calcul.turbulence_noise_strength = tourbillon
		calcul.turbulence_noise_scale = 4.0
	p.process_material = calcul
	add_child(p)


# Cherche un toit au-dessus de la caméra (dans la boucle de la physique : l'espace physique y est sûr).
func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var depart := camera.global_position
	var requete := PhysicsRayQueryParameters3D.create(depart, depart + Vector3.UP * HAUT_ABRI, 1)   # couche 1 : murs, toits, planchers
	var joueur := get_node_or_null("../Joueur") as CollisionObject3D
	if joueur != null:
		requete.exclude = [joueur.get_rid()]            # pas le personnage lui-même
	abrite = not get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	global_position = camera.global_position + Vector3(0.0, 10.0, 0.0)   # au-dessus de la tête
	var mm_h: float = _meteo.pluie
	var neige: bool = _meteo.neige
	# Part des particules allumées : 0,1 mm/h = quelques gouttes, 8 mm/h et plus = averse pleine.
	var part := clampf(sqrt(mm_h / 8.0), 0.0, 1.0) if mm_h > 0.02 else 0.0
	if abrite:
		part = 0.0                                       # (1.43.1) sous un toit : rien ne tombe
	_pluie.visible = not abrite                          # les gouttes déjà lâchées disparaissent aussi
	_neige.visible = not abrite
	_regler(_pluie, 0.0 if neige else part)
	_regler(_neige, part if neige else 0.0)
	# Vent : il pousse les gouttes (accélération horizontale) vers où il va.
	var a := deg_to_rad(float(_meteo.vent_provenance))
	var vent := Vector3(-sin(a), 0.0, cos(a)) * float(_meteo.vent_vitesse)
	(_pluie.process_material as ParticleProcessMaterial).gravity = vent * 0.6
	(_neige.process_material as ParticleProcessMaterial).gravity = vent * 0.15


# Allume ou éteint un nuage de particules et règle la part visible.
func _regler(p: GPUParticles3D, part: float) -> void:
	p.emitting = part > 0.0
	p.amount_ratio = maxf(part, 0.01)
