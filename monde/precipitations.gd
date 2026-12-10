# Pluie et neige autour de la caméra, selon la météo (noyau/meteo.gd) : traits de pluie ou flocons,
# plus ou moins nombreux selon l'intensité, penchés et poussés par le vent. Greybox : formes simples.
# (1.49.1, retour de Thierry) La pluie tombe dans le monde autour de la caméra et s'arrête sur les toits :
# une carte des hauteurs vue du ciel (GPUParticlesCollisionHeightField3D, 72 m autour de la caméra,
# refaite tous les 4 m de marche) fait disparaître chaque goutte qui touche un toit, un arbre ou le sol. Dedans,
# on voit donc la pluie dehors par les fenêtres et les portes ; dehors, rien ne tombe dans la maison.
# « abrite » (rayon vers le ciel : un toit au-dessus de la caméra) sert au sommeil (jeu/sommeil.gd).
# (1.53.1, retour de Thierry : « par moments la pluie rentre ») La carte n'était refaite qu'en bougeant : un bâtiment
# posé ensuite sans bouger (au chargement, après un voyage, au réveil) n'y était pas. Elle est maintenant refaite
# aussi quand les bâtiments changent (batiments.version), et monte à 120 m au-dessus de la caméra (tours).
extends Node3D

const MAX_PLUIE := 6000                                # gouttes au plus (averse très forte)
const MAX_NEIGE := 5000                                # flocons au plus

@onready var _meteo: Node = $"../Meteo"
var _pluie := GPUParticles3D.new()                     # traits de pluie
var _neige := GPUParticles3D.new()                     # flocons
## Vrai quand la caméra est sous un toit ou un plafond (pour dormir à l'abri).
var abrite := false
const HAUT_ABRI := 60.0                                # (m) hauteur où l'on cherche un toit au-dessus de la caméra
const COUCHE_PARTICULES := 20                          # (1.49.1) calque des gouttes : la carte des toits ne les voit pas (le 2 = silhouette cachée)
var _toits := GPUParticlesCollisionHeightField3D.new()   # (1.49.1) carte des hauteurs vue du ciel : toits, arbres, sol
const PAS_TOITS := 4.0                                 # (m) la carte suit la caméra par pas de 4 m : refaite au plus tous les 4 m de marche
const SOUS_TOITS := 40.0                               # (m) (1.53.1) la carte descend jusqu'à 40 m sous la caméra
const SUR_TOITS := 120.0                               # (m) (1.53.1) et monte jusqu'à 120 m au-dessus (toit d'une tour vue du rez-de-chaussée)
var _batiments: Node                                   # (1.53.1) nœud Batiments : sa « version » change à chaque carreau posé ou retiré
var _version_bati := -1                                # (1.53.1) version des bâtiments lors de la dernière carte
var _derniere_carte := -100000                         # (ms) (1.53.1) moment où la carte a été refaite sur place pour la dernière fois
const ECART_CARTE_MS := 500                            # (ms) (1.53.1) au plus 2 cartes refaites par seconde pendant le chargement des bâtiments
var _bascule := false                                  # (1.53.1) petit décalage alterné (1 cm) qui force Godot à refaire la carte sur place


func _ready() -> void:
	_preparer(_pluie, MAX_PLUIE, 1.6, Vector2(0.012, 0.55), Color(0.75, 0.8, 0.88, 0.35), 9.0, 0.0)
	_preparer(_neige, MAX_NEIGE, 10.0, Vector2(0.05, 0.05), Color(0.95, 0.96, 1.0, 0.9), 1.2, 0.6)
	_toits.size = Vector3(72.0, SOUS_TOITS + SUR_TOITS, 72.0)   # un peu plus que la zone où naissent les gouttes (60 m), du sol aux toits des tours
	_toits.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512   # (1.53.1) un point tous les 14 cm : moins de gouttes le long des murs dedans (au bord, la carte mêle toit et sol)
	_toits.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED   # refaite seulement quand elle bouge (peu coûteux)
	_toits.heightfield_mask = 0xFFFFF & ~(1 << (COUCHE_PARTICULES - 1)) & ~2   # ce qu'elle voit : tout sauf les gouttes et la silhouette (calque 2)
	_toits.top_level = true                            # placée à la main, par pas de PAS_TOITS (pas à chaque image)
	add_child(_toits)
	_batiments = get_node_or_null("../Batiments")      # (1.53.1) absent dans un essai sans bâtiments


# Fabrique un nuage de particules : nombre, durée de vie (s), taille (m), couleur, vitesse de chute, tourbillon.
func _preparer(p: GPUParticles3D, nombre: int, vie: float, taille: Vector2, couleur: Color, chute: float, tourbillon: float) -> void:
	p.amount = nombre
	p.lifetime = vie
	p.preprocess = vie                                 # déjà en train de tomber quand on les allume
	p.local_coords = false                             # les gouttes restent où elles sont quand on bouge
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 1 << (COUCHE_PARTICULES - 1)            # (1.49.1) calque à part (la caméra voit tous les calques)
	p.collision_base_size = taille.y + 0.3             # (1.49.1) la goutte meurt un peu au-dessus du toit (elle avance d'un pas avant d'être testée)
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
	calcul.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT   # (1.49.1) une goutte qui touche un toit disparaît
	calcul.collision_use_scale = false
	if tourbillon > 0.0:
		calcul.turbulence_enabled = true               # les flocons virevoltent
		calcul.turbulence_noise_strength = tourbillon
		calcul.turbulence_noise_scale = 4.0
	p.process_material = calcul
	add_child(p)


## (1.57.0) Carte des toits à refaire (un abri de fortune vient d'être construit) : la pluie s'y arrêtera.
func refaire_carte() -> void:
	_version_bati = -1                                   # comme si des bâtiments avaient changé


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
	var c := camera.global_position
	var cale := Vector3(snappedf(c.x, PAS_TOITS), snappedf(c.y, PAS_TOITS), snappedf(c.z, PAS_TOITS))   # (1.49.1) position calée sur la grille de 4 m
	cale.y += (SUR_TOITS - SOUS_TOITS) * 0.5           # (1.53.1) centre de la boîte : 40 m dessous, 120 m dessus
	var version := int(_batiments.version) if _batiments != null else 0   # (1.53.1) bâtiments posés ou retirés depuis la dernière carte ?
	var maintenant := Time.get_ticks_msec()            # (ms) pour ne pas refaire la carte plus de 2 fois par seconde
	if part > 0.0 and version != _version_bati and maintenant - _derniere_carte >= ECART_CARTE_MS:
		_version_bati = version                          # carte à refaire sur place (seulement s'il pleut ou neige : sinon, à la 1re goutte)
		_derniere_carte = maintenant
		_bascule = not _bascule                          # Godot ne la refait que si elle bouge : 1 cm de plus ou de moins
	cale.y += 0.01 if _bascule else 0.0                # (1 cm : sans effet sur les gouttes)
	if cale != _toits.global_position:                 # (1.53.1) comparaison exacte : un écart de 1 cm compte même loin de l'origine
		_toits.global_position = cale                    # bouge (donc se refait) en changeant de case ou quand les bâtiments changent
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
